/// Remote store for cloud sync (implemented by the platform module with
/// Firestore at `users/{uid}/{table}/{id}`).
///
/// Implementations should throw `SyncException.offline()` (core/errors) when
/// the device has no connectivity, and `SyncException(msg, isPermanent: true)`
/// for errors that will never succeed on retry (e.g. permission denied).
abstract class RemoteSyncGateway {
  /// Creates or replaces the document [id] in [table] with [json].
  /// [json] always contains `id`, `updatedAt` and `deletedAt` (tombstone).
  Future<void> push(String table, String id, Map<String, Object?> json);

  /// Documents of [table] whose `updatedAt` is greater than [updatedAfterMs].
  Future<List<Map<String, Object?>>> pullSince(String table, int updatedAfterMs);

  /// Deletes every document belonging to the signed-in user.
  Future<void> deleteAllUserData();
}
