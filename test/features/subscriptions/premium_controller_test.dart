import 'package:daylight/core/services/service_providers.dart';
import 'package:daylight/features/subscriptions/application/premium_controller.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/services/fakes.dart';
import '../../shared/harness.dart';
import 'premium_test_app.dart';

void main() {
  final now = DateTime(2026, 3, 11, 9);

  group('describePurchase', () {
    test('success never celebrates without a premium entitlement', () {
      expect(describePurchase(const PurchaseFlowState.success(), premium: false).stage, PurchaseStage.unlocking);
      expect(describePurchase(const PurchaseFlowState.success(), premium: true).stage, PurchaseStage.celebrating);
    });

    test('maps every flow state', () {
      PurchaseStage s(PurchaseFlowState f) => describePurchase(f, premium: false).stage;
      expect(s(const PurchaseFlowState.idle()), PurchaseStage.idle);
      expect(s(const PurchaseFlowState.pending()), PurchaseStage.pending);
      expect(s(const PurchaseFlowState.verifying()), PurchaseStage.verifying);
      expect(s(const PurchaseFlowState.cancelled()), PurchaseStage.cancelled);
      expect(s(const PurchaseFlowState.nothingToRestore()), PurchaseStage.nothingToRestore);
      final err = describePurchase(const PurchaseFlowState.error('x'), premium: false);
      expect(err.stage, PurchaseStage.error);
      expect(err.message, 'x');
      expect(err.dismissible, isTrue);
      expect(describePurchase(const PurchaseFlowState.pending(), premium: false).busy, isTrue);
    });
  });

  group('describePlan', () {
    final expiry = DateTime(2026, 4, 10, 12);

    test('free and active plans', () {
      expect(describePlan(Entitlement.free, now).isPremium, isFalse);
      expect(describePlan(Entitlement.free, now).tone, PlanTone.free);
      final active = describePlan(Entitlement(status: EntitlementStatus.active, expiryDate: expiry), now);
      expect(active.isPremium, isTrue);
      expect(active.detail, contains('renews on April 10, 2026'));
    });

    test('grace period and cancelled keep access with a warning', () {
      final grace = describePlan(Entitlement(status: EntitlementStatus.inGracePeriod, expiryDate: expiry), now);
      expect(grace.isPremium, isTrue);
      expect(grace.tone, PlanTone.warning);
      final canceled = describePlan(Entitlement(status: EntitlementStatus.canceled, expiryDate: expiry), now);
      expect(canceled.detail, contains('Auto-renew is off'));
    });

    test('expired, revoked and on-hold fall back to free without losing data', () {
      final expired =
          describePlan(Entitlement(status: EntitlementStatus.active, expiryDate: DateTime(2026, 3, 1)), now);
      expect(expired.isPremium, isFalse);
      expect(expired.detail, contains('ended on March 1, 2026'));
      expect(expired.detail, contains('still here'));
      expect(describePlan(const Entitlement(status: EntitlementStatus.revoked), now).detail, contains('revoked'));
      expect(describePlan(const Entitlement(status: EntitlementStatus.onHold), now).detail, contains('on hold'));
    });
  });

  group('PremiumActions', () {
    late Harness h;
    setUp(() => h = Harness());
    tearDown(() => h.dispose());

    ProviderContainer container(FakeBillingService billing, {AuthUser? user}) {
      final c = ProviderContainer(overrides: [
        databaseProvider.overrideWithValue(h.db),
        clockProvider.overrideWithValue(h.clock),
        billingServiceProvider.overrideWithValue(billing),
        authServiceProvider.overrideWithValue(FakeAuthService(user: user)),
        entitlementServiceProvider.overrideWithValue(FakeEntitlementService()),
      ]);
      addTearDown(c.dispose);
      c.listen(authStateProvider, (_, _) {});
      c.listen(purchaseFlowStateProvider, (_, _) {});
      return c;
    }

    test('subscribe and restore require an account', () async {
      final billing = FakeBillingService(offer: monthlyOffer());
      final c = container(billing);
      await Future<void>.delayed(Duration.zero);
      final actions = c.read(premiumActionsProvider);
      expect(await actions.subscribe(monthlyOffer()), PurchaseRequestOutcome.needsSignIn);
      expect(await actions.restore(), PurchaseRequestOutcome.needsSignIn);
      expect(billing.buyCalls, 0);
      expect(billing.restoreCalls, 0);
    });

    test('signed-in users start purchases; busy flows are not restarted', () async {
      final billing = FakeBillingService(offer: monthlyOffer());
      final c = container(billing, user: signedInUser);
      await Future<void>.delayed(Duration.zero);
      final actions = c.read(premiumActionsProvider);
      expect(await actions.subscribe(monthlyOffer()), PurchaseRequestOutcome.started);
      expect(billing.buyCalls, 1);

      billing.emit(const PurchaseFlowState.pending());
      await Future<void>.delayed(Duration.zero);
      expect(await actions.subscribe(monthlyOffer()), PurchaseRequestOutcome.busy);
      expect(billing.buyCalls, 1);
    });

    test('store snapshot reflects availability and the Play offer', () async {
      final billing = FakeBillingService(offer: monthlyOffer(), available: false);
      final c = container(billing);
      final sub = c.listen(premiumStoreProvider, (_, _) {});
      expect((await c.read(premiumStoreProvider.future)).canPurchase, isFalse);
      billing.available = true;
      c.invalidate(premiumStoreProvider);
      final snap = await c.read(premiumStoreProvider.future);
      expect(snap.canPurchase, isTrue);
      expect(snap.offer!.priceLabel, 'R 31,50 / month');
      sub.close();
    });
  });
}
