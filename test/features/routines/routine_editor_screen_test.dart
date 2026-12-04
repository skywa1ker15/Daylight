import 'package:daylight/app/routes.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/harness.dart';
import 'routines_test_app.dart';

void main() {
  late Harness h;
  late RoutinesTestApp app;

  setUp(() {
    h = Harness(now: DateTime(2026, 3, 11, 9));
    app = RoutinesTestApp(h);
  });

  tearDown(() => h.dispose());

  Future<void> addStep(WidgetTester tester, String title, {String? minutes}) async {
    await app.tap(tester, find.byKey(const ValueKey('add-step')));
    await tester.enterText(find.byKey(const ValueKey('step-title-field')), title);
    if (minutes != null) await tester.enterText(find.byKey(const ValueKey('step-duration-field')), minutes);
    await tester.pump();
    await app.tap(tester, find.byKey(const ValueKey('step-save')));
  }

  testRoutines('creates a custom routine with steps and opens its detail', (tester) async {
    await app.pump(tester);
    await app.tap(tester, find.byKey(const ValueKey('new-routine-button')));
    expect(find.text('New routine'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('routine-name-field')), 'Deep work');
    await tester.enterText(find.byKey(const ValueKey('routine-description-field')), 'Focus block');
    await addStep(tester, 'Clear the desk', minutes: '3');
    await addStep(tester, 'Focus session', minutes: '25');
    expect(find.text('Clear the desk'), findsOneWidget);
    expect(find.text('2 steps · about 28 min · drag to reorder'), findsOneWidget);

    // Weekday schedule + reminder.
    await app.tap(tester, find.text('Specific days'));
    await app.tap(tester, find.byKey(const ValueKey('weekday-6')));
    await app.tap(tester, find.byKey(const ValueKey('reminder-switch')));

    await app.tap(tester, find.byKey(const ValueKey('save-routine')));

    final routines = await tester.runAsync(() => h.routines.watchAll().first);
    final r = routines!.single;
    expect(r.name, 'Deep work');
    expect(r.description, 'Focus block');
    expect(r.templateKey, isNull);
    expect(r.schedule.weekdays, {1, 2, 3, 4, 5, 6});
    expect(r.reminderMinutes, isNotNull);
    final steps = await tester.runAsync(() => h.routines.getSteps(r.id));
    expect(steps!.map((s) => s.title), ['Clear the desk', 'Focus session']);
    expect(steps.map((s) => s.durationMinutes), [3, 25]);

    // Replaced by the detail screen.
    expect(app.router.state.uri.path, Routes.routineDetail(r.id));
    expect(find.text('Deep work'), findsOneWidget);
  });

  testRoutines('shows friendly validation messages', (tester) async {
    await app.pump(tester, initialLocation: Routes.routineNew);
    await app.tap(tester, find.byKey(const ValueKey('save-routine')));
    expect(find.text('Give your routine a name.'), findsWidgets);

    await tester.enterText(find.byKey(const ValueKey('routine-name-field')), 'Name');
    await tester.pump();
    await app.tap(tester, find.byKey(const ValueKey('save-routine')));
    expect(find.text('Add at least one step.'), findsWidgets);

    // Step sheet validates too (let the error snack go away first).
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await app.tap(tester, find.byKey(const ValueKey('add-step')));
    await tester.enterText(find.byKey(const ValueKey('step-duration-field')), '900');
    await app.tap(tester, find.byKey(const ValueKey('step-save')));
    expect(find.text('Give this step a title.'), findsOneWidget);
    expect(find.text('Use a duration between 1 and 600 minutes.'), findsOneWidget);
    final routines = await tester.runAsync(() => h.routines.watchAll().first);
    expect(routines, isEmpty);
  });

  testRoutines('reorders, edits and removes steps of an existing routine', (tester) async {
    final r = await app.seedRoutine(tester, 'Evening', const [
      RoutineStepDraft(title: 'Tidy'),
      RoutineStepDraft(title: 'Journal'),
      RoutineStepDraft(title: 'Read'),
    ]);
    await app.pump(tester, initialLocation: Routes.routineEdit(r.id));
    expect(find.text('Edit routine'), findsOneWidget);

    // Drag "Tidy" below "Journal".
    final handle = find.byKey(const ValueKey('drag-step-0'));
    await app.reveal(tester, handle);
    final gesture = await tester.startGesture(tester.getCenter(handle));
    await tester.pump(const Duration(milliseconds: 100));
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(0, 10));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await tester.pumpAndSettle();

    // Edit "Read".
    await app.tap(tester, find.text('Read'));
    expect(find.text('Edit step'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('step-title-field')), 'Read 10 pages');
    await app.tap(tester, find.byKey(const ValueKey('step-save')));

    // Remove the (now first) "Journal" step.
    await app.tap(tester, find.byKey(const ValueKey('remove-step-0')));
    expect(find.text('Journal'), findsNothing);

    await app.tap(tester, find.byKey(const ValueKey('save-routine')));
    final steps = await tester.runAsync(() => h.routines.getSteps(r.id));
    expect(steps!.map((s) => s.title), ['Tidy', 'Read 10 pages']);
  });

  testRoutines('drag reorder alone is saved', (tester) async {
    final r = await app.seedRoutine(tester, 'Order', const [
      RoutineStepDraft(title: 'First'),
      RoutineStepDraft(title: 'Second'),
    ]);
    await app.pump(tester, initialLocation: Routes.routineEdit(r.id));
    final handle = find.byKey(const ValueKey('drag-step-0'));
    await app.reveal(tester, handle);
    final gesture = await tester.startGesture(tester.getCenter(handle));
    await tester.pump(const Duration(milliseconds: 100));
    for (var i = 0; i < 12; i++) {
      await gesture.moveBy(const Offset(0, 10));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await tester.pumpAndSettle();
    await app.tap(tester, find.byKey(const ValueKey('save-routine')));
    final steps = await tester.runAsync(() => h.routines.getSteps(r.id));
    expect(steps!.map((s) => s.title), ['Second', 'First']);
  });

  testRoutines('delete asks for confirmation', (tester) async {
    final r = await app.seedRoutine(tester, 'Temp', const [RoutineStepDraft(title: 'x')]);
    await app.pump(tester, initialLocation: Routes.routineEdit(r.id));

    await app.tap(tester, find.byKey(const ValueKey('delete-routine')));
    expect(find.text('Delete Temp?'), findsOneWidget);
    await app.tap(tester, find.text('Cancel'));
    expect(await tester.runAsync(() => h.routines.getRoutine(r.id)), isNotNull);

    await app.tap(tester, find.byKey(const ValueKey('delete-routine')));
    await app.tap(tester, find.text('Delete'));
    expect(await tester.runAsync(() => h.routines.getRoutine(r.id)), isNull);
    expect(app.router.state.uri.path, Routes.routines);
  });

  testRoutines('free limit at save shows the upgrade sheet', (tester) async {
    await app.pump(tester, initialLocation: Routes.routineNew);
    // Two custom routines appear while the editor is open (e.g. synced).
    await tester.runAsync(() async {
      for (final n in ['A', 'B']) {
        await h.routines.create(
          RoutineDraft(name: n, icon: 'sun', color: 0xFFE8912D, steps: const [RoutineStepDraft(title: 'a')]),
          isPremium: true,
        );
      }
    });
    await tester.enterText(find.byKey(const ValueKey('routine-name-field')), 'Third');
    await addStep(tester, 'Step');
    await app.tap(tester, find.byKey(const ValueKey('save-routine')));
    expect(find.text('Routine limit reached'), findsOneWidget);
  });

  testRoutines('a template colour outside the palette stays selectable', (tester) async {
    final r = await tester.runAsync(() => h.routines.create(
          const RoutineDraft(name: 'Odd', icon: 'sun', color: 0xFF123456, steps: [RoutineStepDraft(title: 'a')]),
          isPremium: true,
        ));
    await app.pump(tester, initialLocation: Routes.routineEdit(r!.id));
    await app.reveal(tester, find.byKey(const ValueKey('extra-colour')));
    // Pick a palette colour, then go back to the original one and save.
    await app.tap(tester, find.byWidgetPredicate((w) => w is ColorDot && w.color == Color(kHabitColors.first)));
    expect(find.byKey(const ValueKey('extra-colour')), findsOneWidget);
    await app.tap(tester, find.byKey(const ValueKey('extra-colour')));
    await app.tap(tester, find.byKey(const ValueKey('save-routine')));
    final saved = await tester.runAsync(() => h.routines.getRoutine(r.id));
    expect(saved!.color, 0xFF123456);
  });
}
