import 'package:daylight/app/routes.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/harness.dart';
import 'daily_reset_test_app.dart';

void main() {
  late Harness h;
  late DailyResetTestApp app;

  setUp(() {
    h = Harness(now: DateTime(2026, 3, 11, 21));
    app = DailyResetTestApp(h);
  });

  tearDown(() => h.dispose());

  Finder field(String name) =>
      find.descendant(of: find.byKey(ValueKey('reflection-$name')), matching: find.byType(EditableText));

  testReset('day summary shows real numbers, open tasks and streaks', (tester) async {
    await app.run(tester, () => SeededDay.seed(h));
    await app.pump(tester);

    expect(find.text('Daily Reset'), findsOneWidget);
    expect(find.text('Wednesday, March 11'), findsOneWidget);
    expect(find.text('57%'), findsOneWidget);
    expect(find.text('You completed 4 of 7 things you planned today.'), findsOneWidget);
    expect(find.bySemanticsLabel('Habits: 2 of 3'), findsOneWidget);
    expect(find.bySemanticsLabel('Routines: 1 of 1'), findsOneWidget);
    expect(find.bySemanticsLabel('Tasks: 1 of 3'), findsOneWidget);
    expect(find.text('Call the dentist'), findsOneWidget);
    expect(find.text('Buy groceries'), findsOneWidget);
    expect(find.text('Pay rent'), findsNothing, reason: 'completed tasks are not listed as missed');
    await tester.scrollUntilVisible(find.text('Streaks'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('Read'), findsOneWidget);
    expect(find.text('Walk'), findsOneWidget);
    expect(find.text('Meditate'), findsNothing);
  });

  testReset('missed task moves to tomorrow without being completed', (tester) async {
    final seeded = await app.run(tester, () => SeededDay.seed(h));
    await app.pump(tester);
    await app.tap(tester, find.byKey(ValueKey('move-${seeded.tasks[0].id}')));

    final tomorrow = await app.run(tester, () => h.tasks.watchForDate(h.today.addDays(1)).first);
    expect(tomorrow.map((t) => t.title), ['Call the dentist']);
    expect(tomorrow.single.isDone, isFalse);
    expect(find.text('Call the dentist'), findsNothing);
    expect(find.bySemanticsLabel('Tasks: 1 of 2'), findsOneWidget);

    // Move the last one too → everything left is done.
    await app.tap(tester, find.byKey(ValueKey('move-${seeded.tasks[2].id}')));
    expect(find.text('Every task is done. Nice work.'), findsOneWidget);
  });

  testReset('full flow: answer, skip, add priority, mark reviewed', (tester) async {
    await app.run(tester, () => SeededDay.seed(h));
    await app.pump(tester);

    await app.tap(tester, find.text('Begin reflection'));
    expect(find.text('What went well today?'), findsOneWidget);
    await tester.enterText(field('wentWell'), 'Long walk at lunch');
    await app.settle(tester);
    await app.tap(tester, find.text('Next'));

    expect(find.text('What could I improve?'), findsOneWidget);
    await app.tap(tester, find.text('Skip'));

    expect(find.text('What is my main priority tomorrow?'), findsOneWidget);
    await tester.enterText(field('priorityTomorrow'), 'Finish the proposal');
    await app.settle(tester);
    await app.tap(tester, find.byType(Switch));
    await app.tap(tester, find.text('Next'));

    expect(find.text('Ready to close the day'), findsOneWidget);
    expect(find.text('Long walk at lunch'), findsOneWidget);
    final note = find.text('Your priority will be added to tomorrow’s tasks.');
    await tester.scrollUntilVisible(note, 200, scrollable: find.byType(Scrollable).last);
    expect(find.text('Skipped'), findsOneWidget);

    await app.tap(tester, find.text('Mark day as reviewed'));

    final saved = (await app.run(tester, () => h.resets.getForDate(h.today)))!;
    expect(saved.answers.wentWell, 'Long walk at lunch');
    expect(saved.answers.improve, isNull);
    expect(saved.answers.priorityTomorrow, 'Finish the proposal');
    expect(saved.completionPercent, 57);
    expect(saved.habitsCompleted, 2);
    expect(saved.habitsScheduled, 3);

    final tomorrow = await app.run(tester, () => h.tasks.watchForDate(h.today.addDays(1)).first);
    expect(tomorrow.map((t) => t.title), ['Finish the proposal']);
    final completions = await app.run(tester, () => h.habits.watchCompletions(from: h.today, to: h.today).first);
    expect(completions, hasLength(2), reason: 'no habit is auto-completed');

    expect(find.text('stub:${Routes.today}'), findsOneWidget);
  });

  testReset('skipping every question still saves and reloads for editing', (tester) async {
    await app.pump(tester);
    expect(find.text('A quiet day'), findsOneWidget);
    await app.tap(tester, find.text('Begin reflection'));
    for (var i = 0; i < 3; i++) {
      await app.tap(tester, find.text('Skip'));
    }
    expect(find.text('Skipped'), findsNWidgets(3));
    await app.tap(tester, find.text('Mark day as reviewed'));
    final saved = (await app.run(tester, () => h.resets.getForDate(h.today)))!;
    expect(saved.answers.isEmpty, isTrue);

    // Re-open: pre-filled editing mode.
    await app.run(tester, () => h.resets.save(saved.copyWith(answers: const ReflectionAnswers(wentWell: 'Rested'))));
    app.router.go(Routes.dailyReset);
    await app.settle(tester);
    expect(find.textContaining('already reviewed today'), findsOneWidget);
    await app.tap(tester, find.text('Review my answers'));
    expect(find.text('Rested'), findsOneWidget);
    await tester.enterText(field('wentWell'), 'Rested well');
    await app.settle(tester);
    await app.tap(tester, find.text('Next'));
    await app.tap(tester, find.text('Skip'));
    await app.tap(tester, find.text('Skip'));
    await app.tap(tester, find.text('Update review'));
    final history = await app.run(tester, () => h.resets.watchHistory().first);
    expect(history, hasLength(1));
    expect(history.single.answers.wentWell, 'Rested well');
  });

  testReset('clearing a written answer asks for confirmation', (tester) async {
    await app.pump(tester);
    await app.tap(tester, find.text('Begin reflection'));
    await tester.enterText(field('wentWell'), 'Something');
    await app.settle(tester);
    await app.tap(tester, find.text('Clear & skip'));
    expect(find.text('Skip this question?'), findsOneWidget);
    await app.tap(tester, find.text('Cancel'));
    expect(find.text('What went well today?'), findsOneWidget);
    expect(find.text('Something'), findsOneWidget);
  });

  testReset('leaving with unsaved answers asks before discarding', (tester) async {
    await app.pump(tester);
    await app.tap(tester, find.text('Begin reflection'));
    await tester.enterText(field('wentWell'), 'Draft');
    await app.settle(tester);
    await app.tap(tester, find.byIcon(Icons.arrow_back_ios_new_rounded));
    expect(find.text('Begin reflection'), findsOneWidget);
    await app.tap(tester, find.byIcon(Icons.close_rounded));
    expect(find.text('Leave your reflection?'), findsOneWidget);
    await app.tap(tester, find.text('Discard'));
    expect(find.text('stub:${Routes.today}'), findsOneWidget);
    expect(await app.run(tester, () => h.resets.getForDate(h.today)), isNull);
  });

  testReset('renders in dark mode', (tester) async {
    await app.run(tester, () => SeededDay.seed(h));
    await app.pump(tester, mode: ThemeMode.dark);
    expect(find.text('57%'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
