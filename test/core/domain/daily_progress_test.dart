import 'package:daylight/core/domain/daily_progress.dart';
import 'package:daylight/core/domain/dates.dart';
import 'package:daylight/core/domain/schedule.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('empty day has zero total and zero fraction', () {
    final p = DailyProgress.compute(
      habitsDueToday: const [],
      completedHabitIdsToday: const [],
      tasksTotal: 0,
      tasksCompleted: 0,
      routinesDueToday: const [],
      completedRoutineIdsToday: const [],
    );
    expect(p.total, 0);
    expect(p.fraction, 0);
    expect(p.isEmpty, isTrue);
    expect(p.isComplete, isFalse);
  });

  test('combines habits, tasks and routines', () {
    final p = DailyProgress.compute(
      habitsDueToday: ['a', 'b', 'c'],
      completedHabitIdsToday: ['a', 'c'],
      tasksTotal: 4,
      tasksCompleted: 1,
      routinesDueToday: ['r1'],
      completedRoutineIdsToday: ['r1'],
    );
    expect(p.total, 8);
    expect(p.completed, 4);
    expect(p.remaining, 4);
    expect(p.fraction, 0.5);
    expect(p.percent, 50);
  });

  test('completions of items that are not due are ignored (never above 100%)', () {
    final p = DailyProgress.compute(
      habitsDueToday: ['a'],
      completedHabitIdsToday: ['a', 'not-due'],
      tasksTotal: 1,
      tasksCompleted: 5,
      routinesDueToday: const [],
      completedRoutineIdsToday: ['r-not-due'],
    );
    expect(p.completed, 2);
    expect(p.total, 2);
    expect(p.isComplete, isTrue);
  });

  test('duplicates in inputs are counted once', () {
    final p = DailyProgress.compute(
      habitsDueToday: ['a', 'a'],
      completedHabitIdsToday: ['a', 'a'],
      tasksTotal: 0,
      tasksCompleted: 0,
      routinesDueToday: const [],
      completedRoutineIdsToday: const [],
    );
    expect(p.total, 1);
    expect(p.completed, 1);
  });

  group('isHabitDue', () {
    final wed = LocalDate(2026, 3, 11);
    test('per-day schedules follow the weekday', () {
      expect(
          DailyProgress.isHabitDue(
              schedule: HabitSchedule.weekdays({3}), date: wed, completionsThisWeekBeforeDate: 0, completedOnDate: false),
          isTrue);
      expect(
          DailyProgress.isHabitDue(
              schedule: HabitSchedule.weekdays({4}), date: wed, completionsThisWeekBeforeDate: 0, completedOnDate: false),
          isFalse);
    });

    test('weekly target: due while unmet or completed today', () {
      final s = HabitSchedule.weekly(2);
      expect(DailyProgress.isHabitDue(schedule: s, date: wed, completionsThisWeekBeforeDate: 1, completedOnDate: false),
          isTrue);
      expect(DailyProgress.isHabitDue(schedule: s, date: wed, completionsThisWeekBeforeDate: 2, completedOnDate: false),
          isFalse);
      expect(DailyProgress.isHabitDue(schedule: s, date: wed, completionsThisWeekBeforeDate: 1, completedOnDate: true),
          isTrue);
    });
  });
}
