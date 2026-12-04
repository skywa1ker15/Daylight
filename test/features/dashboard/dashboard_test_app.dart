import 'package:daylight/app/routes.dart';
import 'package:daylight/core/services/entitlement_providers.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:daylight/features/dashboard/presentation/today_screen.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/harness.dart';

/// Pumps the Today screen over an in-memory database seeded through [h].
class DashboardTestApp {
  DashboardTestApp(this.h);

  final Harness h;
  late final GoRouter router;

  Future<void> pump(
    WidgetTester tester, {
    ThemeMode mode = ThemeMode.light,
    bool reduceMotion = false,
    bool premium = false,
    double textScale = 1,
    Size surface = const Size(412, 915),
  }) async {
    // A typical phone in logical pixels (tests default to a short 800x600).
    tester.view.physicalSize = surface;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Haptics.enabled = false;
    Widget stub(GoRouterState s) => Scaffold(body: Center(child: Text('stub:${s.uri.path}')));
    router = GoRouter(
      initialLocation: Routes.today,
      routes: [
        GoRoute(
          path: Routes.today,
          builder: (_, _) => const Scaffold(body: TodayScreen()),
        ),
        GoRoute(
          path: '/habits',
          builder: (_, s) => stub(s),
          routes: [
            GoRoute(path: 'new', builder: (_, s) => stub(s)),
            GoRoute(path: ':id', builder: (_, s) => stub(s)),
          ],
        ),
        GoRoute(
          path: '/routines',
          builder: (_, s) => stub(s),
          routes: [
            GoRoute(path: 'new', builder: (_, s) => stub(s)),
            GoRoute(
              path: ':id',
              builder: (_, s) => stub(s),
              routes: [
                GoRoute(path: 'run', builder: (_, s) => stub(s)),
                GoRoute(path: 'edit', builder: (_, s) => stub(s)),
              ],
            ),
          ],
        ),
        GoRoute(
          path: Routes.dailyReset,
          builder: (_, s) => stub(s),
          routes: [GoRoute(path: ':date', builder: (_, s) => stub(s))],
        ),
        GoRoute(path: Routes.premium, builder: (_, s) => stub(s)),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(h.db),
          clockProvider.overrideWithValue(h.clock),
          premiumProvider.overrideWithValue(premium),
        ],
        child: MaterialApp.router(
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: mode,
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(disableAnimations: reduceMotion, textScaler: TextScaler.linear(textScale)),
            child: AmbientBackground(child: child!),
          ),
        ),
      ),
    );
    await settle(tester);
  }

  /// Lets database streams deliver, then finishes animations.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle();
  }
}

/// Runs [body] then unmounts the app so drift's stream-close timers flush
/// inside the fake-async zone.
void testDashboard(String description, Future<void> Function(WidgetTester tester) body) {
  testWidgets(description, (tester) async {
    await body(tester);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  });
}
