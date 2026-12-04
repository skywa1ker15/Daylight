import 'package:daylight/core/domain/dates.dart';
import 'package:daylight/core/domain/habit_history.dart';
import 'package:daylight/core/domain/insights_calculator.dart';
import 'package:daylight/core/domain/schedule.dart';
import 'package:flutter_test/flutter_test.dart';

final LocalDate mon = LocalDate(2026, 3, 2);
LocalDate d(int o) => mon.addDays(o);
Set<LocalDate> days(Iterable<int> o) => {for (final x in o) d(x)};

HabitHistory h(String id, HabitSchedule s, Iterable<int> done, {int created = 0}) => HabitHistory(
      habitId: id,
      versions: [ScheduleVersion(effectiveFrom: d(created), schedule: s)],
      createdOn: d(created),
      completions: days(done),
    );

void main() {
  const daily = HabitSchedule.daily();

  test('weekly activity has 7 bars ending today with real counts', () {
    final bars = InsightsCalculator.weeklyActivity(
      habits: [h('a', daily, [8, 9, 13]), h('b', HabitSchedule.weekdays({1}), [7])],
      today: d(13),
    );
    expect(bars, hasLength(7));
    expect(bars.first.date, d(7));
    expect(bars.last.date, d(13));
    expect(bars.first, DayActivity(date: d(7), completed: 1, scheduled: 2)); // Monday: both due, b done
    expect(bars[1], DayActivity(date: d(8), completed: 1, scheduled: 1));
    expect(bars[3].rate, 0);
    expect(bars.last.completed, 1);
  });

  test('no habits → bars with null rates (no fabricated numbers)', () {
    final bars = InsightsCalculator.weeklyActivity(habits: const [], today: d(6));
    expect(bars.every((b) => b.rate == null), isTrue);
  });

  test('trend returns one point per day for 30/90/365', () {
    for (final n in [30, 90, 365]) {
      expect(InsightsCalculator.completionTrend(habits: [h('a', daily, [])], today: d(400), days: n), hasLength(n));
    }
  });

  test('weekly-target habits appear in activity only when done', () {
    final bars = InsightsCalculator.dailyActivity(
      habits: [h('w', HabitSchedule.weekly(2), [1])],
      from: d(0),
      to: d(2),
    );
    expect(bars.map((b) => b.scheduled), [0, 1, 0]);
  });

  test('best habits ranks by rate and excludes thin data', () {
    final best = InsightsCalculator.bestHabits(
      habits: [
        h('great', daily, [for (var i = 0; i < 14; i++) i]),
        h('ok', daily, [for (var i = 0; i < 14; i += 2) i]),
        h('new', daily, [13], created: 13),
      ],
      today: d(13),
      days: 14,
    );
    expect(best.map((b) => b.habitId), ['great', 'ok']);
    expect(best.first.rate.value, 1.0);
    expect(best.first.streak.current, 14);
  });

  test('weekday consistency aggregates by weekday and skips pending today', () {
    final w = InsightsCalculator.weekdayConsistency(
      habits: [h('a', daily, [0, 7, 1])], // Mondays done twice, one Tuesday
      today: d(13),
      days: 14,
    );
    expect(w, hasLength(7));
    expect(w[0].rate.value, 1.0); // Monday 2/2
    expect(w[1].rate.value, 0.5); // Tuesday 1/2
    expect(w[6].rate.scheduled, 1); // Sunday today pending excluded
  });

  test('routine completion rates use the routine schedule', () {
    final r = InsightsCalculator.routineCompletionRates(
      routines: [
        RoutineHistory(
          routineId: 'r',
          schedule: HabitSchedule.weekdays({1, 3, 5}),
          createdOn: d(0),
          completedDates: days([0, 2]),
        ),
      ],
      today: d(6),
      days: 7,
    );
    expect(r.single.rate.completed, 2);
    expect(r.single.rate.scheduled, 3);
  });

  test('snapshot reports insufficient data for a brand-new user', () {
    final s = InsightsCalculator.snapshot(habits: [h('a', daily, [], created: 6)], routines: const [], today: d(6), days: 7);
    expect(s.isSufficient, isFalse);
    expect(s.totalCompletions, 0);
    expect(s.mostConsistentWeekday, isNull);
  });

  test('snapshot with history', () {
    final s = InsightsCalculator.snapshot(
      habits: [h('a', daily, [for (var i = 0; i < 14; i++) i])],
      routines: const [],
      today: d(13),
      days: 7,
    );
    expect(s.isSufficient, isTrue);
    expect(s.overall.value, 1.0);
    expect(s.totalCompletions, 7);
    expect(s.bestCurrentStreak, 14);
    expect(s.activity, hasLength(7));
  });
}
