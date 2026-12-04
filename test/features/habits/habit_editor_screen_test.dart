import 'package:daylight/app/routes.dart';
import 'package:daylight/core/domain/schedule.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/harness.dart';
import 'habits_test_app.dart';

void main() {
  late Harness h;
  late HabitsTestApp app;

  setUp(() {
    h = Harness(now: DateTime(2026, 3, 11, 9));
    app = HabitsTestApp(h);
  });

  tearDown(() async => h.dispose());

  Future<void> tapSave(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('habit-save')));
    await app.settle(tester);
  }

  testHabits('create shows validation errors, then saves a valid habit', (tester) async {
    await app.pump(tester, tall: true);
    app.router.push(Routes.habitNew);
    await app.settle(tester);

    await tapSave(tester);
    expect(find.text('Give your habit a name.'), findsWidgets);
    expect(await app.db(tester, () => h.habits.countActive()), 0);

    await tester.enterText(find.byKey(const ValueKey('habit-name')).last, 'Read 10 pages');
    await tester.tap(find.text('Specific days'));
    await app.settle(tester);
    // Clear the default weekday selection (Mon–Fri) → schedule error.
    for (var d = 1; d <= 5; d++) {
      await tester.tap(find.byKey(ValueKey('weekday-$d')));
      await tester.pump();
    }
    await tapSave(tester);
    expect(find.byKey(const ValueKey('schedule-error')), findsOneWidget);
    expect(find.text('Choose at least one day of the week.'), findsWidgets);

    await tester.tap(find.byKey(const ValueKey('weekday-2')));
    await tester.tap(find.byKey(const ValueKey('weekday-4')));
    await tester.pump();
    await tester.ensureVisible(find.byKey(const ValueKey('reminder-switch')));
    await tester.tap(find.byKey(const ValueKey('reminder-switch')));
    await app.settle(tester);
    // Notifications are off by default → explain and link to settings.
    expect(find.byKey(const ValueKey('reminder-notifications-off')), findsOneWidget);

    await tapSave(tester);
    final habits = await app.db(tester, () => h.habits.watchActive().first);
    expect(habits.single.name, 'Read 10 pages');
    expect(habits.single.schedule, HabitSchedule.weekdays({2, 4}));
    expect(habits.single.reminderMinutes, 8 * 60);
    expect(find.text('Habits'), findsOneWidget); // back on the list
  });

  testHabits('notification note links to notification settings', (tester) async {
    await app.pump(tester, tall: true);
    app.router.push(Routes.habitNew);
    await app.settle(tester);
    await tester.ensureVisible(find.byKey(const ValueKey('reminder-switch')));
    await tester.tap(find.byKey(const ValueKey('reminder-switch')));
    await app.settle(tester);
    await tester.ensureVisible(find.text('Notification settings'));
    await tester.tap(find.text('Notification settings'));
    await app.settle(tester);
    expect(find.text('stub:/settings/notifications'), findsOneWidget);
  });

  testHabits('weekly goal stepper sets the target', (tester) async {
    await app.pump(tester, tall: true);
    app.router.push(Routes.habitNew);
    await app.settle(tester);
    await tester.enterText(find.byKey(const ValueKey('habit-name')).last, 'Run');
    await tester.tap(find.text('Weekly goal'));
    await app.settle(tester);
    await tester.tap(find.byKey(const ValueKey('weekly-plus')));
    await tester.tap(find.byKey(const ValueKey('weekly-plus')));
    await app.settle(tester);
    await tapSave(tester);
    final habits = await app.db(tester, () => h.habits.watchActive().first);
    expect(habits.single.schedule, HabitSchedule.weekly(5));
  });

  testHabits('editing the schedule records a new version from today', (tester) async {
    late Habit habit;
    await tester.runAsync(() async {
      habit = await app.seedHabit('Gym');
    });
    h.advanceDays(2);
    await app.pump(tester, tall: true);
    app.router.push(Routes.habitEdit(habit.id));
    await app.settle(tester);
    expect(find.text('Edit habit'), findsOneWidget);
    expect(find.text('Gym'), findsWidgets);

    await tester.tap(find.text('Specific days'));
    await app.settle(tester);
    expect(find.byKey(const ValueKey('schedule-change-note')), findsOneWidget);
    await tapSave(tester);

    final versions = await app.db(tester, () => h.habits.scheduleVersions(habit.id));
    expect(versions.length, 2);
    expect(versions.first.schedule, const HabitSchedule.daily());
    expect(versions.last.schedule, HabitSchedule.weekdays({1, 2, 3, 4, 5}));
    expect(versions.last.effectiveFrom, h.today);
  });

  testHabits('archive and delete from the editor ask for confirmation', (tester) async {
    late Habit habit;
    await tester.runAsync(() async {
      habit = await app.seedHabit('Meditate');
    });
    await app.pump(tester, tall: true);
    app.router.push(Routes.habitEdit(habit.id));
    await app.settle(tester);

    await tester.ensureVisible(find.byKey(const ValueKey('editor-archive')));
    await tester.tap(find.byKey(const ValueKey('editor-archive')));
    await app.settle(tester);
    expect(find.text('Archive "Meditate"?'), findsOneWidget);
    await tester.tap(find.text('Archive'));
    await app.settle(tester);
    expect((await app.db(tester, () => h.habits.getHabit(habit.id)))!.isArchived, isTrue);

    await tester.ensureVisible(find.byKey(const ValueKey('editor-delete')));
    await tester.tap(find.byKey(const ValueKey('editor-delete')));
    await app.settle(tester);
    expect(find.text('Delete "Meditate"?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await app.settle(tester);
    expect(await app.db(tester, () => h.habits.getHabit(habit.id)), isNotNull);

    await tester.tap(find.byKey(const ValueKey('editor-delete')));
    await app.settle(tester);
    await tester.tap(find.text('Delete'));
    await app.settle(tester);
    expect(await app.db(tester, () => h.habits.getHabit(habit.id)), isNull);
    expect(find.text('Build your first habit'), findsOneWidget);
  });

  testHabits('leaving with unsaved changes asks to discard', (tester) async {
    await app.pump(tester, tall: true);
    app.router.push(Routes.habitNew);
    await app.settle(tester);
    await tester.enterText(find.byKey(const ValueKey('habit-name')).last, 'Draft');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.close_rounded));
    await app.settle(tester);
    expect(find.text('Discard changes?'), findsOneWidget);
    await tester.tap(find.text('Discard'));
    await app.settle(tester);
    expect(find.text('Build your first habit'), findsOneWidget);
  });
}
