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
    h = Harness(now: DateTime(2026, 3, 9, 8)); // Monday
    app = RoutinesTestApp(h);
  });

  tearDown(() => h.dispose());

  testRoutines('shows steps, history and completion rate from runs', (tester) async {
    final r = await app.seedRoutine(tester, 'Morning', const [
      RoutineStepDraft(title: 'Water', durationMinutes: 2),
      RoutineStepDraft(title: 'Stretch', description: 'Loosen up', durationMinutes: 5),
    ]);
    await tester.runAsync(() async {
      final steps = await h.routines.getSteps(r.id);
      // Monday: completed in 12 minutes.
      final run = await h.routines.startRun(r.id, h.today);
      for (final s in steps) {
        await h.routines.toggleStep(run.id, s.id, true);
      }
      h.clock.advance(const Duration(minutes: 12));
      await h.routines.completeRun(run.id);
      // Tuesday: stopped early. Wednesday: viewing.
      h.advanceDays(1);
      final run2 = await h.routines.startRun(r.id, h.today);
      await h.routines.exitRun(run2.id);
      h.advanceDays(1);
    });
    await app.pump(tester, initialLocation: Routes.routineDetail(r.id));

    expect(find.text('Morning'), findsOneWidget);
    expect(find.text('Anytime · Daily'), findsOneWidget);
    expect(find.text('Stretch'), findsOneWidget);
    expect(find.text('Loosen up'), findsOneWidget);
    expect(find.text('Not started'), findsOneWidget);

    // Completion: Mon done, Tue missed (today pending) → 1 of 2.
    expect(find.text('50%'), findsOneWidget);
    expect(find.text('1 of 2 days · 30 d'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('routine-history')));
    await tester.pumpAndSettle();
    expect(find.text('Yesterday'), findsOneWidget);
    expect(find.text('Stopped early'), findsOneWidget);
    expect(find.text('Completed'), findsOneWidget);
    expect(find.text('2/2 steps · 12 min'), findsOneWidget);

    await app.tap(tester, find.byKey(const ValueKey('edit-routine')));
    expect(find.text('Edit routine'), findsOneWidget);
  });

  testRoutines('empty history and missing routine states', (tester) async {
    final r = await app.seedRoutine(tester, 'Fresh', const [RoutineStepDraft(title: 'One')]);
    await app.pump(tester, initialLocation: Routes.routineDetail(r.id));
    expect(find.text('No runs yet'), findsOneWidget);
    expect(find.text('Builds as you go'), findsOneWidget);

    await tester.runAsync(() => h.routines.delete(r.id));
    await app.settle(tester);
    expect(find.text('Routine not found'), findsOneWidget);
  });

  testRoutines('a run left open on an earlier day shows as not finished', (tester) async {
    final r = await app.seedRoutine(tester, 'Morning', const [RoutineStepDraft(title: 'Water')]);
    await tester.runAsync(() async {
      await h.routines.startRun(r.id, h.today);
      h.advanceDays(1);
    });
    await app.pump(tester, initialLocation: Routes.routineDetail(r.id));
    await tester.ensureVisible(find.byKey(const ValueKey('routine-history')));
    await tester.pumpAndSettle();
    expect(find.text('Yesterday'), findsOneWidget);
    expect(find.text('Not finished'), findsOneWidget);
    expect(find.text('In progress'), findsNothing);
    expect(find.text('Start routine'), findsOneWidget);
  });
}
