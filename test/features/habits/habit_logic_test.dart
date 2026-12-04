import 'package:daylight/core/domain/schedule.dart';
import 'package:daylight/core/domain/streak_calculator.dart';
import 'package:daylight/features/habits/application/habit_calendar.dart';
import 'package:daylight/features/habits/application/habit_form.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_test/flutter_test.dart';

HabitStats _stats({
  required List<ScheduleVersion> versions,
  required LocalDate createdOn,
  Set<LocalDate> done = const {},
  DateTime? archivedAt,
}) {
  final habit = Habit(
    id: 'h',
    userId: 'local',
    name: 'Read',
    icon: 'book',
    color: 0xFFE8912D,
    schedule: versions.last.schedule,
    createdAt: createdOn.toLocalDateTime(),
    updatedAt: createdOn.toLocalDateTime(),
    archivedAt: archivedAt,
  );
  return HabitStats(
    habit: habit,
    streak: HabitStreak.none,
    weeklyRate: null,
    monthlyRate: null,
    totalCompletions: done.length,
    completedDates: done,
    versions: versions,
    createdOn: createdOn,
  );
}

void main() {
  group('HabitForm', () {
    test('requires a name and reports friendly errors', () {
      const form = HabitForm(name: '   ');
      expect(form.validate()['name'], 'Give your habit a name.');
      final long = HabitForm(name: 'x' * 61);
      expect(long.validate()['name'], contains('60 characters'));
      expect(const HabitForm(name: 'Read').validate(), isEmpty);
    });

    test('specific days need at least one weekday', () {
      const form = HabitForm(name: 'Gym', scheduleType: ScheduleType.weekdays, weekdays: {});
      expect(form.validate()['schedule'], 'Choose at least one day of the week.');
      final fixed = form.toggleWeekday(1).toggleWeekday(3);
      expect(fixed.validate(), isEmpty);
      expect(fixed.schedule, HabitSchedule.weekdays({1, 3}));
      expect(fixed.toggleWeekday(3).weekdays, {1});
    });

    test('weekly target stepper is clamped to 1…7', () {
      const form = HabitForm(name: 'Run', scheduleType: ScheduleType.weekly, weeklyTarget: 1);
      expect(form.stepWeeklyTarget(-1).weeklyTarget, 1);
      expect(form.stepWeeklyTarget(3).schedule, HabitSchedule.weekly(4));
      expect(const HabitForm(weeklyTarget: 7).stepWeeklyTarget(1).weeklyTarget, 7);
    });

    test('reminder only saved when enabled; description trimmed to null', () {
      const off = HabitForm(name: 'A', description: '  ', reminderMinutes: 600);
      expect(off.toDraft().reminderMinutes, isNull);
      expect(off.toDraft().description, isNull);
      final on = off.copyWith(reminderEnabled: true);
      expect(on.toDraft().reminderMinutes, 600);
      expect(on == off, isFalse);
    });
  });

  group('HabitCalendar', () {
    final created = LocalDate(2026, 3, 2); // Monday
    final today = LocalDate(2026, 3, 11); // Wednesday

    test('daily habit states', () {
      final s = _stats(
        versions: [ScheduleVersion(effectiveFrom: created, schedule: const HabitSchedule.daily())],
        createdOn: created,
        done: {LocalDate(2026, 3, 9)},
      );
      expect(HabitCalendar.stateOf(s, LocalDate(2026, 3, 1), today), HabitDayState.inactive);
      expect(HabitCalendar.stateOf(s, LocalDate(2026, 3, 9), today), HabitDayState.completed);
      expect(HabitCalendar.stateOf(s, LocalDate(2026, 3, 10), today), HabitDayState.missed);
      expect(HabitCalendar.stateOf(s, today, today), HabitDayState.today);
      expect(HabitCalendar.stateOf(s, LocalDate(2026, 3, 12), today), HabitDayState.future);
    });

    test('weekday habits have rest days and respect schedule versions', () {
      final s = _stats(
        versions: [
          ScheduleVersion(effectiveFrom: created, schedule: HabitSchedule.weekdays({1, 3, 5})),
          ScheduleVersion(effectiveFrom: LocalDate(2026, 3, 9), schedule: const HabitSchedule.daily()),
        ],
        createdOn: created,
      );
      expect(HabitCalendar.stateOf(s, LocalDate(2026, 3, 3), today), HabitDayState.rest); // Tue, old schedule
      expect(HabitCalendar.stateOf(s, LocalDate(2026, 3, 4), today), HabitDayState.missed); // Wed
      expect(HabitCalendar.stateOf(s, LocalDate(2026, 3, 10), today), HabitDayState.missed); // Tue, daily now
      expect(HabitCalendar.legendFor(s), contains(HabitDayState.rest));
    });

    test('weekly-goal habits never show missed days', () {
      final s = _stats(
        versions: [ScheduleVersion(effectiveFrom: created, schedule: HabitSchedule.weekly(3))],
        createdOn: created,
      );
      expect(HabitCalendar.stateOf(s, LocalDate(2026, 3, 5), today), HabitDayState.open);
      expect(HabitCalendar.legendFor(s), isNot(contains(HabitDayState.missed)));
    });

    test('only the last 7 days of an active habit are editable', () {
      final s = _stats(
        versions: [ScheduleVersion(effectiveFrom: created, schedule: const HabitSchedule.daily())],
        createdOn: created,
      );
      expect(HabitCalendar.canEdit(s, today, today), isTrue);
      expect(HabitCalendar.canEdit(s, today.addDays(-6), today), isTrue);
      expect(HabitCalendar.canEdit(s, today.addDays(-7), today), isFalse);
      expect(HabitCalendar.canEdit(s, today.addDays(1), today), isFalse);
      final archived = _stats(
        versions: [ScheduleVersion(effectiveFrom: created, schedule: const HabitSchedule.daily())],
        createdOn: created,
        archivedAt: DateTime(2026, 3, 10),
      );
      expect(HabitCalendar.canEdit(archived, today, today), isFalse);
    });

    test('month grid is Monday-first and whole weeks', () {
      final grid = HabitCalendar.monthGrid(LocalDate(2026, 3, 15));
      expect(grid.length % 7, 0);
      expect(grid.take(6).every((c) => c == null), isTrue); // 1 March 2026 is a Sunday
      expect(grid[6], LocalDate(2026, 3, 1));
      expect(grid.whereType<LocalDate>().length, 31);
      expect(HabitCalendar.shiftMonth(LocalDate(2026, 1, 20), -1), LocalDate(2025, 12, 1));
      expect(HabitCalendar.shiftMonth(LocalDate(2025, 12, 1), 1), LocalDate(2026, 1, 1));
    });

    test('text helpers', () {
      expect(HabitText.streakCount(1, StreakUnit.weeks), '1 week');
      expect(HabitText.streakCount(3, StreakUnit.days), '3 days');
      expect(HabitText.relativeDate(today, today), 'Today');
      expect(HabitText.relativeDate(today.addDays(-1), today), 'Yesterday');
      expect(HabitText.relativeDate(LocalDate(2026, 3, 2), today), 'Mon, 2 Mar');
      expect(HabitText.monthTitle(today), 'March 2026');
    });
  });
}
