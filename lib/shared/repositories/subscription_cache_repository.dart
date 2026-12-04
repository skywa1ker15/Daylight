import 'package:drift/drift.dart';

import '../../core/database/app_database.dart';
import '../../core/errors/app_exception.dart';
import '../models/entitlement.dart';

/// Offline mirror of the server-verified entitlement (`subscription_cache`).
///
/// Write **only** from server-verified snapshots (Firestore
/// `entitlements/{uid}`), never from a client purchase callback. The purchase
/// token is stored only as a SHA-256 reference.
class SubscriptionCacheRepository {
  SubscriptionCacheRepository(this._db);

  final AppDatabase _db;

  static final RegExp _sha256Hex = RegExp(r'^[0-9a-f]{64}$');

  Future<Entitlement?> read(String userId) async {
    final row =
        await (_db.select(_db.subscriptionCache)..where((s) => s.userId.equals(userId))).getSingleOrNull();
    return row == null ? null : _toEntitlement(row);
  }

  Stream<Entitlement?> watch(String userId) =>
      (_db.select(_db.subscriptionCache)..where((s) => s.userId.equals(userId)))
          .watchSingleOrNull()
          .map((r) => r == null ? null : _toEntitlement(r));

  Future<void> write({
    required String userId,
    required Entitlement entitlement,
    required String productId,
    required String purchaseTokenReference,
    required DateTime verifiedAt,
  }) async {
    if (!_sha256Hex.hasMatch(purchaseTokenReference)) {
      throw const ValidationException(
          'purchaseTokenReference', 'Purchase token reference must be a SHA-256 hex digest.');
    }
    await _db.into(_db.subscriptionCache).insertOnConflictUpdate(SubscriptionCacheCompanion.insert(
          userId: userId,
          productId: productId,
          purchaseTokenReference: purchaseTokenReference,
          status: entitlement.status.name,
          expiryDate: Value(entitlement.expiryDate?.millisecondsSinceEpoch),
          lastVerifiedAt: verifiedAt.millisecondsSinceEpoch,
        ));
  }

  Future<void> clear([String? userId]) async {
    final q = _db.delete(_db.subscriptionCache);
    if (userId != null) q.where((s) => s.userId.equals(userId));
    await q.go();
  }

  static Entitlement _toEntitlement(SubscriptionCacheRow r) => Entitlement(
        status: EntitlementStatus.fromName(r.status),
        productId: r.productId,
        expiryDate: r.expiryDate == null ? null : DateTime.fromMillisecondsSinceEpoch(r.expiryDate!, isUtc: true),
        lastVerifiedAt: DateTime.fromMillisecondsSinceEpoch(r.lastVerifiedAt, isUtc: true),
      );
}
