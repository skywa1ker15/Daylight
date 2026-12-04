import 'package:daylight/app/routes.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/harness.dart';
import 'routines_test_app.dart';

void main() {
  late Harness h;
  late RoutinesTestApp app;

  setUp(() {
    h = Harness(now: DateTime(2026, 3, 11, 7));
    app = RoutinesTestApp(h);
  });

  tearDown(() => h.dispose());

  Future<Routine> seed(WidgetTester tester) => app.seedRoutine(tester, 'Morning', const [
        RoutineStepDraft(title: 'Drink water', description: 'A full glass', durationMinutes: 1),
        RoutineStepDraft(title: 'Stretch'),
      ]);

  Future<List<RoutineRun>> runs(WidgetTester tester, String id) async =>
      (await tester.runAsync(() => h.routines.watchRuns(routineId: id).first))!;

  testRoutines('full lifecycle: timer, done/undo, pause & resume, complete', (tester) async {
    final r = await seed(tester);
    await app.pump(tester, initialLocation: Routes.routineDetail(r.id));
    await app.tap(tester, find.byKey(const ValueKey('start-routine')));

    expect(find.text('Drink water'), findsOneWidget);
    expect(find.text('A full glass'), findsOneWidget);
    expect(find.text('0 of 2 done'), findsOneWidget);
    expect(find.text('1:00'), findsOneWidget);

    // Timer: start, tick, pause.
    await tester.tap(find.byKey(const ValueKey('run-timer-toggle')));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('0:58'), findsOneWidget);
    expect(find.text('Pause timer'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('run-timer-toggle')));
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('0:58'), findsOneWidget);
    expect(find.text('Resume timer'), findsOneWidget);

    // Mark done → advances to step 2.
    await app.tap(tester, find.byKey(const ValueKey('run-done')));
    expect(find.text('1 of 2 done'), findsOneWidget);
    expect(find.byKey(const ValueKey('run-step-title')), findsOneWidget);
    expect(find.text('Stretch'), findsOneWidget);

    // Go back and undo, then redo.
    await app.tap(tester, find.byKey(const ValueKey('run-prev')));
    await app.tap(tester, find.byKey(const ValueKey('run-undo')));
    expect(find.text('0 of 2 done'), findsOneWidget);
    await app.tap(tester, find.byKey(const ValueKey('run-done')));
    expect(find.text('1 of 2 done'), findsOneWidget);

    // Pause: leaves the screen, run stays in progress.
    await app.tap(tester, find.byKey(const ValueKey('run-pause')));
    expect(app.router.state.uri.path, Routes.routineDetail(r.id));
    var all = await runs(tester, r.id);
    expect(all.single.status, RoutineRunStatus.inProgress);
    expect(find.text('Resume routine'), findsOneWidget);

    // Resume continues at the remaining step.
    await app.tap(tester, find.byKey(const ValueKey('start-routine')));
    expect(find.text('1 of 2 done'), findsOneWidget);
    expect(find.text('Stretch'), findsOneWidget);

    await app.tap(tester, find.byKey(const ValueKey('run-done')));
    expect(find.text('Routine complete'), findsOneWidget);
    expect(find.text('2 of 2'), findsOneWidget);
    expect(find.text('Under a minute'), findsOneWidget);
    all = await runs(tester, r.id);
    expect(all.single.status, RoutineRunStatus.completed);
    expect(all.single.id, isNotEmpty);

    await app.tap(tester, find.byKey(const ValueKey('summary-done')));
    expect(app.router.state.uri.path, Routes.routineDetail(r.id));
    expect(find.text('Completed'), findsOneWidget);
  });

  testRoutines('skipping to a step via the progress bar and step list', (tester) async {
    final r = await seed(tester);
    await app.pump(tester, initialLocation: Routes.routineDetail(r.id));
    await app.tap(tester, find.byKey(const ValueKey('start-routine')));

    await app.tap(tester, find.byKey(const ValueKey('segment-1')));
    expect(find.text('STEP 2 OF 2'), findsOneWidget);

    await app.tap(tester, find.byKey(const ValueKey('run-all-steps')));
    await app.tap(tester, find.byKey(const ValueKey('step-list-0')));
    expect(find.text('STEP 1 OF 2'), findsOneWidget);
  });

  testRoutines('ending a run asks first and records it as exited', (tester) async {
    final r = await seed(tester);
    await app.pump(tester, initialLocation: Routes.routineDetail(r.id));
    await app.tap(tester, find.byKey(const ValueKey('start-routine')));

    await app.tap(tester, find.byKey(const ValueKey('run-exit')));
    expect(find.text('End this routine?'), findsOneWidget);
    await app.tap(tester, find.text('Keep going'));
    expect(find.text('Drink water'), findsOneWidget);

    await app.tap(tester, find.byKey(const ValueKey('run-exit')));
    await app.tap(tester, find.text('End routine'));
    expect(app.router.state.uri.path, Routes.routineDetail(r.id));
    final all = await runs(tester, r.id);
    expect(all.single.status, RoutineRunStatus.exited);
    expect(find.text('Stopped early'), findsOneWidget);
  });

  testRoutines('system back asks to pause and keeps the run', (tester) async {
    final r = await seed(tester);
    await app.pump(tester, initialLocation: Routes.routineDetail(r.id));
    await app.tap(tester, find.byKey(const ValueKey('start-routine')));

    await tester.binding.handlePopRoute();
    await app.settle(tester);
    expect(find.text('Pause routine?'), findsOneWidget);
    await app.tap(tester, find.text('Pause'));
    expect(app.router.state.uri.path, Routes.routineDetail(r.id));
    final all = await runs(tester, r.id);
    expect(all.single.status, RoutineRunStatus.inProgress);
  });

  testRoutines('a routine without steps cannot start', (tester) async {
    final r = await app.seedRoutine(tester, 'Empty', const []);
    await app.pump(tester, initialLocation: Routes.routineRun(r.id));
    expect(find.text('Can\'t start this routine'), findsOneWidget);
    expect(find.text('Add at least one step before starting this routine.'), findsOneWidget);
  });

  testRoutines('timer progress is kept when moving between steps; reset restarts it', (tester) async {
    final r = await seed(tester);
    await app.pump(tester, initialLocation: Routes.routineRun(r.id));
    await tester.tap(find.byKey(const ValueKey('run-timer-toggle')));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.tap(find.byKey(const ValueKey('run-timer-toggle')));
    await tester.pump();
    expect(find.text('0:55'), findsOneWidget);

    await app.tap(tester, find.byKey(const ValueKey('run-next')));
    expect(find.text('Stretch'), findsOneWidget);
    await app.tap(tester, find.byKey(const ValueKey('run-prev')));
    expect(find.text('0:55'), findsOneWidget);
    expect(find.text('Resume timer'), findsOneWidget);

    await app.tap(tester, find.byKey(const ValueKey('run-timer-reset')));
    expect(find.text('1:00'), findsOneWidget);
    expect(find.text('Start timer'), findsOneWidget);
  });

  testRoutines('done count ignores steps removed after the run started', (tester) async {
    final r = await seed(tester);
    await tester.runAsync(() async {
      final steps = await h.routines.getSteps(r.id);
      final run = await h.routines.startRun(r.id, h.today);
      await h.routines.toggleStep(run.id, steps.first.id, true);
      await h.routines.removeStep(steps.first.id);
      await h.routines.addStep(r.id, const RoutineStepDraft(title: 'Breathe'));
    });
    await app.pump(tester, initialLocation: Routes.routineRun(r.id));
    expect(find.text('0 of 2 done'), findsOneWidget);
    expect(find.text('Stretch'), findsOneWidget);
  });

  testRoutines('a missing routine offers a retry instead of the editor', (tester) async {
    await app.pump(tester, initialLocation: Routes.routineRun('missing'));
    expect(find.text('Can\'t start this routine'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('Edit routine'), findsNothing);
  });
}
