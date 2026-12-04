import 'package:daylight/app/routes.dart';
import 'package:daylight/core/services/entitlement_providers.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:daylight/features/daily_reset/presentation/daily_reset_screen.dart';
import 'package:daylight/features/daily_reset/presentation/reflection_detail_screen.dart';
import 'package:daylight/features/daily_reset/presentation/reflection_history_screen.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/harness.dart';

/// Pumps the Daily Reset feature over an in-memory database seeded via [h].
class DailyResetTestApp {
  DailyResetTestApp(this.h);

  final Harness h;
  late GoRouter router;

  Future<void> pump(
    WidgetTester tester, {
    String initialLocation = Routes.dailyReset,
    ThemeMode mode = ThemeMode.light,
  }) async {
    Haptics.enabled = false;
    await tester.binding.setSurfaceSize(const Size(430, 932));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    Widget stub(GoRouterState s) => Scaffold(body: Center(child: Text('stub:${s.uri.path}')));
    router = GoRouter(
      initialLocation: initialLocation,
      routes: [
        GoRoute(
          path: Routes.dailyReset,
          builder: (_, _) => const DailyResetScreen(),
          routes: [
            GoRoute(path: 'history', builder: (_, _) => const ReflectionHistoryScreen()),
            GoRoute(path: ':date', builder: (_, s) => ReflectionDetailScreen(date: s.pathParameters['date']!)),
          ],
        ),
        GoRoute(path: Routes.premium, builder: (_, s) => stub(s)),
        GoRoute(path: Routes.today, builder: (_, s) => stub(s)),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(h.db),
          clockProvider.overrideWithValue(h.clock),
          premiumProvider.overrideWithValue(false),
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

  /// Lets database work and streams deliver, then finishes animations.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await settle(tester);
  }

  Future<T> run<T>(WidgetTester tester, Future<T> Function() body) async => (await tester.runAsync(body)) as T;
}

/// Runs [body] then unmounts the app so drift's stream-close timers flush.
void testReset(String description, Future<void> Function(WidgetTester tester) body) {
  testWidgets(description, (tester) async {
    try {
      await body(tester);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 10));
    }
  });
}

/// Seeded day: 3 habits (2 done), 1 routine (done), 3 tasks (1 done).
/// Completion = (2 + 1 + 1) / (3 + 1 + 3) = 57%.
class SeededDay {
  SeededDay(this.habits, this.tasks);

  final List<Habit> habits;
  final List<DayTask> tasks;

  static Future<SeededDay> seed(Harness h) async {
    final today = h.today;
    final habits = <Habit>[
      for (final name in ['Read', 'Walk', 'Meditate'])
        await h.habits.create(HabitDraft(name: name, icon: 'book', color: 0xFFE8912D), isPremium: true),
    ];
    await h.habits.complete(habits[0].id, today);
    await h.habits.complete(habits[1].id, today);
    final routine = await h.routines.create(
      const RoutineDraft(
        name: 'Evening',
        icon: 'moon',
        color: 0xFF6A7FDB,
        steps: [RoutineStepDraft(title: 'Tidy desk')],
      ),
      isPremium: true,
    );
    final run = await h.routines.startRun(routine.id, today);
    await h.routines.completeRun(run.id, markRemainingDone: true);
    final tasks = <DayTask>[
      await h.tasks.add('Call the dentist', today),
      await h.tasks.add('Pay rent', today),
      await h.tasks.add('Buy groceries', today),
    ];
    await h.tasks.toggle(tasks[1].id);
    return SeededDay(habits, tasks);
  }
}
