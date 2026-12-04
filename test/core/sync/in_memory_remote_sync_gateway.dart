import 'package:daylight/core/errors/app_exception.dart';
import 'package:daylight/core/sync/remote_sync_gateway.dart';

/// In-memory fake of the Firestore gateway for tests.
class InMemoryRemoteSyncGateway implements RemoteSyncGateway {
  /// table → id → document.
  final Map<String, Map<String, Map<String, Object?>>> store = {};

  /// Every push in order: (table, id).
  final List<(String, String)> pushLog = [];

  /// When set, every call throws this.
  Object? failWith;

  /// Ids whose push throws (simulates per-document failures).
  final Set<String> failingIds = {};

  int pullCalls = 0;

  /// Called before a push is stored (to simulate concurrent local edits).
  Future<void> Function(String table, String id)? onPush;

  @override
  Future<void> push(String table, String id, Map<String, Object?> json) async {
    if (failWith != null) throw failWith!;
    if (failingIds.contains(id)) throw const SyncException('Upload failed');
    await onPush?.call(table, id);
    pushLog.add((table, id));
    store.putIfAbsent(table, () => {})[id] = Map.of(json);
  }

  @override
  Future<List<Map<String, Object?>>> pullSince(String table, int updatedAfterMs) async {
    if (failWith != null) throw failWith!;
    pullCalls++;
    return [
      for (final doc in (store[table] ?? const {}).values)
        if (((doc['updatedAt'] as num?) ?? 0) > updatedAfterMs) Map.of(doc),
    ];
  }

  @override
  Future<void> deleteAllUserData() async {
    if (failWith != null) throw failWith!;
    store.clear();
  }

  Map<String, Object?>? doc(String table, String id) => store[table]?[id];

  /// Writes a document as if another device had pushed it.
  void seed(String table, Map<String, Object?> json) {
    store.putIfAbsent(table, () => {})[json['id']! as String] = Map.of(json);
  }
}
