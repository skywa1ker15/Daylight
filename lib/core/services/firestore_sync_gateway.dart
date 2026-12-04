import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../database/app_database.dart' show kSyncedTables;
import '../errors/app_exception.dart';
import '../sync/remote_sync_gateway.dart';
import 'app_logger.dart';

/// Firestore implementation of [RemoteSyncGateway].
///
/// Layout: `users/{uid}/{table}/{id}`. Every document carries `ownerUid`
/// (checked by `firestore.rules`) and a server timestamp; both are stripped
/// again when pulling so the sync engine only sees its own columns.
class FirestoreSyncGateway implements RemoteSyncGateway {
  FirestoreSyncGateway({required this.uid, FirebaseFirestore? firestore, this.pageSize = 300})
      : _db = firestore ?? FirebaseFirestore.instance;

  final String uid;
  final FirebaseFirestore _db;
  final int pageSize;

  static const String ownerField = 'ownerUid';
  static const String serverTimeField = 'serverUpdatedAt';
  static const Duration _timeout = Duration(seconds: 30);

  /// Firestore allows at most 500 writes per batch.
  static const int _maxBatch = 450;

  DocumentReference<Map<String, dynamic>> get _userDoc => _db.collection('users').doc(uid);

  CollectionReference<Map<String, dynamic>> _collection(String table) {
    if (!kSyncedTables.contains(table)) {
      throw SyncException('Unknown table "$table".', isPermanent: true);
    }
    return _userDoc.collection(table);
  }

  @override
  Future<void> push(String table, String id, Map<String, Object?> json) => _guard(() async {
        if (id.isEmpty || id.contains('/')) {
          throw const SyncException('Invalid document id.', isPermanent: true);
        }
        final data = <String, Object?>{
          ...stripServerFields(json),
          'id': id,
          ownerField: uid,
          serverTimeField: FieldValue.serverTimestamp(),
        };
        await _collection(table).doc(id).set(data);
      });

  @override
  Future<List<Map<String, Object?>>> pullSince(String table, int updatedAfterMs) => _guard(() async {
        final results = <Map<String, Object?>>[];
        Query<Map<String, dynamic>> base =
            _collection(table).where('updatedAt', isGreaterThan: updatedAfterMs).orderBy('updatedAt').limit(pageSize);
        DocumentSnapshot<Map<String, dynamic>>? last;
        while (true) {
          final query = last == null ? base : base.startAfterDocument(last);
          final snap = await query.get();
          for (final doc in snap.docs) {
            results.add(fromFirestore(doc.id, doc.data()));
          }
          if (snap.docs.length < pageSize) break;
          last = snap.docs.last;
        }
        return results;
      });

  @override
  Future<void> deleteAllUserData() => _guard(() async {
        for (final table in kSyncedTables) {
          final col = _userDoc.collection(table);
          while (true) {
            final snap = await col.limit(_maxBatch).get();
            if (snap.docs.isEmpty) break;
            final batch = _db.batch();
            for (final doc in snap.docs) {
              batch.delete(doc.reference);
            }
            await batch.commit();
            if (snap.docs.length < _maxBatch) break;
          }
        }
        await _userDoc.delete();
      });

  /// Removes fields owned by the server/rules layer.
  static Map<String, Object?> stripServerFields(Map<String, Object?> json) =>
      Map<String, Object?>.of(json)..removeWhere((k, _) => k == ownerField || k == serverTimeField);

  /// Converts a Firestore document to plain sync JSON (Timestamps → UTC ms).
  static Map<String, Object?> fromFirestore(String id, Map<String, dynamic> data) {
    final out = <String, Object?>{};
    data.forEach((key, value) {
      if (key == ownerField || key == serverTimeField) return;
      out[key] = value is Timestamp ? value.millisecondsSinceEpoch : value;
    });
    out['id'] = out['id'] ?? id;
    return out;
  }

  Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body().timeout(_timeout);
    } on SyncException {
      rethrow;
    } on TimeoutException {
      throw const SyncException.offline();
    } on FirebaseException catch (e) {
      throw mapFirestoreError(e);
    } catch (e, st) {
      AppLogger.warning('Unexpected sync gateway error.', e, st);
      throw const SyncException('Sync failed. We\'ll retry automatically.');
    }
  }

  /// Maps Firestore error codes to [SyncException]s the engine understands.
  static SyncException mapFirestoreError(FirebaseException e) => switch (e.code) {
        'unavailable' || 'deadline-exceeded' => const SyncException.offline(),
        'permission-denied' => const SyncException('Cloud sync was refused for this account.', isPermanent: true),
        'invalid-argument' || 'failed-precondition' || 'out-of-range' =>
          const SyncException('This item could not be synced.', isPermanent: true),
        'unauthenticated' => const SyncException('Please sign in again to sync.'),
        'resource-exhausted' => const SyncException('Cloud sync is busy. We\'ll retry shortly.'),
        _ => const SyncException('Sync failed. We\'ll retry automatically.'),
      };
}
