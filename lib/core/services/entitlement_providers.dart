import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/providers.dart';
import 'service_providers.dart';

export 'entitlement_service.dart';

/// Server-verified entitlement source (free-only when Firebase is absent).
final entitlementServiceProvider = Provider<EntitlementService>((ref) {
  if (!ref.watch(cloudStatusProvider).isConfigured) return const FreeEntitlementService();
  return FirestoreEntitlementService(
    authState: ref.watch(authServiceProvider).authState,
    remote: FirestoreEntitlementRemoteSource(),
    cache: SubscriptionTableEntitlementCache(ref.watch(subscriptionCacheRepositoryProvider)),
  );
});

/// The current user's entitlement. Guests are always [Entitlement.free].
final entitlementProvider = StreamProvider<Entitlement>((ref) => ref.watch(entitlementServiceProvider).watch());

/// Whether Daylight Plus features are unlocked right now.
///
/// True only for a server-verified active / grace-period / canceled-but-not-
/// expired entitlement whose expiry is in the future (per [clockProvider]).
/// Re-evaluates itself at the expiry instant, so access ends on time even
/// while the app stays open offline.
final premiumProvider = Provider<bool>((ref) {
  final entitlement = ref.watch(entitlementProvider).value ?? Entitlement.free;
  final now = ref.watch(clockProvider).now();
  final premium = entitlement.isPremiumAt(now);
  final expiry = entitlement.expiryDate;
  if (premium && expiry != null) {
    final wait = expiry.difference(now) + const Duration(seconds: 1);
    // Timers longer than ~24 days overflow on some platforms; re-check daily.
    final capped = wait > const Duration(days: 1) ? const Duration(days: 1) : wait;
    final timer = Timer(capped, ref.invalidateSelf);
    ref.onDispose(timer.cancel);
  }
  return premium;
});
