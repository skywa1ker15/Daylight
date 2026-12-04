import 'package:daylight/app/routes.dart';
import 'package:daylight/core/services/service_providers.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:daylight/features/subscriptions/application/premium_controller.dart';
import 'package:daylight/features/subscriptions/presentation/premium_screen.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/services/fakes.dart';
import '../../shared/harness.dart';

const signedInUser = AuthUser(uid: 'u1', email: 'a@example.com', providerIds: ['password']);

SubscriptionOffer monthlyOffer({FreeTrial? trial}) => SubscriptionOffer(
      productId: 'daylight_plus',
      basePlanId: 'monthly',
      offerId: null,
      offerToken: 'token',
      title: 'Daylight Plus',
      formattedPrice: 'R 31,50',
      priceAmountMicros: 31500000,
      currencyCode: 'ZAR',
      billingPeriod: BillingPeriod.tryParse('P1M')!,
      freeTrial: trial,
    );

/// Pumps the premium screen with fake billing / auth / entitlement services.
class PremiumTestApp {
  PremiumTestApp(this.h, {SubscriptionOffer? offer, bool available = true, AuthUser? user = signedInUser})
      : billing = FakeBillingService(offer: offer, available: available),
        auth = FakeAuthService(user: user);

  final Harness h;
  final FakeBillingService billing;
  final FakeAuthService auth;
  final FakeEntitlementService entitlements = FakeEntitlementService();
  final List<Uri> launched = [];
  late GoRouter router;

  DateTime get now => h.clock.now();

  Entitlement active({EntitlementStatus status = EntitlementStatus.active}) =>
      Entitlement(status: status, productId: 'daylight_plus', expiryDate: DateTime(2026, 4, 10, 12));

  Future<void> pump(WidgetTester tester, {ThemeMode mode = ThemeMode.light}) async {
    Haptics.enabled = false;
    tester.view.physicalSize = const Size(1170, 9000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    Widget stub(GoRouterState s) => Scaffold(body: Center(child: Text('stub:${s.uri.path}')));
    router = GoRouter(
      initialLocation: Routes.premium,
      routes: [
        GoRoute(path: Routes.premium, builder: (_, _) => const PremiumScreen()),
        GoRoute(path: Routes.auth, builder: (_, s) => stub(s)),
        GoRoute(path: Routes.terms, builder: (_, s) => stub(s)),
        GoRoute(path: Routes.privacy, builder: (_, s) => stub(s)),
        GoRoute(path: Routes.today, builder: (_, s) => stub(s)),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(h.db),
          clockProvider.overrideWithValue(h.clock),
          billingServiceProvider.overrideWithValue(billing),
          authServiceProvider.overrideWithValue(auth),
          entitlementServiceProvider.overrideWithValue(entitlements),
          subscriptionUrlLauncherProvider.overrideWithValue((uri) async {
            launched.add(uri);
            return true;
          }),
        ],
        child: MaterialApp.router(
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: mode,
          routerConfig: router,
          builder: (context, child) => AmbientBackground(child: child!),
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle();
  }
}
