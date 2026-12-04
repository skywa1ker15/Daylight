import 'package:daylight/app/routes.dart';
import 'package:daylight/core/domain/routine_templates.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/harness.dart';
import 'routines_test_app.dart';

void main() {
  late Harness h;
  late RoutinesTestApp app;

  setUp(() {
    h = Harness(now: DateTime(2026, 3, 11, 9)); // Wednesday
    app = RoutinesTestApp(h);
  });

  tearDown(() => h.dispose());

  testRoutines('new user sees an empty state and the free templates', (tester) async {
    await app.pump(tester);
    expect(find.text('Routines'), findsOneWidget);
    expect(find.text('No routines yet'), findsOneWidget);
    for (final t in kRoutineTemplates) {
      expect(find.byKey(ValueKey('template-${t.key}')), findsOneWidget);
    }
  });

  testRoutines('adding a template creates an editable copy', (tester) async {
    await app.pump(tester);
    await app.tap(tester, find.byKey(const ValueKey('template-morning')));
    expect(find.text('Morning routine'), findsOneWidget);
    expect(find.text('Plan the day'), findsOneWidget);

    await app.tap(tester, find.byKey(const ValueKey('template-add')));
    expect(find.text('Morning added to your routines'), findsOneWidget);

    final routines = await tester.runAsync(() => h.routines.watchAll().first);
    final r = routines!.single;
    expect(r.templateKey, 'morning');
    expect(find.byKey(ValueKey('routine-card-${r.id}')), findsOneWidget);
    expect(find.text('6 steps · Morning · Daily'), findsOneWidget);
    expect(find.text('Not started'), findsOneWidget);

    // Snack action opens the editor for the copy.
    await app.tap(tester, find.text('Customise'));
    expect(find.text('Edit routine'), findsOneWidget);
  });

  testRoutines('custom routine limit explains the plan and links to premium', (tester) async {
    await tester.runAsync(() async {
      for (final n in ['One', 'Two']) {
        await h.routines.create(
          RoutineDraft(name: n, icon: 'sun', color: 0xFFE8912D, steps: const [RoutineStepDraft(title: 'a')]),
          isPremium: false,
        );
      }
    });
    await app.pump(tester);
    expect(find.text('2 of 2 custom routines on the free plan'), findsOneWidget);

    await app.tap(tester, find.byKey(const ValueKey('new-routine-button')));
    expect(find.text('Routine limit reached'), findsOneWidget);
    expect(find.textContaining('up to 2 custom routines'), findsOneWidget);

    await app.tap(tester, find.byKey(const ValueKey('limit-see-plus')));
    expect(find.text('stub:/premium'), findsOneWidget);
  });

  testRoutines('limit sheet can point to the free templates instead', (tester) async {
    await tester.runAsync(() async {
      for (final n in ['One', 'Two', 'Three', 'Four']) {
        await h.routines.create(
          RoutineDraft(name: n, icon: 'sun', color: 0xFFE8912D, steps: const [RoutineStepDraft(title: 'a')]),
          isPremium: true,
        );
      }
    });
    await app.pump(tester, size: const Size(360, 640));
    await app.tap(tester, find.byKey(const ValueKey('new-routine-button')));
    await app.tap(tester, find.byKey(const ValueKey('limit-use-template')));
    expect(find.text('Routine limit reached'), findsNothing);
    expect(app.router.state.uri.path, Routes.routines);
    expect(find.text('Templates').hitTestable(), findsOneWidget);
  });

  testRoutines('premium users go straight to the editor', (tester) async {
    await tester.runAsync(() async {
      for (final n in ['One', 'Two', 'Three']) {
        await h.routines.create(
          RoutineDraft(name: n, icon: 'sun', color: 0xFFE8912D, steps: const [RoutineStepDraft(title: 'a')]),
          isPremium: true,
        );
      }
    });
    await app.pump(tester, premium: true);
    expect(find.textContaining('on the free plan'), findsNothing);
    await app.tap(tester, find.byKey(const ValueKey('new-routine-button')));
    expect(find.text('New routine'), findsOneWidget);
  });

  testRoutines('cards show today status from real runs', (tester) async {
    final done = await app.seedRoutine(tester, 'Done one', const [RoutineStepDraft(title: 'a')]);
    final going = await app.seedRoutine(tester, 'Going', const [RoutineStepDraft(title: 'a'), RoutineStepDraft(title: 'b')]);
    await tester.runAsync(() async {
      final steps = await h.routines.getSteps(done.id);
      final run = await h.routines.startRun(done.id, h.today);
      await h.routines.toggleStep(run.id, steps.single.id, true);
      await h.routines.completeRun(run.id);
      final goingSteps = await h.routines.getSteps(going.id);
      final run2 = await h.routines.startRun(going.id, h.today);
      await h.routines.toggleStep(run2.id, goingSteps.first.id, true);
    });
    await app.pump(tester);
    expect(find.text('Done today'), findsOneWidget);
    expect(find.text('In progress · 1/2'), findsOneWidget);
    // Completed routines have no start button; in-progress ones resume.
    expect(find.byKey(ValueKey('routine-start-${done.id}')), findsNothing);
    await app.tap(tester, find.byKey(ValueKey('routine-start-${going.id}')));
    expect(find.text('1 of 2 done'), findsOneWidget);
    expect(find.text('b'), findsWidgets);
  });

  testRoutines('renders in dark theme', (tester) async {
    await app.seedRoutine(tester, 'Night', const [RoutineStepDraft(title: 'Read')]);
    await app.pump(tester, mode: ThemeMode.dark);
    expect(find.text('Night'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
