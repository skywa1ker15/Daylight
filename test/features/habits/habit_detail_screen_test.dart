import 'package:daylight/app/routes.dart';
import 'package:daylight/core/domain/schedule.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:daylight/features/habits/application/habit_calendar.dart';
import 'package:daylight/features/habits/presentation/widgets/habit_calendar_view.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/harness.dart';
import 'habits_test_app.dart';

void main() {
  late Harness h;
  late HabitsTestApp app;

  setUp(() {
    h = Harness(now: DateTime(2026, 3, 2, 9)); // Monday 2 March
    app = HabitsTestApp(h);
  });

  tearDown(() async => h.dispose());

  /// Daily habit created 2 March, done 2–4 and 6–10 March, missed 5 March;
  /// today is Wednesday 11 March (pending).
  Future<Habit> seedDailyHistory(WidgetTester tester) async {
    late Habit habit;
    await tester.runAsync(() async {
      habit = await app.seedHabit('Read');
      h.advanceDays(9);
      for (final d in [2, 3, 4, 6, 7, 8, 9, 10]) {
        await h.habits.complete(habit.id, LocalDate(2026, 3, d));
      }
    });
    return habit;
  }

  HabitDayState dayState(WidgetTester tester, LocalDate d) =>
      tester.widget<HabitCalendarDay>(find.byKey(ValueKey('cal-${d.toIsoString()}'))).state;

  int streakIn(WidgetTester tester, String key) => tester
      .widget<StreakBadge>(find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(StreakBadge)))
      .count;

  testHabits('shows streaks and completion rates computed from real data', (tester) async {
    final habit = await seedDailyHistory(tester);
    await app.pump(tester, tall: true);
    app.router.push(Routes.habitDetail(habit.id));
    await app.settle(tester);

    expect(find.text('Read'), findsWidgets);
    expect(streakIn(tester, 'detail-current-streak'), 5);
    final longest = tester.widget<AnimatedCount>(
      find.descendant(of: find.byKey(const ValueKey('detail-longest-streak')), matching: find.byType(AnimatedCount)),
    );
    expect(longest.value, 5);
    expect(find.text('8 completions in total.'), findsOneWidget);
    // Last 7 days: 6 scheduled past days (today pending), 5 completed.
    expect(
      find.descendant(of: find.byKey(const ValueKey('detail-weekly-rate')), matching: find.text('83%')),
      findsOneWidget,
    );
    // Since creation: 9 scheduled days, 8 completed.
    expect(
      find.descendant(of: find.byKey(const ValueKey('detail-monthly-rate')), matching: find.text('89%')),
      findsOneWidget,
    );
    expect(find.text('Scheduled days completed in the last 7 days.'), findsOneWidget);
    expect(find.text('Yesterday'), findsOneWidget);
  });

  testHabits('calendar renders completed, missed, today, future and untracked days', (tester) async {
    final habit = await seedDailyHistory(tester);
    await app.pump(tester, tall: true);
    app.router.push(Routes.habitDetail(habit.id));
    await app.settle(tester);

    expect(find.text('March 2026'), findsOneWidget);
    expect(dayState(tester, LocalDate(2026, 3, 1)), HabitDayState.inactive);
    expect(dayState(tester, LocalDate(2026, 3, 2)), HabitDayState.completed);
    expect(dayState(tester, LocalDate(2026, 3, 5)), HabitDayState.missed);
    expect(dayState(tester, LocalDate(2026, 3, 11)), HabitDayState.today);
    expect(dayState(tester, LocalDate(2026, 3, 12)), HabitDayState.future);
    for (final label in ['Completed', 'Missed', 'Upcoming', 'Not tracked']) {
      expect(find.text(label), findsOneWidget);
    }
  });

  testHabits('tapping a recent day toggles it; older days are locked', (tester) async {
    final habit = await seedDailyHistory(tester);
    await app.pump(tester, tall: true);
    app.router.push(Routes.habitDetail(habit.id));
    await app.settle(tester);

    await tester.tap(find.byKey(const ValueKey('cal-2026-03-05')));
    await app.settle(tester);
    expect(dayState(tester, LocalDate(2026, 3, 5)), HabitDayState.completed);
    expect(streakIn(tester, 'detail-current-streak'), 9);

    await tester.tap(find.byKey(const ValueKey('cal-2026-03-02')));
    await app.settle(tester);
    expect(find.text('Only the last 7 days can be changed, so your history stays honest.'), findsOneWidget);
    expect(dayState(tester, LocalDate(2026, 3, 2)), HabitDayState.completed);

    // Today's check in the hero card.
    await tester.tap(find.byKey(const ValueKey('detail-today-check')));
    await app.settle(tester);
    expect(dayState(tester, LocalDate(2026, 3, 11)), HabitDayState.completed);
    expect(find.text('Done for today. Nice work.'), findsOneWidget);
  });

  testHabits('weekday habits show rest days and month navigation', (tester) async {
    h.clock.advance(const Duration(days: -10)); // Friday 20 February
    late Habit habit;
    await tester.runAsync(() async {
      habit = await app.seedHabit('Gym', schedule: HabitSchedule.weekdays({1, 3, 5}));
      h.advanceDays(19); // Wednesday 11 March
    });
    await app.pump(tester, tall: true);
    app.router.push(Routes.habitDetail(habit.id));
    await app.settle(tester);

    expect(dayState(tester, LocalDate(2026, 3, 10)), HabitDayState.rest);
    expect(find.text('Rest day'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('calendar-prev')));
    await app.settle(tester);
    expect(find.text('February 2026'), findsOneWidget);
    expect(dayState(tester, LocalDate(2026, 2, 19)), HabitDayState.inactive);
    expect(dayState(tester, LocalDate(2026, 2, 24)), HabitDayState.rest);
    expect(dayState(tester, LocalDate(2026, 2, 25)), HabitDayState.missed);

    await tester.tap(find.byKey(const ValueKey('calendar-next')));
    await app.settle(tester);
    expect(find.text('March 2026'), findsOneWidget);
  });

  testHabits('archive and delete from the detail screen', (tester) async {
    late Habit habit;
    await tester.runAsync(() async {
      habit = await app.seedHabit('Stretch');
    });
    await app.pump(tester, tall: true);
    app.router.push(Routes.habitDetail(habit.id));
    await app.settle(tester);

    await tester.tap(find.byKey(const ValueKey('detail-archive')));
    await app.settle(tester);
    await tester.tap(find.text('Archive'));
    await app.settle(tester);
    expect(find.byKey(const ValueKey('detail-archived-banner')), findsOneWidget);
    expect(find.byKey(const ValueKey('detail-today-check')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('detail-delete')));
    await app.settle(tester);
    await tester.tap(find.text('Delete'));
    await app.settle(tester);
    expect(await app.db(tester, () => h.habits.getHabit(habit.id)), isNull);
    expect(find.text('Build your first habit'), findsOneWidget);
  });
}
