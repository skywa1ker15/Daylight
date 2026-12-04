import 'package:daylight/core/domain/daily_progress.dart';
import 'package:daylight/core/domain/schedule.dart';
import 'package:daylight/core/domain/streak_calculator.dart';
import 'package:daylight/features/dashboard/application/dashboard_logic.dart';
import 'package:daylight/features/dashboard/application/motivation.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_test/flutter_test.dart';

Routine _routine(String id, RoutineTimeOfDay t, {int sortOrder = 0}) => Routine(
  id: id,
  userId: 'local',
  name: id,
  icon: 'sun',
  color: 0xFFE8912D,
  timeOfDay: t,
  schedule: const HabitSchedule.daily(),
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
  sortOrder: sortOrder,
);

RoutineDayStatus _status(Routine r, {bool due = true, bool done = false, RoutineRun? run}) => RoutineDayStatus(
  routine: r,
  date: LocalDate(2026, 3, 11),
  stepCount: 3,
  isDue: due,
  isCompletedToday: done,
  activeRun: run,
);

void main() {
  group('DashboardText', () {
    test('long date', () {
      expect(DashboardText.longDate(LocalDate(2026, 12, 4)), 'Friday, 4 December');
      expect(DashboardText.longDate(LocalDate(2026, 3, 11)), 'Wednesday, 11 March');
    });

    test('greeting by time of day with first name', () {
      expect(DashboardText.greeting(DateTime(2026, 1, 1, 8), null), 'Good morning');
      expect(DashboardText.greeting(DateTime(2026, 1, 1, 13), '  '), 'Good afternoon');
      expect(DashboardText.greeting(DateTime(2026, 1, 1, 19), 'Alex Morgan'), 'Good evening, Alex');
      expect(DashboardText.greeting(DateTime(2026, 1, 1, 23, 30), 'Sam'), 'Hello, Sam');
    });

    test('progress headline reflects real counts', () {
      DailyProgress p(int due, int done, int tasks, int tasksDone) => DailyProgress(
        habitsDue: due,
        habitsCompleted: done,
        tasksTotal: tasks,
        tasksCompleted: tasksDone,
        routinesDue: 0,
        routinesCompleted: 0,
      );
      expect(DashboardText.progressHeadline(DailyProgress.empty), 'A calm day');
      expect(DashboardText.progressHeadline(p(2, 0, 1, 0)), 'Ready when you are');
      expect(DashboardText.progressHeadline(p(2, 1, 1, 1)), '2 of 3 done');
      expect(DashboardText.progressHeadline(p(2, 2, 1, 1)), 'All done for today');
      expect(DashboardText.progressCaption(p(2, 1, 1, 0)), '2 items left. Keep the rhythm going.');
    });

    test('habit subtitle: weekly target, streak or schedule', () {
      Habit habit(HabitSchedule s) => Habit(
        id: 'h',
        userId: 'local',
        name: 'Read',
        icon: 'book',
        color: 0xFFE8912D,
        schedule: s,
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      );
      HabitDayStatus st(HabitSchedule s, {int streak = 0, int week = 0}) => HabitDayStatus(
        habit: habit(s),
        date: LocalDate(2026, 3, 11),
        isDue: true,
        isDone: false,
        streak: HabitStreak(current: streak, longest: streak, unit: StreakUnit.days),
        completionsThisWeek: week,
      );
      expect(DashboardText.habitSubtitle(st(HabitSchedule.weekly(3), week: 2)), '2/3 this week');
      expect(DashboardText.habitSubtitle(st(const HabitSchedule.daily(), streak: 4)), '4-day streak');
      expect(DashboardText.habitSubtitle(st(const HabitSchedule.daily())), 'Every day');
    });
  });

  test('evening detection uses the profile evening time', () {
    expect(isEveningFor(DateTime(2026, 1, 1, 20, 59), 1260), isFalse);
    expect(isEveningFor(DateTime(2026, 1, 1, 21), 1260), isTrue);
    expect(isEveningFor(DateTime(2026, 1, 1, 18, 30), 1110), isTrue);
  });

  group('orderRoutinesForToday', () {
    final morning = _routine('morning', RoutineTimeOfDay.morning);
    final afternoon = _routine('afternoon', RoutineTimeOfDay.afternoon);
    final evening = _routine('evening', RoutineTimeOfDay.evening);
    final anytime = _routine('anytime', RoutineTimeOfDay.anytime);

    test('morning: current part first, then anytime, then later parts', () {
      final ordered = orderRoutinesForToday([
        _status(evening),
        _status(anytime),
        _status(afternoon),
        _status(morning),
      ], DateTime(2026, 3, 11, 8));
      expect(ordered.map((s) => s.routine.id), ['morning', 'anytime', 'afternoon', 'evening']);
    });

    test('evening: missed earlier ones follow; completed and not-due handled', () {
      final run = RoutineRun(
        id: 'run',
        routineId: 'afternoon',
        userId: 'local',
        localDate: LocalDate(2026, 3, 11),
        startedAt: DateTime(2026, 3, 11, 14),
        completedStepIds: const ['a'],
        totalSteps: 3,
        status: RoutineRunStatus.inProgress,
      );
      final ordered = orderRoutinesForToday([
        _status(morning, done: true),
        _status(afternoon, run: run),
        _status(evening),
        _status(anytime, due: false),
      ], DateTime(2026, 3, 11, 20));
      expect(ordered.map((s) => s.routine.id), ['afternoon', 'evening', 'morning']);
    });
  });

  group('motivation', () {
    test('has ~40 distinct, non-empty lines', () {
      expect(kDailyMotivations.length, greaterThanOrEqualTo(40));
      expect(kDailyMotivations.toSet().length, kDailyMotivations.length);
      expect(kDailyMotivations.every((l) => l.trim().isNotEmpty), isTrue);
    });

    test('is deterministic per date and rotates day to day', () {
      final d = LocalDate(2026, 12, 4);
      expect(motivationFor(d), motivationFor(LocalDate(2026, 12, 4)));
      expect(motivationFor(d), isNot(motivationFor(d.addDays(1))));
      final month = {for (var i = 0; i < 30; i++) motivationFor(d.addDays(i))};
      expect(month.length, 30);
    });
  });
}
