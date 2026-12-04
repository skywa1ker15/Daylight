import 'package:daylight/app/routes.dart';
import 'package:daylight/core/services/service_providers.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:daylight/features/profile/presentation/profile_screen.dart';
import 'package:daylight/features/settings/application/settings_providers.dart';
import 'package:daylight/features/settings/presentation/about_screen.dart';
import 'package:daylight/features/settings/presentation/account_screen.dart';
import 'package:daylight/features/settings/presentation/appearance_settings_screen.dart';
import 'package:daylight/features/settings/presentation/data_privacy_screen.dart';
import 'package:daylight/features/settings/presentation/legal_screen.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/services/fakes.dart';
import '../../shared/harness.dart';

/// Records server-side cloud deletion calls.
class FakeCloudDataEraser implements CloudDataEraser {
  int calls = 0;
  AccountDeletionException? nextError;

  @override
  bool get isAvailable => true;

  @override
  Future<void> eraseMyCloudData() async {
    calls++;
    final e = nextError;
    if (e != null) {
      nextError = null;
      throw e;
    }
  }
}

/// Pumps the profile & settings screens (real) with stubs for routes owned
/// by other features, over an in-memory database seeded through [h].
class SettingsTestApp {
  SettingsTestApp(this.h);

  final Harness h;
  late GoRouter router;
  final notifications = FakeNotificationService();
  final export = FakeExportService();
  final eraser = FakeCloudDataEraser();
  final launched = <Uri>[];

  Future<void> pump(
    WidgetTester tester, {
    String location = Routes.profile,
    bool premium = false,
    ThemeMode mode = ThemeMode.light,
    FakeAuthService? auth,
    AppConfig config = const AppConfig(),
    Entitlement entitlement = Entitlement.free,
  }) async {
    Haptics.enabled = false;
    tester.view.physicalSize = const Size(1170, 4200);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    Widget stub(GoRouterState s) => Scaffold(body: Center(child: Text('stub:${s.uri.path}')));
    router = GoRouter(
      initialLocation: location,
      routes: [
        GoRoute(path: Routes.profile, builder: (_, _) => const ProfileScreen()),
        GoRoute(path: Routes.appearanceSettings, builder: (_, _) => const AppearanceSettingsScreen()),
        GoRoute(path: Routes.account, builder: (_, _) => const AccountScreen()),
        GoRoute(path: Routes.dataPrivacy, builder: (_, _) => const DataPrivacyScreen()),
        GoRoute(path: Routes.privacy, builder: (_, _) => const LegalScreen(doc: LegalDoc.privacy)),
        GoRoute(path: Routes.terms, builder: (_, _) => const LegalScreen(doc: LegalDoc.terms)),
        GoRoute(path: Routes.about, builder: (_, _) => const AboutScreen()),
        for (final p in [Routes.today, Routes.premium, Routes.auth, Routes.onboarding, Routes.notificationSettings])
          GoRoute(path: p, builder: (_, s) => stub(s)),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(h.db),
          clockProvider.overrideWithValue(h.clock),
          premiumProvider.overrideWithValue(premium),
          entitlementServiceProvider.overrideWithValue(FakeEntitlementService(entitlement)),
          appVersionProvider.overrideWith((ref) async => const AppVersion(version: '1.2.3', buildNumber: '45')),
          notificationServiceProvider.overrideWithValue(notifications),
          exportServiceProvider.overrideWithValue(export),
          cloudDataEraserProvider.overrideWithValue(eraser),
          appConfigProvider.overrideWithValue(config),
          legalUrlLauncherProvider.overrideWithValue((uri) async {
            launched.add(uri);
            return true;
          }),
          if (auth != null) ...[
            cloudStatusProvider.overrideWithValue(const CloudStatus.configured()),
            authServiceProvider.overrideWithValue(auth),
          ],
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

  /// Lets database streams deliver, then finishes animations.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle();
  }

  Future<T> db<T>(WidgetTester tester, Future<T> Function() body) async => (await tester.runAsync(body)) as T;

  /// Taps [finder] after scrolling it into view, then settles.
  Future<void> tap(WidgetTester tester, Finder finder) async {
    if (finder.evaluate().isEmpty) {
      await tester.scrollUntilVisible(finder, 300, scrollable: find.byType(Scrollable).first);
    }
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await settle(tester);
  }
}

/// Runs [body] then unmounts so drift stream timers flush in fake async.
void testSettings(String description, Future<void> Function(WidgetTester tester) body) {
  testWidgets(description, (tester) async {
    await body(tester);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  });
}
