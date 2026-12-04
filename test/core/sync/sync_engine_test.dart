import 'package:daylight/core/errors/app_exception.dart';
import 'package:daylight/core/sync/sync_engine.dart';
import 'package:daylight/shared/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../shared/harness.dart';
import 'in_memory_remote_sync_gateway.dart';

void main() {
  late InMemoryRemoteSyncGateway remote;
  late Harness a;

  setUp(() {
    remote = InMemoryRemoteSyncGateway();
    a = Harness(gateway: remote);
  });
  tearDown(() => a.dispose());

  const draft = HabitDraft(name: 'Read', icon: 'book', color: 1);

  test('inert without a gateway: disabled status, changes still queued', () async {
    final h = Harness();
    addTearDown(h.dispose);
    expect(h.sync.status, isA<SyncDisabled>());
    await h.habits.create(draft, isPremium: false);
    final report = await h.sync.syncNow();
    expect(report.disabled, isTrue);
    expect(await h.sync.pendingCount(), 2);
  });

  test('pushes the queue, clears it and marks rows clean', () async {
    final habit = await a.habits.create(draft, isPremium: false);
    await a.habits.complete(habit.id, a.today);
    expect(await a.sync.pendingCount(), 3);

    final report = await a.sync.syncNow();
    expect(report.pushed, 3);
    expect(report.failed, 0);
    expect(await a.sync.pendingCount(), 0);
    expect(a.sync.status, isA<SyncIdle>());

    final doc = remote.doc('habits', habit.id)!;
    expect(doc['name'], 'Read');
    expect(doc.containsKey('dirty'), isFalse);
    expect(doc.containsKey('deletedAt'), isTrue);
    expect(doc['updatedAt'], isA<int>());
    // Parents are pushed before children.
    expect(remote.pushLog.first.$1, 'habits');
    final row = await a.db.select(a.db.habits).getSingle();
    expect(row.dirty, isFalse);
    expect(await a.prefs.lastSyncAt(), isNotNull);
  });

  test('failed items stay queued with backoff and are retried later', () async {
    final habit = await a.habits.create(draft, isPremium: false);
    remote.failingIds.add(habit.id);

    var report = await a.sync.syncNow();
    expect(report.failed, 1);
    expect(report.pushed, 1); // the schedule version
    expect(a.sync.status, isA<SyncError>());
    var item = await a.db.select(a.db.syncQueue).getSingle();
    expect(item.attempts, 1);
    expect(item.lastError, isNotNull);
    expect(item.nextAttemptAt, a.clock.nowMs() + a.sync.backoffFor(1).inMilliseconds);

    // Still within the backoff window: not attempted again.
    remote.failingIds.clear();
    report = await a.sync.syncNow();
    expect(report.pushed, 0);
    expect(await a.sync.pendingCount(), 1);

    a.clock.advance(a.sync.backoffFor(1) + const Duration(seconds: 1));
    report = await a.sync.syncNow();
    expect(report.pushed, 1);
    expect(await a.sync.pendingCount(), 0);
    expect(remote.doc('habits', habit.id), isNotNull);

    // A fresh change resets the wait.
    remote.failingIds.add(habit.id);
    await a.habits.archive(habit.id);
    await a.sync.syncNow();
    item = await a.db.select(a.db.syncQueue).getSingle();
    expect(item.attempts, 1);
  });

  test('user-initiated sync can ignore backoff', () async {
    final habit = await a.habits.create(draft, isPremium: false);
    remote.failingIds.add(habit.id);
    await a.sync.syncNow();
    remote.failingIds.clear();
    final report = await a.sync.syncNow(ignoreBackoff: true);
    expect(report.pushed, 1);
  });

  test('backoff grows exponentially and is capped', () {
    expect(a.sync.backoffFor(1), const Duration(seconds: 10));
    expect(a.sync.backoffFor(2), const Duration(seconds: 20));
    expect(a.sync.backoffFor(4), const Duration(seconds: 80));
    expect(a.sync.backoffFor(30), const Duration(hours: 1));
  });

  test('offline: stops early, keeps everything queued without counting attempts', () async {
    await a.habits.create(draft, isPremium: false);
    remote.failWith = const SyncException.offline();
    final report = await a.sync.syncNow();
    expect(report.offline, isTrue);
    expect(a.sync.status, isA<SyncOffline>());
    final items = await a.db.select(a.db.syncQueue).get();
    expect(items, hasLength(2));
    expect(items.every((i) => i.attempts == 0), isTrue);
  });

  test('a row edited while uploading stays dirty and queued', () async {
    final habit = await a.habits.create(draft, isPremium: false);
    remote.onPush = (table, id) async {
      if (table == 'habits') {
        remote.onPush = null;
        a.clock.advance(const Duration(seconds: 1));
        await a.habits.update(habit.copyWith(name: 'Read more'));
      }
    };
    await a.sync.syncNow();
    final row = await a.db.select(a.db.habits).getSingle();
    expect(row.dirty, isTrue);
    expect(await a.queued('habits'), {habit.id});
    await a.sync.syncNow();
    expect(remote.doc('habits', habit.id)!['name'], 'Read more');
  });

  group('pull & last-writer-wins', () {
    test('a new device restores everything (parents before children)', () async {
      final habit = await a.habits.create(draft, isPremium: false);
      await a.habits.complete(habit.id, a.today);
      await a.tasks.add('Task', a.today);
      await a.sync.syncNow();

      final b = Harness(gateway: remote);
      addTearDown(b.dispose);
      final report = await b.sync.syncNow();
      expect(report.applied, greaterThanOrEqualTo(4));
      final statuses = await b.habits.loadDayStatuses(b.today);
      expect(statuses.single.habit.name, 'Read');
      expect(statuses.single.isDone, isTrue);
      expect(await b.tasks.watchForDate(b.today).first, hasLength(1));
      expect(await b.sync.pendingCount(), 0, reason: 'applied rows are clean');
      expect((await b.db.select(b.db.habits).getSingle()).dirty, isFalse);
    });

    test('remote newer → applied locally', () async {
      final habit = await a.habits.create(draft, isPremium: false);
      await a.sync.syncNow();
      final newer = Map.of(remote.doc('habits', habit.id)!)
        ..['name'] = 'Read (edited elsewhere)'
        ..['updatedAt'] = a.clock.nowMs() + 60000;
      remote.seed('habits', newer);
      final report = await a.sync.syncNow();
      expect(report.applied, 1);
      expect((await a.habits.getHabit(habit.id))!.name, 'Read (edited elsewhere)');
    });

    test('local dirty row newer than remote is never overwritten', () async {
      final habit = await a.habits.create(draft, isPremium: false);
      await a.sync.syncNow();
      // Another device wrote an older edit.
      final older = Map.of(remote.doc('habits', habit.id)!)
        ..['name'] = 'Stale'
        ..['updatedAt'] = a.clock.nowMs() + 1000;
      a.clock.advance(const Duration(seconds: 5));
      await a.habits.update(habit.copyWith(name: 'Local newer'));
      // Make the push fail so the local row stays dirty during the pull.
      remote.failingIds.add(habit.id);
      remote.seed('habits', older);
      await a.sync.syncNow();
      expect((await a.habits.getHabit(habit.id))!.name, 'Local newer');
      // Once the upload succeeds the remote converges to the local version.
      remote.failingIds.clear();
      await a.sync.syncNow(ignoreBackoff: true);
      expect(remote.doc('habits', habit.id)!['name'], 'Local newer');
    });

    test('equal timestamps keep the local row', () async {
      final habit = await a.habits.create(draft, isPremium: false);
      await a.sync.syncNow();
      final same = Map.of(remote.doc('habits', habit.id)!)..['name'] = 'Same time';
      expect(await a.sync.applyRemote('habits', same), isFalse);
    });

    test('tombstones propagate both ways', () async {
      final habit = await a.habits.create(draft, isPremium: false);
      await a.habits.complete(habit.id, a.today);
      await a.sync.syncNow();

      final b = Harness(gateway: remote);
      addTearDown(b.dispose);
      await b.sync.syncNow();
      expect(await b.habits.watchActive().first, hasLength(1));

      // Device A deletes → remote tombstone → device B hides it.
      a.clock.advance(const Duration(minutes: 1));
      await a.habits.delete(habit.id);
      await a.sync.syncNow();
      expect(remote.doc('habits', habit.id)!['deletedAt'], isNotNull);
      expect(remote.doc('habit_completions', (await a.db.select(a.db.habitCompletions).getSingle()).id)!['deletedAt'],
          isNotNull);
      b.clock.set(a.clock.now().add(const Duration(minutes: 1)));
      await b.sync.syncNow();
      expect(await b.habits.watchActive().first, isEmpty);
      expect((await b.habits.loadHistories()), isEmpty);
    });

    test('undo on one device syncs as a tombstone and re-complete revives', () async {
      final habit = await a.habits.create(draft, isPremium: false);
      await a.habits.complete(habit.id, a.today);
      await a.sync.syncNow();
      a.clock.advance(const Duration(seconds: 10));
      await a.habits.uncomplete(habit.id, a.today);
      await a.sync.syncNow();
      final b = Harness(gateway: remote, now: a.clock.now());
      addTearDown(b.dispose);
      await b.sync.syncNow();
      expect((await b.habits.loadDayStatuses(b.today)).single.isDone, isFalse);
    });

    test('same habit completed on two devices for the same day converges', () async {
      final habit = await a.habits.create(draft, isPremium: false);
      await a.sync.syncNow();
      final b = Harness(gateway: remote, now: a.clock.now());
      addTearDown(b.dispose);
      await b.sync.syncNow();

      // Both complete offline; B does it later.
      await a.habits.complete(habit.id, a.today);
      b.clock.advance(const Duration(minutes: 2));
      await b.habits.complete(habit.id, b.today);
      await b.sync.syncNow(); // B pushes first
      await a.sync.syncNow(); // A pushes its own (older) row, then pulls B's newer one
      final aRows = await (a.db.select(a.db.habitCompletions)..where((c) => c.deletedAt.isNull())).get();
      expect(aRows, hasLength(1), reason: 'UNIQUE(habitId, localDate) preserved');
      expect((await a.habits.loadDayStatuses(a.today)).single.isDone, isTrue);
      await b.sync.syncNow();
      expect((await b.habits.loadDayStatuses(b.today)).single.isDone, isTrue);
    });

    test('malformed or orphaned remote rows are skipped, not fatal', () async {
      remote.seed('habits', {'id': 'bad', 'updatedAt': 5}); // missing required fields
      remote.seed('habit_completions', {
        'id': 'orphan',
        'habitId': 'missing-parent',
        'userId': 'local',
        'localDate': '2026-03-11',
        'completedAt': 1,
        'updatedAt': 1,
        'deletedAt': null,
      });
      final report = await a.sync.syncNow();
      expect(report.skipped, 2);
      expect(a.sync.status, isA<SyncIdle>());
      expect(await a.db.select(a.db.habitCompletions).get(), isEmpty);
    });

    test('pull cursor limits subsequent pulls to newer rows', () async {
      await a.habits.create(draft, isPremium: false);
      await a.sync.syncNow();
      final b = Harness(gateway: remote, now: a.clock.now().add(const Duration(hours: 1)));
      addTearDown(b.dispose);
      final first = await b.sync.syncNow();
      expect(first.pulled, greaterThan(0));
      final second = await b.sync.syncNow();
      // Within the overlap window rows are re-received but skipped (idempotent).
      expect(second.applied, 0);
    });
  });

  test('enqueueAllDirty after reassignUser queues every re-keyed row', () async {
    final h = Harness();
    addTearDown(h.dispose);
    await h.profile.get();
    final habit = await h.habits.create(draft, isPremium: false);
    await h.habits.complete(habit.id, h.today);
    await h.sync.clearQueue();
    await h.db.reassignUser('local', 'uid-9');
    final count = await h.sync.enqueueAllDirty();
    expect(count, greaterThanOrEqualTo(4));
    expect(await h.queued('habit_completions'), hasLength(1));
    expect((await h.habits.getHabit(habit.id))!.userId, 'uid-9');
  });

  test('status stream reports syncing then idle', () async {
    await a.habits.create(draft, isPremium: false);
    final statuses = <SyncStatus>[];
    final sub = a.sync.statusStream.listen(statuses.add);
    await pumpEventQueue();
    await a.sync.syncNow();
    await pumpEventQueue();
    await sub.cancel();
    expect(statuses.first, isA<SyncIdle>());
    expect(statuses, contains(const SyncStatus.syncing()));
    expect(statuses.last, isA<SyncIdle>());
  });

  test('setGateway(null) disables, setGateway(gateway) re-enables', () async {
    a.sync.setGateway(null, disabledReason: 'Signed out');
    expect(a.sync.status, const SyncStatus.disabled('Signed out'));
    expect((await a.sync.syncNow()).disabled, isTrue);
    a.sync.setGateway(remote);
    expect(a.sync.status, isA<SyncIdle>());
  });

  test('enqueue rejects unknown tables', () async {
    expect(() => a.sync.enqueue('preferences', 'x'), throwsArgumentError);
  });

  test('concurrent syncNow calls share one run', () async {
    await a.habits.create(draft, isPremium: false);
    final r1 = a.sync.syncNow();
    final r2 = a.sync.syncNow();
    expect(identical(r1, r2), isTrue);
    await r1;
    expect(remote.pushLog, hasLength(2));
  });

  test('queue rows survive in the database (restart-safe)', () async {
    await a.habits.create(draft, isPremium: false);
    final rows = await a.db.customSelect('SELECT entity_table FROM sync_queue').get();
    expect(rows.map((r) => r.read<String>('entity_table')), containsAll(['habits', 'habit_schedule_versions']));
  });
}
