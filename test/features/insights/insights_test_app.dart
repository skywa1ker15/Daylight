import 'package:daylight/app/routes.dart';
import 'package:daylight/core/domain/schedule.dart';
import 'package:daylight/core/services/service_providers.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:daylight/features/insights/presentation/insights_screen.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/services/fakes.dart';
import '../../shared/harness.dart';

/// Pumps the insights tab over an in-memory database seeded through [h]
/// (other routes are stubs so navigation can be asserted).
class InsightsTestApp {
  InsightsTestApp(this.h);

  final Harness h;
  final FakeExportService export = FakeExportService();
  late GoRouter router;

  Future<void> pump(
    WidgetTester tester, {
    bool premium = false,
    ThemeMode mode = ThemeMode.light,
    bool tall = true,
  }) async {
    Haptics.enabled = false;
    export.premium = premium;
    tester.view.physicalSize = Size(1170, tall ? 12000 : 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    Widget stub(GoRouterState s) => Scaffold(body: Center(child: Text('stub:${s.uri.path}')));
    router = GoRouter(
      initialLocation: Routes.insights,
      routes: [
        GoRoute(path: Routes.insights, builder: (_, _) => const InsightsScreen()),
        GoRoute(path: Routes.habitNew, builder: (_, s) => stub(s)),
        GoRoute(path: Routes.routines, builder: (_, s) => stub(s)),
        GoRoute(path: Routes.premium, builder: (_, s) => stub(s)),
        GoRoute(path: Routes.dailyReset, builder: (_, s) => stub(s)),
        GoRoute(path: Routes.reflectionHistory, builder: (_, s) => stub(s)),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(h.db),
          clockProvider.overrideWithValue(h.clock),
          premiumProvider.overrideWithValue(premium),
          exportServiceProvider.overrideWithValue(export),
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
}

/// Seeds two daily habits created on 1 March and completions over the week
/// ending Wednesday 11 March 2026 (today):
///   Read:    5, 6, 7, 8, 9, 10, 11 March
///   Stretch: 9, 10 March
/// Expected weekly bars (completed/scheduled): 1/2,1/2,1/2,1/2,2/2,2/2,1/2.
Future<({Habit read, Habit stretch})> seedWeek(Harness h) async {
  h.clock.set(DateTime(2026, 3, 1, 9));
  final read = await h.habits.create(
    const HabitDraft(name: 'Read', icon: 'book', color: 0xFFE8912D, schedule: HabitSchedule.daily()),
    isPremium: true,
  );
  final stretch = await h.habits.create(
    const HabitDraft(name: 'Stretch', icon: 'book', color: 0xFF5B8DEF, schedule: HabitSchedule.daily()),
    isPremium: true,
  );
  h.clock.set(DateTime(2026, 3, 11, 9));
  for (var d = 5; d <= 11; d++) {
    await h.habits.complete(read.id, LocalDate(2026, 3, d));
  }
  for (final d in [9, 10]) {
    await h.habits.complete(stretch.id, LocalDate(2026, 3, d));
  }
  return (read: read, stretch: stretch);
}

/// Runs [body] then unmounts the app so drift's stream-close timers flush.
void testInsights(String description, Future<void> Function(WidgetTester tester) body) {
  testWidgets(description, (tester) async {
    await body(tester);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  });
}
