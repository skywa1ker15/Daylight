import 'dart:async';
import 'dart:developer' as developer;
import 'dart:math' as math;

import 'package:drift/drift.dart';

import '../database/app_database.dart';
import '../domain/dates.dart';
import '../errors/app_exception.dart';
import 'remote_sync_gateway.dart';
import 'sync_codecs.dart';
import 'sync_status.dart';

export 'remote_sync_gateway.dart';
export 'sync_status.dart';

/// Local-first sync engine (ARCHITECTURE §11).
///
/// * Repositories call [enqueue] for every mutated row; the queue holds one
///   entry per row (`UNIQUE(entityTable, entityId)`).
/// * [syncNow] pushes queued rows (full JSON incl. tombstones), keeps failed
///   items queued with exponential backoff, then pulls remote changes since
///   the per-table cursor and merges them with last-writer-wins on
///   `updatedAt`: a remote row is applied only if it is strictly newer than
///   the local row, so a newer local (dirty) row is never overwritten.
/// * The engine is inert while [gateway] is null (guest, Firebase not
///   configured, or not entitled to cloud sync).
class SyncEngine {
  SyncEngine(
    this._db,
    RemoteSyncGateway? gateway,
    this._clock, {
    this.autoSync = true,
    this.debounce = const Duration(seconds: 3),
    this.baseBackoff = const Duration(seconds: 10),
    this.maxBackoff = const Duration(hours: 1),
    this.pullOverlap = const Duration(minutes: 10),
  }) : _codecs = {for (final c in buildSyncCodecs(_db)) c.name: c} {
    _gateway = gateway;
    _status = gateway == null ? const SyncStatus.disabled(_disabledReason) : const SyncStatus.idle();
  }

  static const String _disabledReason = 'Cloud sync is off';

  /// Preference key holding the last successful sync (UTC ms).
  static const String lastSyncPreferenceKey = 'last_sync_at';

  /// Preference key prefix for per-table pull cursors.
  static const String cursorPreferencePrefix = 'sync_cursor.';

  final AppDatabase _db;
  final Clock _clock;
  final Map<String, SyncTableCodec> _codecs;

  /// Run [syncNow] automatically (debounced) after changes and for retries.
  final bool autoSync;
  final Duration debounce;
  final Duration baseBackoff;
  final Duration maxBackoff;

  /// Pull window overlap that tolerates small clock differences between
  /// devices. Re-applying a row is idempotent under LWW.
  final Duration pullOverlap;

  RemoteSyncGateway? _gateway;
  late SyncStatus _status;
  final StreamController<SyncStatus> _statusController = StreamController<SyncStatus>.broadcast();
  Future<SyncReport>? _inFlight;
  Timer? _debounceTimer;
  Timer? _retryTimer;
  bool _disposed = false;

  RemoteSyncGateway? get gateway => _gateway;
  bool get isEnabled => _gateway != null;
  SyncStatus get status => _status;

  /// Current status first, then every change.
  Stream<SyncStatus> get statusStream async* {
    yield _status;
    yield* _statusController.stream;
  }

  /// Synced table names this engine knows about.
  Iterable<String> get tables => _codecs.keys;

  /// Enables (non-null) or disables (null) remote sync.
  void setGateway(RemoteSyncGateway? gateway, {String disabledReason = _disabledReason}) {
    _gateway = gateway;
    if (gateway == null) {
      _debounceTimer?.cancel();
      _retryTimer?.cancel();
      _setStatus(SyncStatus.disabled(disabledReason));
    } else {
      if (_status is SyncDisabled) _setStatus(const SyncStatus.idle());
      _scheduleSync(Duration.zero);
    }
  }

  /// Records that row [id] of [table] changed and needs uploading.
  Future<void> enqueue(String table, String id) async {
    if (!_codecs.containsKey(table)) {
      throw ArgumentError.value(table, 'table', 'Not a synced table');
    }
    await _db.into(_db.syncQueue).insert(
          SyncQueueCompanion.insert(entityTable: table, entityId: id, createdAt: _clock.nowMs()),
          onConflict: DoUpdate(
            (old) => const SyncQueueCompanion(nextAttemptAt: Value(null)),
            target: [_db.syncQueue.entityTable, _db.syncQueue.entityId],
          ),
        );
    _scheduleSync(debounce);
  }

  /// Enqueues every dirty row of every synced table (e.g. after account link).
  Future<int> enqueueAllDirty() async {
    var count = 0;
    await _db.transaction(() async {
      for (final codec in _codecs.values) {
        for (final id in await codec.dirtyIds()) {
          await _db.into(_db.syncQueue).insert(
                SyncQueueCompanion.insert(entityTable: codec.name, entityId: id, createdAt: _clock.nowMs()),
                mode: InsertMode.insertOrIgnore,
              );
          count++;
        }
      }
    });
    _scheduleSync(Duration.zero);
    return count;
  }

  Future<int> pendingCount() async {
    final count = _db.syncQueue.id.count();
    final row = await (_db.selectOnly(_db.syncQueue)..addColumns([count])).getSingle();
    return row.read(count) ?? 0;
  }

  Stream<int> watchPendingCount() {
    final count = _db.syncQueue.id.count();
    return (_db.selectOnly(_db.syncQueue)..addColumns([count])).watchSingle().map((r) => r.read(count) ?? 0);
  }

  /// Removes all queued items (e.g. after a local data wipe).
  Future<void> clearQueue() => _db.delete(_db.syncQueue).go();

  /// Forgets pull cursors so the next sync pulls everything (new device /
  /// account switch).
  Future<void> resetCursors() async {
    await (_db.delete(_db.preferences)..where((p) => p.key.like('$cursorPreferencePrefix%'))).go();
  }

  /// Pushes the queue then pulls remote changes. Concurrent calls share the
  /// same run. When [ignoreBackoff] is true, items waiting for a retry are
  /// attempted immediately (user-initiated "Sync now").
  Future<SyncReport> syncNow({bool ignoreBackoff = false}) {
    final running = _inFlight;
    if (running != null) return running;
    final future = _run(ignoreBackoff: ignoreBackoff).whenComplete(() => _inFlight = null);
    _inFlight = future;
    return future;
  }

  Future<SyncReport> _run({required bool ignoreBackoff}) async {
    final gateway = _gateway;
    if (gateway == null || _disposed) return const SyncReport(disabled: true);
    _debounceTimer?.cancel();
    _setStatus(const SyncStatus.syncing());

    final push = await _push(gateway, ignoreBackoff: ignoreBackoff);
    if (push.offline) {
      _setStatus(const SyncStatus.offline());
      _scheduleRetry();
      return SyncReport(pushed: push.pushed, failed: push.failed, offline: true);
    }

    _PullResult pull;
    try {
      pull = await _pull(gateway);
    } on SyncException catch (e) {
      if (e.isOffline) {
        _setStatus(const SyncStatus.offline());
        _scheduleRetry();
        return SyncReport(pushed: push.pushed, failed: push.failed, offline: true);
      }
      _setStatus(SyncStatus.error(e.userMessage));
      _scheduleRetry();
      return SyncReport(pushed: push.pushed, failed: push.failed);
    } on Object catch (e) {
      developer.log('Pull failed: ${e.runtimeType}', name: 'SyncEngine');
      _setStatus(const SyncStatus.error('Couldn\'t download your latest changes. We\'ll try again soon.'));
      _scheduleRetry();
      return SyncReport(pushed: push.pushed, failed: push.failed);
    }

    if (push.failed > 0) {
      _setStatus(SyncStatus.error(
        push.failed == 1
            ? '1 change couldn\'t be uploaded yet. We\'ll retry automatically.'
            : '${push.failed} changes couldn\'t be uploaded yet. We\'ll retry automatically.',
      ));
      _scheduleRetry();
    } else {
      final now = _clock.now();
      await _setPreference(lastSyncPreferenceKey, now.millisecondsSinceEpoch.toString());
      _setStatus(SyncStatus.idle(lastSyncedAt: now));
    }
    return SyncReport(
      pushed: push.pushed,
      failed: push.failed,
      pulled: pull.pulled,
      applied: pull.applied,
      skipped: pull.skipped,
    );
  }

  Future<_PushResult> _push(RemoteSyncGateway gateway, {required bool ignoreBackoff}) async {
    final now = _clock.nowMs();
    final items = await _db.select(_db.syncQueue).get();
    final order = {for (final (i, t) in kSyncedTables.indexed) t: i};
    items.sort((a, b) {
      final byTable = (order[a.entityTable] ?? 99).compareTo(order[b.entityTable] ?? 99);
      return byTable != 0 ? byTable : a.id.compareTo(b.id);
    });

    var pushed = 0;
    var failed = 0;
    for (final item in items) {
      if (!ignoreBackoff && item.nextAttemptAt != null && item.nextAttemptAt! > now) {
        failed++;
        continue;
      }
      final codec = _codecs[item.entityTable];
      if (codec == null) {
        await _deleteQueueItem(item.id);
        continue;
      }
      final json = await codec.loadJson(item.entityId);
      if (json == null) {
        // Row no longer exists locally (hard-deleted by a merge or a wipe).
        await _deleteQueueItem(item.id);
        continue;
      }
      try {
        await gateway.push(item.entityTable, item.entityId, json);
      } on SyncException catch (e) {
        if (e.isOffline) {
          return _PushResult(pushed: pushed, failed: failed + 1, offline: true);
        }
        failed++;
        await _recordFailure(item, e.userMessage, permanent: e.isPermanent);
        continue;
      } on Object catch (e) {
        failed++;
        await _recordFailure(item, e.runtimeType.toString());
        continue;
      }
      pushed++;
      await _db.transaction(() async {
        final pushedUpdatedAt = json['updatedAt'] as int;
        await codec.markClean(item.entityId, pushedUpdatedAt);
        final current = await codec.meta(item.entityId);
        // Only drop the queue entry if nothing changed while uploading.
        if (current == null || current.updatedAt == pushedUpdatedAt) {
          await _deleteQueueItem(item.id);
        } else {
          await (_db.update(_db.syncQueue)..where((q) => q.id.equals(item.id))).write(
            const SyncQueueCompanion(attempts: Value(0), nextAttemptAt: Value(null), lastError: Value(null)),
          );
        }
      });
    }
    return _PushResult(pushed: pushed, failed: failed, offline: false);
  }

  /// Delay before retry number [attempts] (1-based): base × 2^(n-1), capped.
  Duration backoffFor(int attempts) {
    final factor = math.pow(2, math.max(0, attempts - 1)).toInt();
    final ms = baseBackoff.inMilliseconds * factor;
    return ms >= maxBackoff.inMilliseconds || ms <= 0 ? maxBackoff : Duration(milliseconds: ms);
  }

  Future<void> _recordFailure(SyncQueueRow item, String error, {bool permanent = false}) async {
    final attempts = item.attempts + 1;
    final delay = permanent ? maxBackoff : backoffFor(attempts);
    await (_db.update(_db.syncQueue)..where((q) => q.id.equals(item.id))).write(
      SyncQueueCompanion(
        attempts: Value(attempts),
        lastError: Value(error.length > 200 ? error.substring(0, 200) : error),
        nextAttemptAt: Value(_clock.nowMs() + delay.inMilliseconds),
      ),
    );
  }

  Future<void> _deleteQueueItem(int id) => (_db.delete(_db.syncQueue)..where((q) => q.id.equals(id))).go();

  Future<_PullResult> _pull(RemoteSyncGateway gateway) async {
    var pulled = 0;
    var applied = 0;
    var skipped = 0;
    for (final table in kSyncedTables) {
      final cursorKey = '$cursorPreferencePrefix$table';
      final cursor = int.tryParse(await _getPreference(cursorKey) ?? '') ?? 0;
      final since = cursor == 0 ? 0 : math.max(0, cursor - pullOverlap.inMilliseconds);
      final docs = await gateway.pullSince(table, since);
      var maxSeen = cursor;
      for (final doc in docs) {
        pulled++;
        final remoteUpdatedAt = (doc['updatedAt'] as num?)?.toInt();
        if (remoteUpdatedAt != null && remoteUpdatedAt > maxSeen) maxSeen = remoteUpdatedAt;
        if (await applyRemote(table, doc)) {
          applied++;
        } else {
          skipped++;
        }
      }
      if (maxSeen > cursor) await _setPreference(cursorKey, maxSeen.toString());
    }
    return _PullResult(pulled: pulled, applied: applied, skipped: skipped);
  }

  /// Merges one remote document into the local database with LWW semantics.
  /// Returns true when the local database changed.
  Future<bool> applyRemote(String table, Map<String, Object?> doc) async {
    final codec = _codecs[table];
    if (codec == null) return false;
    final id = doc['id']?.toString();
    final remoteUpdatedAt = (doc['updatedAt'] as num?)?.toInt();
    if (id == null || id.isEmpty || remoteUpdatedAt == null) return false;
    final row = codec.decode(doc);
    if (row == null) {
      developer.log('Skipped malformed remote row in $table', name: 'SyncEngine');
      return false;
    }
    try {
      return await _db.transaction(() async {
        final local = await codec.meta(id);
        if (local != null && local.updatedAt >= remoteUpdatedAt) {
          return false; // Local is newer or equal: keep it (and its pending upload).
        }
        final conflict = await codec.naturalKeyConflict(doc);
        if (conflict != null) {
          final remoteWins = remoteUpdatedAt > conflict.updatedAt ||
              (remoteUpdatedAt == conflict.updatedAt && id.compareTo(conflict.id) > 0);
          if (!remoteWins) return false;
          await codec.hardDelete(conflict.id);
          await (_db.delete(_db.syncQueue)
                ..where((q) => q.entityTable.equals(table) & q.entityId.equals(conflict.id)))
              .go();
        }
        await codec.upsert(row);
        await (_db.delete(_db.syncQueue)..where((q) => q.entityTable.equals(table) & q.entityId.equals(id)))
            .go();
        return true;
      });
    } on Object catch (e) {
      // Typically a foreign-key violation for a child whose parent was never
      // synced. The row is skipped; it will be retried on the next full pull.
      developer.log('Could not apply remote row in $table: ${e.runtimeType}', name: 'SyncEngine');
      return false;
    }
  }

  Future<String?> _getPreference(String key) async {
    final row = await (_db.select(_db.preferences)..where((p) => p.key.equals(key))).getSingleOrNull();
    return row?.value;
  }

  Future<void> _setPreference(String key, String value) =>
      _db.into(_db.preferences).insertOnConflictUpdate(PreferencesCompanion.insert(key: key, value: value));

  void _setStatus(SyncStatus status) {
    if (_disposed || status == _status) return;
    _status = status;
    _statusController.add(status);
  }

  void _scheduleSync(Duration delay) {
    if (!autoSync || _gateway == null || _disposed) return;
    _debounceTimer?.cancel();
    _debounceTimer = Timer(delay, () => unawaited(syncNow()));
  }

  void _scheduleRetry() {
    if (!autoSync || _gateway == null || _disposed) return;
    _retryTimer?.cancel();
    unawaited(() async {
      final rows = await (_db.select(_db.syncQueue)
            ..where((q) => q.nextAttemptAt.isNotNull())
            ..orderBy([(q) => OrderingTerm.asc(q.nextAttemptAt)])
            ..limit(1))
          .get();
      final at = rows.isEmpty ? _clock.nowMs() + baseBackoff.inMilliseconds : rows.first.nextAttemptAt!;
      final wait = Duration(milliseconds: math.max(1000, at - _clock.nowMs()));
      if (_disposed) return;
      _retryTimer = Timer(wait, () => unawaited(syncNow()));
    }());
  }

  /// Stops timers and closes the status stream.
  void dispose() {
    _disposed = true;
    _debounceTimer?.cancel();
    _retryTimer?.cancel();
    _statusController.close();
  }
}

class _PushResult {
  const _PushResult({required this.pushed, required this.failed, required this.offline});
  final int pushed;
  final int failed;
  final bool offline;
}

class _PullResult {
  const _PullResult({required this.pulled, required this.applied, required this.skipped});
  final int pulled;
  final int applied;
  final int skipped;
}
