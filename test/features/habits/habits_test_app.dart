import 'package:daylight/app/routes.dart';
import 'package:daylight/core/domain/schedule.dart';
import 'package:daylight/core/services/entitlement_providers.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:daylight/features/habits/presentation/habit_detail_screen.dart';
import 'package:daylight/features/habits/presentation/habit_editor_screen.dart';
import 'package:daylight/features/habits/presentation/habits_screen.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/harness.dart';

/// Pumps the habits feature (real screens for /habits/**, stubs elsewhere)
/// over an in-memory database seeded through [h].
class HabitsTestApp {
  HabitsTestApp(this.h);

  final Harness h;
  late GoRouter router;

  Future<void> pump(
    WidgetTester tester, {
    String location = Routes.habits,
    bool premium = false,
    ThemeMode mode = ThemeMode.light,
    bool tall = false,
  }) async {
    Haptics.enabled = false;
    tester.view.physicalSize = Size(1170, tall ? 7500 : 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    Widget stub(GoRouterState s) => Scaffold(body: Center(child: Text('stub:${s.uri.path}')));
    router = GoRouter(
      initialLocation: Routes.habits,
      routes: [
        GoRoute(path: Routes.today, builder: (_, s) => stub(s)),
        GoRoute(
          path: Routes.habits,
          builder: (_, _) => const HabitsScreen(),
          routes: [
            GoRoute(path: 'new', builder: (_, _) => const HabitEditorScreen()),
            GoRoute(
              path: ':id',
              builder: (_, s) => HabitDetailScreen(habitId: s.pathParameters['id']!),
              routes: [
                GoRoute(path: 'edit', builder: (_, s) => HabitEditorScreen(habitId: s.pathParameters['id'])),
              ],
            ),
          ],
        ),
        GoRoute(path: Routes.premium, builder: (_, s) => stub(s)),
        GoRoute(path: Routes.notificationSettings, builder: (_, s) => stub(s)),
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
          builder: (context, child) => AmbientBackground(child: child!),
        ),
      ),
    );
    if (location != Routes.habits) router.go(location);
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

  /// Runs a database call outside the fake-async zone.
  Future<T> db<T>(WidgetTester tester, Future<T> Function() body) async => (await tester.runAsync(body)) as T;

  Future<Habit> seedHabit(
    String name, {
    HabitSchedule schedule = const HabitSchedule.daily(),
    int color = 0xFFE8912D,
  }) =>
      h.habits.create(HabitDraft(name: name, icon: 'book', color: color, schedule: schedule), isPremium: true);
}

/// Runs [body] then unmounts the app so drift's stream-close timers flush
/// inside the fake-async zone.
void testHabits(String description, Future<void> Function(WidgetTester tester) body) {
  testWidgets(description, (tester) async {
    await body(tester);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  });
}
