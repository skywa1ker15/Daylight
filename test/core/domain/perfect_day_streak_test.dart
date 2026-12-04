import 'package:daylight/core/domain/dates.dart';
import 'package:daylight/core/domain/habit_history.dart';
import 'package:daylight/core/domain/perfect_day_streak.dart';
import 'package:daylight/core/domain/schedule.dart';
import 'package:flutter_test/flutter_test.dart';

final LocalDate mon = LocalDate(2026, 3, 2);
LocalDate d(int o) => mon.addDays(o);
Set<LocalDate> days(Iterable<int> o) => {for (final x in o) d(x)};

HabitHistory h(String id, HabitSchedule s, Iterable<int> done, {int created = 0, int? archived}) => HabitHistory(
      habitId: id,
      versions: [ScheduleVersion(effectiveFrom: d(created), schedule: s)],
      createdOn: d(created),
      completions: days(done),
      archivedOn: archived == null ? null : d(archived),
    );

void main() {
  const daily = HabitSchedule.daily();

  test('no habits → none', () {
    expect(PerfectDayStreak.compute(habits: const [], today: d(3)), PerfectDayStats.none);
  });

  test('all scheduled habits done counts the day; today pending does not break', () {
    final stats = PerfectDayStreak.compute(
      habits: [h('a', daily, [0, 1, 2, 3]), h('b', daily, [0, 1, 2, 3, 4])],
      today: d(4),
    );
    expect(stats.current, 4);
    expect(stats.longest, 4);
  });

  test('one missed habit breaks the run', () {
    final stats = PerfectDayStreak.compute(
      habits: [h('a', daily, [0, 1, 2, 3]), h('b', daily, [0, 2, 3])],
      today: d(3),
    );
    expect(stats.current, 2);
    expect(stats.longest, 2);
  });

  test('days with nothing scheduled are skipped', () {
    final stats = PerfectDayStreak.compute(
      habits: [h('mwf', HabitSchedule.weekdays({1, 3, 5}), [0, 2, 4, 7])],
      today: d(8),
    );
    expect(stats.current, 4);
  });

  test('habits only count after creation and before archiving', () {
    final stats = PerfectDayStreak.compute(
      habits: [
        h('a', daily, [0, 1, 2, 3, 4, 5]),
        h('late', daily, [3, 4, 5], created: 3),
        h('gone', daily, [0], archived: 1),
      ],
      today: d(5),
    );
    expect(stats.current, 6);
  });

  test('weekly-target habits never make a day imperfect', () {
    final stats = PerfectDayStreak.compute(
      habits: [h('a', daily, [0, 1, 2]), h('w', HabitSchedule.weekly(3), [])],
      today: d(2),
    );
    expect(stats.current, 3);
  });
}
