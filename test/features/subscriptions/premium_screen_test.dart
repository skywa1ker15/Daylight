import 'package:daylight/core/services/service_providers.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/harness.dart';
import 'premium_test_app.dart';

/// Delivers stream events without waiting for spinners to settle.
Future<void> flush(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
    await tester.pump(const Duration(milliseconds: 200));
  }
}

void main() {
  late Harness h;
  setUp(() => h = Harness());
  tearDown(() => h.dispose());

  testWidgets('unavailable billing shows an honest store notice and no subscribe button', (tester) async {
    final app = PremiumTestApp(h, available: false);
    await app.pump(tester);

    expect(find.text('Subscriptions are not available in this build or region'), findsOneWidget);
    expect(find.textContaining('Billing unavailable (fake).'), findsOneWidget);
    expect(find.textContaining('Subscribe'), findsNothing);
    expect(find.textContaining('R29.99'), findsNothing);
    // Benefits are still explained.
    expect(find.text('Unlimited habits'), findsOneWidget);
    expect(find.text('Cloud backup & sync'), findsOneWidget);
    expect(find.text('Free'), findsOneWidget);
  });

  testWidgets('available billing without a Play product shows the not-configured notice', (tester) async {
    final app = PremiumTestApp(h);
    await app.pump(tester);
    expect(find.text('Subscriptions are not available in this build or region'), findsOneWidget);
    expect(find.textContaining('Play Console'), findsOneWidget);

    // "Check again" reloads products from the store.
    app.billing.offer = monthlyOffer();
    await tester.tap(find.text('Check again'));
    await app.settle(tester);
    expect(find.text('R 31,50'), findsOneWidget);
  });

  testWidgets('shows the Play-provided price and period and subscribes', (tester) async {
    final app = PremiumTestApp(h, offer: monthlyOffer());
    await app.pump(tester);

    expect(find.text('R 31,50'), findsOneWidget);
    expect(find.text('/ month'), findsOneWidget);
    expect(find.textContaining('Billed monthly'), findsOneWidget);
    expect(find.textContaining('free trial'), findsNothing);

    await tester.tap(find.text('Subscribe · R 31,50 / month'));
    await app.settle(tester);
    expect(app.billing.buyCalls, 1);
    // Tapping never unlocks anything by itself.
    expect(find.text('Welcome to Daylight Plus'), findsNothing);
    expect(find.text('Free'), findsOneWidget);
  });

  testWidgets('trial information appears only when Play reports a trial', (tester) async {
    final app = PremiumTestApp(h, offer: monthlyOffer(trial: FreeTrial(BillingPeriod.tryParse('P7D')!)));
    await app.pump(tester);
    expect(find.text('Start 7 days free trial'), findsOneWidget);
    expect(find.textContaining('Free for 7 days, then R 31,50 / month'), findsOneWidget);
  });

  testWidgets('guests are asked to sign in before subscribing', (tester) async {
    final app = PremiumTestApp(h, offer: monthlyOffer(), user: null);
    await app.pump(tester);

    expect(find.text('An account is needed to subscribe'), findsOneWidget);
    await tester.tap(find.text('Sign in to subscribe'));
    await app.settle(tester);
    expect(find.text('stub:/auth'), findsOneWidget);
    expect(app.billing.buyCalls, 0);
  });

  testWidgets('guest restore explains sign-in and routes to auth', (tester) async {
    final app = PremiumTestApp(h, offer: monthlyOffer(), user: null);
    await app.pump(tester);
    await tester.tap(find.text('Restore purchases'));
    await app.settle(tester);
    expect(find.text('Sign in to continue'), findsOneWidget);
    await tester.tap(find.text('Sign in'));
    await app.settle(tester);
    expect(find.text('stub:/auth'), findsOneWidget);
    expect(app.billing.restoreCalls, 0);
  });

  testWidgets('pending purchase explains what happens next and blocks subscribing', (tester) async {
    final app = PremiumTestApp(h, offer: monthlyOffer());
    await app.pump(tester);
    app.billing.emit(const PurchaseFlowState.pending());
    await app.settle(tester);

    expect(find.text('Purchase pending'), findsOneWidget);
    await tester.tap(find.text('Subscribe · R 31,50 / month'));
    await app.settle(tester);
    expect(app.billing.buyCalls, 0);
  });

  testWidgets('verifying shows progress', (tester) async {
    final app = PremiumTestApp(h, offer: monthlyOffer());
    await app.pump(tester);
    app.billing.emit(const PurchaseFlowState.verifying());
    await flush(tester);
    expect(find.text('Verifying your purchase'), findsOneWidget);
  });

  testWidgets('success celebrates only once the server entitlement is premium', (tester) async {
    final app = PremiumTestApp(h, offer: monthlyOffer());
    await app.pump(tester);

    app.billing.emit(const PurchaseFlowState.success());
    await flush(tester);
    expect(find.text('Purchase confirmed'), findsOneWidget);
    expect(find.text('Welcome to Daylight Plus'), findsNothing);

    app.entitlements.emit(app.active());
    await app.settle(tester);
    expect(find.text('Welcome to Daylight Plus'), findsOneWidget);
    expect(find.textContaining('renews on April 10, 2026'), findsOneWidget);
  });

  testWidgets('cancelled and error states are explained and dismissible', (tester) async {
    final app = PremiumTestApp(h, offer: monthlyOffer());
    await app.pump(tester);

    app.billing.emit(const PurchaseFlowState.cancelled());
    await app.settle(tester);
    expect(find.text('Purchase cancelled'), findsOneWidget);

    app.billing.emit(const PurchaseFlowState.error('Google Play is unreachable.'));
    await app.settle(tester);
    expect(find.text('Google Play is unreachable.'), findsOneWidget);
    await tester.tap(find.byWidgetPredicate((w) => w is DaylightIconButton && w.tooltip == 'Dismiss'));
    await app.settle(tester);
    expect(find.text('Google Play is unreachable.'), findsNothing);
  });

  testWidgets('restore purchases calls the billing service', (tester) async {
    final app = PremiumTestApp(h, offer: monthlyOffer());
    await app.pump(tester);
    await tester.tap(find.text('Restore purchases'));
    await app.settle(tester);
    expect(app.billing.restoreCalls, 1);

    app.billing.emit(const PurchaseFlowState.nothingToRestore());
    await app.settle(tester);
    expect(find.text('Nothing to restore'), findsOneWidget);
  });

  testWidgets('Plus members see plan status and can manage the subscription', (tester) async {
    final app = PremiumTestApp(h, offer: monthlyOffer());
    app.entitlements.emit(app.active(status: EntitlementStatus.canceled));
    await app.pump(tester);

    expect(find.textContaining('Auto-renew is off'), findsOneWidget);
    expect(find.textContaining('April 10, 2026'), findsOneWidget);
    expect(find.textContaining('Subscribe'), findsNothing);

    await tester.tap(find.text('Manage subscription'));
    await app.settle(tester);
    expect(app.launched.single, app.billing.manageSubscriptionUri);
  });

  testWidgets('terms and privacy links open the legal screens', (tester) async {
    final app = PremiumTestApp(h, offer: monthlyOffer());
    await app.pump(tester);
    await tester.tap(find.text('Terms of Service'));
    await app.settle(tester);
    expect(find.text('stub:/legal/terms'), findsOneWidget);
    app.router.pop();
    await app.settle(tester);
    await tester.tap(find.text('Privacy Policy'));
    await app.settle(tester);
    expect(find.text('stub:/legal/privacy'), findsOneWidget);
  });

  testWidgets('renders in dark mode', (tester) async {
    final app = PremiumTestApp(h, offer: monthlyOffer());
    await app.pump(tester, mode: ThemeMode.dark);
    expect(find.text('Make every day count'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
