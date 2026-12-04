import 'package:daylight/app/routes.dart';
import 'package:daylight/core/domain/routine_templates.dart';
import 'package:daylight/core/domain/schedule.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/harness.dart';
import 'routines_test_app.dart';

/// Small phone (360x640), dark theme and 1.3x text: every main routines
/// screen must lay out without overflow.
void main() {
  late Harness h;
  late RoutinesTestApp app;

  setUp(() {
    h = Harness(now: DateTime(2026, 3, 11, 9)); // Wednesday
    app = RoutinesTestApp(h);
  });

  tearDown(() => h.dispose());

  const small = Size(360, 640);

  Future<Routine> seed(WidgetTester tester) => app.seedRoutine(
        tester,
        'A rather long routine name that keeps going',
        const [
          RoutineStepDraft(
            title: 'Drink a tall glass of water before anything else',
            description: 'Slowly, sitting down, before you look at your phone.',
            durationMinutes: 12,
          ),
          RoutineStepDraft(title: 'Stretch'),
          RoutineStepDraft(title: 'Plan the day', durationMinutes: 5),
        ],
        schedule: HabitSchedule.weekdays({1, 3, 5}),
      );

  Future<void> scrollThrough(WidgetTester tester) async {
    final scrollable = find.byType(Scrollable).first;
    for (var i = 0; i < 8; i++) {
      await tester.drag(scrollable, const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  }

  testRoutines('routines tab', (tester) async {
    final r = await seed(tester);
    await tester.runAsync(() async {
      await h.routines.createFromTemplate(kRoutineTemplates.first);
      final steps = await h.routines.getSteps(r.id);
      final run = await h.routines.startRun(r.id, h.today);
      await h.routines.toggleStep(run.id, steps.first.id, true);
    });
    await app.pump(tester, size: small, mode: ThemeMode.dark, textScale: 1.3);
    expect(tester.takeException(), isNull);
    expect(find.textContaining('In progress'), findsOneWidget);
    await scrollThrough(tester);
    expect(find.byKey(const ValueKey('template-workout')), findsOneWidget);
  });

  testRoutines('editor', (tester) async {
    final r = await seed(tester);
    await tester.runAsync(() => h.routines.update(r.copyWith(reminderMinutes: 7 * 60)));
    await app.pump(tester, initialLocation: Routes.routineEdit(r.id), size: small, mode: ThemeMode.dark, textScale: 1.3);
    expect(tester.takeException(), isNull);
    await app.reveal(tester, find.byKey(const ValueKey('weekday-1')));
    expect(tester.takeException(), isNull);
    await scrollThrough(tester);
    expect(find.byKey(const ValueKey('add-step')), findsOneWidget);
  });

  testRoutines('detail with history', (tester) async {
    final r = await seed(tester);
    await tester.runAsync(() async {
      final run = await h.routines.startRun(r.id, h.today.addDays(-2));
      await h.routines.completeRun(run.id, markRemainingDone: true);
      final run2 = await h.routines.startRun(r.id, h.today);
      await h.routines.exitRun(run2.id);
    });
    await app.pump(tester, initialLocation: Routes.routineDetail(r.id), size: small, mode: ThemeMode.dark, textScale: 1.3);
    expect(tester.takeException(), isNull);
    await app.reveal(tester, find.byKey(const ValueKey('stat-rate')));
    expect(tester.takeException(), isNull);
    await scrollThrough(tester);
    expect(find.byKey(const ValueKey('routine-history')), findsOneWidget);
  });

  testRoutines('run screen and summary', (tester) async {
    final r = await seed(tester);
    await app.pump(tester, initialLocation: Routes.routineRun(r.id), size: small, mode: ThemeMode.dark, textScale: 1.3);
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('run-timer-ring')), findsOneWidget);
    await app.tap(tester, find.byKey(const ValueKey('run-all-steps')));
    expect(tester.takeException(), isNull);
    await app.tap(tester, find.byKey(const ValueKey('step-list-0')));
    for (var i = 0; i < 3; i++) {
      await app.tap(tester, find.byKey(const ValueKey('run-done')));
      expect(tester.takeException(), isNull);
    }
    expect(find.byKey(const ValueKey('run-summary')), findsOneWidget);
    expect(find.text('3 of 3'), findsOneWidget);
  });
}
