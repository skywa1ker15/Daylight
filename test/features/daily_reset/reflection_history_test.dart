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

  Future<void> seedResets(WidgetTester tester) => app.run(tester, () async {
        await h.resets.save(DailyReset.draft(
          date: h.today,
          answers: const ReflectionAnswers(wentWell: 'Great focus today', priorityTomorrow: 'Gym'),
          habitsCompleted: 2,
          habitsScheduled: 4,
          routinesCompleted: 1,
          routinesScheduled: 1,
          tasksCompleted: 1,
          tasksTotal: 3,
          completionPercent: 50,
        ));
        await h.resets.save(DailyReset.draft(
          date: h.today.subtractDays(1),
          answers: const ReflectionAnswers(improve: 'Less phone time'),
          habitsCompleted: 3,
          habitsScheduled: 3,
          routinesCompleted: 0,
          routinesScheduled: 0,
          tasksCompleted: 0,
          tasksTotal: 0,
          completionPercent: 100,
        ));
        await h.resets.save(DailyReset.draft(
          date: h.today.subtractDays(5),
          answers: ReflectionAnswers.empty,
          habitsCompleted: 0,
          habitsScheduled: 0,
          routinesCompleted: 0,
          routinesScheduled: 0,
          tasksCompleted: 0,
          tasksTotal: 0,
          completionPercent: 0,
        ));
      });

  testReset('empty history shows a friendly empty state that starts a reset', (tester) async {
    await app.pump(tester, initialLocation: Routes.reflectionHistory);
    expect(find.text('No reflections yet'), findsOneWidget);
    await app.tap(tester, find.text('Start today’s reset'));
    expect(find.text('Begin reflection'), findsOneWidget);
  });

  testReset('history lists past resets newest first with previews', (tester) async {
    await seedResets(tester);
    await app.pump(tester, initialLocation: Routes.reflectionHistory);

    expect(find.text('3 days reviewed'), findsOneWidget);
    expect(find.text('Review today'), findsNothing, reason: 'today is already reviewed');
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Yesterday'), findsOneWidget);
    expect(find.text('Friday, March 6'), findsOneWidget);
    expect(find.text('Great focus today'), findsOneWidget);
    expect(find.text('Less phone time'), findsOneWidget);
    expect(find.text('No written reflection'), findsOneWidget);
    expect(find.text('50%'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);

    final todayY = tester.getTopLeft(find.text('Today')).dy;
    final yesterdayY = tester.getTopLeft(find.text('Yesterday')).dy;
    expect(todayY, lessThan(yesterdayY));
  });

  testReset('detail shows the full reflection and snapshot stats', (tester) async {
    await seedResets(tester);
    await app.pump(tester, initialLocation: Routes.reflectionHistory);
    await app.tap(tester, find.text('Great focus today'));

    expect(find.text('Wednesday, March 11'), findsOneWidget);
    expect(find.text('50%'), findsOneWidget);
    expect(find.bySemanticsLabel('Habits: 2 of 4'), findsOneWidget);
    expect(find.bySemanticsLabel('Tasks: 1 of 3'), findsOneWidget);
    expect(find.text('2 tasks left open.'), findsOneWidget);
    expect(find.text('Great focus today'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Gym'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('Skipped'), findsOneWidget);
  });

  testReset('deleting a reflection asks first and removes it', (tester) async {
    await seedResets(tester);
    await app.pump(tester, initialLocation: Routes.reflectionDetail(h.today.subtractDays(1).toIsoString()));
    expect(find.text('Less phone time'), findsOneWidget);
    await app.tap(tester, find.byIcon(Icons.delete_rounded));
    expect(find.text('Delete this reflection?'), findsOneWidget);
    await app.tap(tester, find.text('Delete'));
    final history = await app.run(tester, () => h.resets.watchHistory().first);
    expect(history.map((r) => r.localDate), isNot(contains(h.today.subtractDays(1))));
  });

  testReset('unknown or invalid date shows a not-found state', (tester) async {
    await app.pump(tester, initialLocation: Routes.reflectionDetail('2026-02-30'));
    expect(find.text('No reflection for this day'), findsOneWidget);
  });
}
