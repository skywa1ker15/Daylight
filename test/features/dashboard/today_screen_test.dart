import 'package:daylight/app/routes.dart';
import 'package:daylight/core/domain/routine_templates.dart';
import 'package:daylight/core/domain/schedule.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/harness.dart';
import 'dashboard_test_app.dart';

String _percentText(WidgetTester tester) {
  final count = find.descendant(of: find.byKey(const ValueKey('progress-percent')), matching: find.byType(Text));
  return tester.widget<Text>(count).data!;
}

void main() {
  late Harness h;
  late DashboardTestApp app;

  setUp(() {
    h = Harness(now: DateTime(2026, 3, 11, 9)); // Wednesday morning
    app = DashboardTestApp(h);
  });

  tearDown(() async {
    await h.dispose();
  });

  Future<Habit> habit(String name, {HabitSchedule schedule = const HabitSchedule.daily()}) =>
      h.habits.create(HabitDraft(name: name, icon: 'book', color: 0xFFE8912D, schedule: schedule), isPremium: true);

  testDashboard('new user sees a welcome empty state with first steps', (tester) async {
    await app.pump(tester);

    expect(find.text('Good morning'), findsOneWidget);
    expect(find.text('WEDNESDAY, 11 MARCH'), findsOneWidget);
    expect(find.byKey(const ValueKey('daily-motivation')), findsOneWidget);
    expect(find.text('Let\'s shape your day'), findsOneWidget);
    expect(find.text('Build a habit'), findsOneWidget);
    expect(find.text('Choose a routine'), findsOneWidget);
    expect(find.text('Plan today'), findsOneWidget);
    expect(find.byKey(const ValueKey('progress-hero')), findsNothing);

    await tester.tap(find.text('Build a habit'));
    await app.settle(tester);
    expect(find.text('stub:/habits/new'), findsOneWidget);
  });

  testDashboard('progress is computed from real completions', (tester) async {
    await tester.runAsync(() async {
      await h.profile.update((await h.profile.get()).copyWith(displayName: 'Alex Morgan'));
      final a = await habit('Read');
      await habit('Walk');
      await h.habits.complete(a.id, h.today);
      await h.tasks.add('Call the dentist', h.today);
    });
    await app.pump(tester);

    expect(find.text('Good morning, Alex'), findsOneWidget);
    // 1 of 3 items done (2 habits + 1 task).
    expect(_percentText(tester), '33%');
    expect(find.text('1 of 3 done'), findsOneWidget);
    expect(find.text('Read'), findsOneWidget);
    expect(find.text('Call the dentist'), findsOneWidget);
  });

  testDashboard('completing a habit updates the progress ring', (tester) async {
    late Habit read;
    await tester.runAsync(() async {
      read = await habit('Read');
      await habit('Walk');
    });
    await app.pump(tester);
    expect(_percentText(tester), '0%');

    await tester.tap(find.byKey(ValueKey('habit-check-${read.id}')));
    await app.settle(tester);

    expect(_percentText(tester), '50%');
    final done = await tester.runAsync(() => h.habits.watchCompletions(habitId: read.id).first);
    expect(done!.single.localDate, h.today);

    // Undo.
    await tester.tap(find.byKey(ValueKey('habit-check-${read.id}')));
    await app.settle(tester);
    expect(_percentText(tester), '0%');
  });

  testDashboard('weekly-target habits show progress this week', (tester) async {
    await tester.runAsync(() => habit('Swim', schedule: HabitSchedule.weekly(3)));
    await app.pump(tester);
    expect(find.text('0/3 this week'), findsOneWidget);
  });

  testDashboard('adding a task from the quick-add sheet', (tester) async {
    await tester.runAsync(() => habit('Read'));
    await app.pump(tester);

    await tester.tap(find.byKey(const ValueKey('quick-add-button')));
    await app.settle(tester);
    expect(find.text('Quick add'), findsOneWidget);
    expect(find.text('New habit'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Buy groceries');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('quick-add-task-submit')));
    await app.settle(tester);

    expect(find.text('Buy groceries'), findsOneWidget);
    expect(find.text('Added to today'), findsOneWidget);
    final tasks = await tester.runAsync(() => h.tasks.watchForDate(h.today).first);
    expect(tasks!.single.title, 'Buy groceries');
    // 0 of 2 (habit + task).
    expect(_percentText(tester), '0%');
    expect(find.text('Ready when you are'), findsOneWidget);
  });

  testDashboard('completing a task with its check', (tester) async {
    late DayTask task;
    await tester.runAsync(() async => task = await h.tasks.add('Write report', h.today));
    await app.pump(tester);
    expect(_percentText(tester), '0%');

    await tester.tap(find.byKey(ValueKey('task-check-${task.id}')));
    await app.settle(tester);
    expect(_percentText(tester), '100%');
    expect(find.text('All done for today'), findsOneWidget);
  });

  testDashboard('swipe to delete a task, then undo', (tester) async {
    await tester.runAsync(() => h.tasks.add('Water plants', h.today));
    await app.pump(tester);

    await tester.drag(find.text('Water plants'), const Offset(-600, 0));
    await app.settle(tester);
    expect(find.text('Water plants'), findsNothing);
    expect(find.text('Task deleted'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await app.settle(tester);
    expect(find.text('Water plants'), findsOneWidget);
  });

  testDashboard('long-press opens the edit sheet and renames the task', (tester) async {
    await tester.runAsync(() => h.tasks.add('Draft email', h.today));
    await app.pump(tester);

    await tester.longPress(find.text('Draft email'));
    await app.settle(tester);
    expect(find.text('Edit task'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Send email');
    await tester.tap(find.text('Save'));
    await app.settle(tester);

    expect(find.text('Send email'), findsOneWidget);
    expect(find.text('Draft email'), findsNothing);
  });

  testDashboard('daily reset card: pending, evening emphasis, reviewed', (tester) async {
    await tester.runAsync(() => habit('Read'));
    await app.pump(tester);
    expect(find.byKey(const ValueKey('daily-reset-pending')), findsOneWidget);
    expect(find.text('Reviewed'), findsNothing);
  });

  testDashboard('daily reset card is emphasised after the evening time', (tester) async {
    h.clock.set(DateTime(2026, 3, 11, 21, 30));
    await tester.runAsync(() => habit('Read'));
    await app.pump(tester, mode: ThemeMode.dark);
    expect(find.byKey(const ValueKey('daily-reset-evening')), findsOneWidget);
    expect(find.text('Good evening'), findsOneWidget);

    await tester.tap(find.text('Begin'));
    await app.settle(tester);
    expect(find.text('stub:${Routes.dailyReset}'), findsOneWidget);
  });

  testDashboard('daily reset card shows Reviewed once today is reset', (tester) async {
    await tester.runAsync(() async {
      await habit('Read');
      await h.resets.save(
        DailyReset.draft(
          date: h.today,
          answers: const ReflectionAnswers(wentWell: 'A calm morning'),
          habitsCompleted: 0,
          habitsScheduled: 1,
          routinesCompleted: 0,
          routinesScheduled: 0,
          tasksCompleted: 0,
          tasksTotal: 0,
          completionPercent: 0,
        ),
      );
    });
    await app.pump(tester, reduceMotion: true);
    expect(find.byKey(const ValueKey('daily-reset-reviewed')), findsOneWidget);
    expect(find.text('Reviewed'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('daily-reset-reviewed')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('daily-reset-reviewed')));
    await app.settle(tester);
    expect(find.text('stub:${Routes.reflectionDetail('2026-03-11')}'), findsOneWidget);
  });

  testDashboard('routines show start and in-progress resume', (tester) async {
    late Routine morning;
    await tester.runAsync(() async {
      morning = await h.routines.createFromTemplate(kRoutineTemplates.first);
      await h.routines.startRun(morning.id, h.today);
    });
    await app.pump(tester);

    expect(find.text(morning.name), findsOneWidget);
    expect(find.textContaining('In progress'), findsOneWidget);
    await tester.ensureVisible(find.byKey(ValueKey('routine-start-${morning.id}')));
    await tester.pumpAndSettle();
    expect(find.text('Resume'), findsOneWidget);
    await tester.tap(find.byKey(ValueKey('routine-start-${morning.id}')));
    await app.settle(tester);
    expect(find.text('stub:${Routes.routineRun(morning.id)}'), findsOneWidget);
  });

  testDashboard('streak chip explains the perfect-day streak', (tester) async {
    await tester.runAsync(() => habit('Read'));
    await app.pump(tester);
    await tester.tap(find.byKey(const ValueKey('streak-chip')));
    await app.settle(tester);
    expect(find.textContaining('every habit scheduled for that day'), findsOneWidget);
    expect(find.text('Longest: 0 days'), findsOneWidget);
    await tester.tap(find.text('Got it'));
    await app.settle(tester);
    expect(find.text('Got it'), findsNothing);
  });

  testDashboard('streak reflects real perfect days', (tester) async {
    await tester.runAsync(() async {
      // Created two days ago and completed on both previous days.
      h.clock.set(DateTime(2026, 3, 9, 9));
      final read = await habit('Read');
      await h.habits.complete(read.id, h.today);
      h.clock.set(DateTime(2026, 3, 10, 9));
      await h.habits.complete(read.id, h.today);
      h.clock.set(DateTime(2026, 3, 11, 9));
    });
    await app.pump(tester);
    final streak = find.descendant(of: find.byKey(const ValueKey('streak-chip')), matching: find.byType(StreakBadge));
    expect(tester.widget<StreakBadge>(streak).count, 2);
  });

  testDashboard('free plan: new habit at the limit explains and offers Plus', (tester) async {
    await tester.runAsync(() async {
      for (var i = 0; i < 5; i++) {
        await habit('Habit $i');
      }
    });
    await app.pump(tester);

    await tester.tap(find.byKey(const ValueKey('quick-add-button')));
    await app.settle(tester);
    await tester.tap(find.text('New habit'));
    await app.settle(tester);

    expect(find.text('Habit limit reached'), findsOneWidget);
    await tester.tap(find.text('See Daylight Plus'));
    await app.settle(tester);
    expect(find.text('stub:${Routes.premium}'), findsOneWidget);
  });

  testDashboard('edit sheet: delete asks for confirmation and can be undone', (tester) async {
    await tester.runAsync(() async {
      await h.tasks.add('First', h.today);
      await h.tasks.add('Pay rent', h.today);
    });
    await app.pump(tester);

    await tester.longPress(find.text('Pay rent'));
    await app.settle(tester);
    await tester.tap(find.text('Delete task'));
    await app.settle(tester);
    expect(find.text('Delete this task?'), findsOneWidget);

    // Cancelling keeps the task.
    await tester.tap(find.text('Cancel'));
    await app.settle(tester);
    var tasks = await tester.runAsync(() => h.tasks.watchForDate(h.today).first);
    expect(tasks!.map((t) => t.title), ['First', 'Pay rent']);

    await tester.tap(find.text('Delete task'));
    await app.settle(tester);
    await tester.tap(find.text('Delete'));
    await app.settle(tester);
    expect(find.text('Pay rent'), findsNothing);
    expect(find.text('Task deleted'), findsOneWidget);
    tasks = await tester.runAsync(() => h.tasks.watchForDate(h.today).first);
    expect(tasks!.map((t) => t.title), ['First']);

    await tester.tap(find.text('Undo'));
    await app.settle(tester);
    tasks = await tester.runAsync(() => h.tasks.watchForDate(h.today).first);
    expect(tasks!.map((t) => t.title), ['First', 'Pay rent']);
    expect(find.text('Pay rent'), findsOneWidget);
  });

  testDashboard('edit sheet: move to tomorrow, then undo', (tester) async {
    await tester.runAsync(() => h.tasks.add('Book flights', h.today));
    await app.pump(tester);

    await tester.longPress(find.text('Book flights'));
    await app.settle(tester);
    await tester.tap(find.text('Move to tomorrow'));
    await app.settle(tester);
    expect(find.text('Book flights'), findsNothing);
    final tomorrow = await tester.runAsync(() => h.tasks.watchForDate(h.today.addDays(1)).first);
    expect(tomorrow!.single.title, 'Book flights');

    await tester.tap(find.text('Undo'));
    await app.settle(tester);
    expect(find.text('Book flights'), findsOneWidget);
    final today = await tester.runAsync(() => h.tasks.watchForDate(h.today).first);
    expect(today!.single.title, 'Book flights');
  });

  testDashboard('free plan: new routine at the limit offers free templates', (tester) async {
    await tester.runAsync(() async {
      for (var i = 0; i < 2; i++) {
        await h.routines.create(RoutineDraft(name: 'Custom $i', icon: 'book', color: 0xFF5B8DEF), isPremium: true);
      }
    });
    await app.pump(tester);

    await tester.tap(find.byKey(const ValueKey('quick-add-button')));
    await app.settle(tester);
    await tester.tap(find.text('New routine'));
    await app.settle(tester);

    expect(find.text('Routine limit reached'), findsOneWidget);
    await tester.tap(find.text('Browse free templates'));
    await app.settle(tester);
    expect(find.text('stub:${Routes.routines}'), findsOneWidget);
  });

  testDashboard('premium users go straight to the habit editor', (tester) async {
    await tester.runAsync(() async {
      for (var i = 0; i < 5; i++) {
        await habit('Habit $i');
      }
    });
    await app.pump(tester, premium: true);

    await tester.tap(find.byKey(const ValueKey('quick-add-button')));
    await app.settle(tester);
    await tester.tap(find.text('New habit'));
    await app.settle(tester);
    expect(find.text('stub:${Routes.habitNew}'), findsOneWidget);
  });
}
