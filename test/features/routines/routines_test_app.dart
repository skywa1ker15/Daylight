import 'package:daylight/app/routes.dart';
import 'package:daylight/core/domain/schedule.dart';
import 'package:daylight/core/services/entitlement_providers.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:daylight/features/routines/presentation/routine_detail_screen.dart';
import 'package:daylight/features/routines/presentation/routine_editor_screen.dart';
import 'package:daylight/features/routines/presentation/routine_run_screen.dart';
import 'package:daylight/features/routines/presentation/routines_screen.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/harness.dart';

/// Pumps the routines feature (real screens, stub premium screen) over an
/// in-memory database seeded through [h].
class RoutinesTestApp {
  RoutinesTestApp(this.h);

  final Harness h;
  late GoRouter router;

  Future<void> pump(
    WidgetTester tester, {
    String initialLocation = Routes.routines,
    ThemeMode mode = ThemeMode.light,
    bool premium = false,
    Size size = const Size(430, 932),
    double textScale = 1.0,
  }) async {
    Haptics.enabled = false;
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    Widget stub(GoRouterState s) => Scaffold(body: Center(child: Text('stub:${s.uri.path}')));
    router = GoRouter(
      initialLocation: initialLocation,
      routes: [
        GoRoute(
          path: Routes.routines,
          builder: (_, _) => const Scaffold(backgroundColor: Color(0x00000000), body: RoutinesScreen()),
          routes: [
            GoRoute(path: 'new', builder: (_, _) => const RoutineEditorScreen()),
            GoRoute(
              path: ':id',
              builder: (_, s) => RoutineDetailScreen(routineId: s.pathParameters['id']!),
              routes: [
                GoRoute(path: 'edit', builder: (_, s) => RoutineEditorScreen(routineId: s.pathParameters['id'])),
                GoRoute(path: 'run', builder: (_, s) => RoutineRunScreen(routineId: s.pathParameters['id']!)),
              ],
            ),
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
          premiumProvider.overrideWithValue(premium),
        ],
        child: MaterialApp.router(
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: mode,
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
            child: AmbientBackground(child: child!),
          ),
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

  /// Scrolls a lazily built [finder] into view.
  Future<void> reveal(WidgetTester tester, Finder finder) async {
    if (finder.evaluate().isEmpty) {
      await tester.scrollUntilVisible(finder, 200, scrollable: find.byType(Scrollable).first);
    }
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await reveal(tester, finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await settle(tester);
  }

  /// Creates a custom routine directly in the database.
  Future<Routine> seedRoutine(
    WidgetTester tester,
    String name,
    List<RoutineStepDraft> steps, {
    HabitSchedule schedule = const HabitSchedule.daily(),
  }) async {
    final r = await tester.runAsync(() => h.routines.create(
          RoutineDraft(name: name, icon: 'sun', color: 0xFFE8912D, schedule: schedule, steps: steps),
          isPremium: true,
        ));
    return r!;
  }
}

/// Runs [body] then unmounts the app so drift's stream-close timers flush.
void testRoutines(String description, Future<void> Function(WidgetTester tester) body) {
  testWidgets(description, (tester) async {
    try {
      await body(tester);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 10));
    }
  });
}
