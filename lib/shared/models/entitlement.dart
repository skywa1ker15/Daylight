/// Server-verified subscription status. Persisted by [name].
enum EntitlementStatus {
  /// No subscription on record (free plan / guest).
  none,
  active,
  inGracePeriod,

  /// Auto-renew turned off; access continues until expiry.
  canceled,
  onHold,
  paused,
  expired,
  revoked,
  pending;

  static EntitlementStatus fromName(String? name) =>
      EntitlementStatus.values.firstWhere((s) => s.name == name, orElse: () => EntitlementStatus.none);
}

/// Daylight Plus entitlement snapshot. Only ever created from server-verified
/// data (Firestore `entitlements/{uid}` or its local mirror) — never from a
/// client-side purchase callback.
class Entitlement {
  const Entitlement({
    required this.status,
    this.productId,
    this.expiryDate,
    this.lastVerifiedAt,
  });

  static const Entitlement free = Entitlement(status: EntitlementStatus.none);

  final EntitlementStatus status;
  final String? productId;
  final DateTime? expiryDate;
  final DateTime? lastVerifiedAt;

  /// Premium only for active / grace-period / canceled-but-not-expired
  /// statuses with an expiry in the future.
  bool isPremiumAt(DateTime now) {
    const grantingStatuses = {
      EntitlementStatus.active,
      EntitlementStatus.inGracePeriod,
      EntitlementStatus.canceled,
    };
    if (!grantingStatuses.contains(status)) return false;
    final expiry = expiryDate;
    return expiry != null && expiry.isAfter(now);
  }

  bool get isPremium => isPremiumAt(DateTime.now());

  Entitlement copyWith({
    EntitlementStatus? status,
    String? productId,
    DateTime? expiryDate,
    DateTime? lastVerifiedAt,
  }) =>
      Entitlement(
        status: status ?? this.status,
        productId: productId ?? this.productId,
        expiryDate: expiryDate ?? this.expiryDate,
        lastVerifiedAt: lastVerifiedAt ?? this.lastVerifiedAt,
      );

  @override
  bool operator ==(Object other) =>
      other is Entitlement &&
      other.status == status &&
      other.productId == productId &&
      other.expiryDate == expiryDate &&
      other.lastVerifiedAt == lastVerifiedAt;

  @override
  int get hashCode => Object.hash(status, productId, expiryDate, lastVerifiedAt);

  @override
  String toString() => 'Entitlement(${status.name}, expires: $expiryDate)';
}
