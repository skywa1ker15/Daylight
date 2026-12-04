import 'package:daylight/core/domain/completion_rates.dart';
import 'package:daylight/core/domain/dates.dart';
import 'package:daylight/core/domain/habit_history.dart';
import 'package:daylight/core/domain/insights_calculator.dart';
import 'package:daylight/core/domain/schedule.dart';
import 'package:daylight/core/domain/streak_calculator.dart';
import 'package:daylight/features/insights/application/insights_logic.dart';
import 'package:daylight/shared/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

final today = LocalDate(2026, 3, 11); // Wednesday

HabitHistory daily(String id, LocalDate created, Iterable<LocalDate> done) => HabitHistory(
      habitId: id,
      versions: [ScheduleVersion(effectiveFrom: created, schedule: const HabitSchedule.daily())],
      createdOn: created,
      completions: done.toSet(),
    );

Iterable<LocalDate> days(LocalDate from, LocalDate to) => LocalDate.range(from, to);

const meta = ItemMeta(name: 'A', color: 0xFF000000, icon: 'book');

DailyReset reset(LocalDate d, int pct) => DailyReset.draft(
      date: d,
      answers: ReflectionAnswers.empty,
      habitsCompleted: 0,
      habitsScheduled: 0,
      routinesCompleted: 0,
      routinesScheduled: 0,
      tasksCompleted: 0,
      tasksTotal: 0,
      completionPercent: pct,
    );

InsightsView build({
  List<HabitHistory> habits = const [],
  List<RoutineHistory> routines = const [],
  List<DailyReset> resets = const [],
  Map<String, ItemMeta>? habitMeta,
  Map<String, ItemMeta> routineMeta = const {},
  bool premium = false,
  InsightsRange range = InsightsRange.month,
}) =>
    InsightsLogic.build(
      today: today,
      habits: habits,
      routines: routines,
      resets: resets,
      habitMeta: habitMeta ?? {for (final h in habits) h.habitId: meta},
      routineMeta: routineMeta,
      premium: premium,
      range: range,
    );

void main() {
  test('no data → nothing to show, no fabricated values', () {
    final v = build();
    expect(v.hasAnything, isFalse);
    expect(v.historyDays, 0);
    expect(v.week.overall, CompletionRate.empty);
    expect(v.week.isSufficient, isFalse);
    expect(v.currentStreak, isNull);
    expect(v.longestStreak, isNull);
    expect(v.extended, isNull);
    expect(v.resets.averagePercentThisWeek, isNull);
  });

  test('history days and warming-up threshold', () {
    expect(build(habits: [daily('a', today, const [])]).historyDays, 1);
    expect(build(habits: [daily('a', today, const [])]).hasEnoughHistory, isFalse);
    expect(build(habits: [daily('a', today.addDays(-2), const [])]).hasEnoughHistory, isTrue);
  });

  test('free users never get extended data; premium does', () {
    final h = [daily('a', today.addDays(-40), days(today.addDays(-40), today))];
    expect(build(habits: h).extended, isNull);
    expect(build(habits: h).trendPoints, isEmpty);
    final p = build(habits: h, premium: true);
    expect(p.extended!.windowDays, 30);
    expect(p.trendPoints.length, 30);
    expect(p.trendPoints.every((t) => t.rate == 1), isTrue);
  });

  test('habits without metadata (deleted) are ignored', () {
    final v = build(habits: [daily('a', today, [today]), daily('ghost', today, [today])], habitMeta: {'a': meta});
    expect(v.week.habits.map((c) => c.habitId), ['a']);
    expect(v.week.totalCompletions, 1);
  });

  test('streak highlights pick the best habit and keep its unit', () {
    final v = build(habits: [
      daily('a', today.addDays(-10), days(today.addDays(-2), today)),
      daily('b', today.addDays(-10), days(today.addDays(-9), today.addDays(-5))),
    ]);
    expect(v.currentStreak!.habitId, 'a');
    expect(v.currentStreak!.count, 3);
    expect(v.currentStreak!.unit, StreakUnit.days);
    expect(v.longestStreak!.habitId, 'b');
    expect(v.longestStreak!.count, 5);
    expect(v.longestStreak!.unitLabel, 'days');
  });

  test('reset summary counts Monday..today and averages snapshots', () {
    final s = InsightsLogic.resetSummary([
      reset(today, 80),
      reset(today.addDays(-2), 60), // Monday
      reset(today.addDays(-3), 10), // last Sunday
    ], today);
    expect(s.thisWeek, 2);
    expect(s.total, 3);
    expect(s.averagePercentThisWeek, 70);
    expect(s.lastDate, today);
  });

  test('period trend compares with the previous window', () {
    final created = today.addDays(-59);
    // Previous 30 days: every other day (15/30); current 30 days: all but today pending.
    final prev = [for (var i = 0; i < 30; i += 2) created.addDays(i)];
    final cur = days(today.addDays(-29), today.addDays(-1));
    final t = InsightsLogic.periodTrend(habits: [daily('a', created, [...prev, ...cur])], today: today, days: 30);
    expect(t.previous, const CompletionRate(completed: 15, scheduled: 30));
    expect(t.current, const CompletionRate(completed: 29, scheduled: 29)); // today pending is excluded
    expect(t.deltaPoints!.round(), 50);
    expect(t.currentCompletions, 29);
    expect(t.previousCompletions, 15);
    expect(t.mostImproved!.habitId, 'a');
  });

  test('period trend is not comparable without previous data', () {
    final t = InsightsLogic.periodTrend(habits: [daily('a', today.addDays(-5), [today])], today: today, days: 30);
    expect(t.isComparable, isFalse);
    expect(t.deltaPoints, isNull);
    expect(t.mostImproved, isNull);
  });

  test('bucketing: 30 daily, 90 weekly, 365 monthly, newest bucket ends today', () {
    List<DayActivity> act(int n) => InsightsCalculator.completionTrend(
          habits: [daily('a', today.addDays(-400), [today])],
          today: today,
          days: n,
        );
    expect(InsightsLogic.bucket(act(30), InsightsRange.month).length, 30);
    final q = InsightsLogic.bucket(act(90), InsightsRange.quarter);
    expect(q.length, 13);
    expect(q.last.to, today);
    expect(q.last.from, today.addDays(-6));
    expect(q.first.from, today.addDays(-89));
    expect(q.last.completed, 1);
    final y = InsightsLogic.bucket(act(365), InsightsRange.year);
    expect(y.length, 13);
    expect(y.last.to, today);
    expect(y.fold<int>(0, (a, p) => a + p.scheduled), 365);
  });

  test('trend points with nothing scheduled have no rate', () {
    final p = TrendPoint(from: today, to: today, completed: 0, scheduled: 0);
    expect(p.rate, isNull);
    expect(TrendPoint(from: today, to: today, completed: 1, scheduled: 4).rate, 0.25);
  });

  test('comparison sorting by rate, streak and name', () {
    HabitConsistency c(String id, int done, int sched, int streak) => HabitConsistency(
          habitId: id,
          rate: CompletionRate(completed: done, scheduled: sched),
          streak: HabitStreak(current: streak, longest: streak, unit: StreakUnit.days),
        );
    final rows = [c('x', 1, 4, 5), c('y', 3, 4, 1), c('z', 0, 0, 0)];
    const m = {
      'x': ItemMeta(name: 'Bravo', color: 0, icon: 'book'),
      'y': ItemMeta(name: 'Charlie', color: 0, icon: 'book'),
      'z': ItemMeta(name: 'Alpha', color: 0, icon: 'book'),
    };
    List<String> ids(ComparisonSort s) => InsightsLogic.sortComparison(rows, m, s).map((r) => r.habitId).toList();
    expect(ids(ComparisonSort.rate), ['y', 'x', 'z']);
    expect(ids(ComparisonSort.streak), ['x', 'y', 'z']);
    expect(ids(ComparisonSort.name), ['z', 'x', 'y']);
  });

  test('routine rate aggregates across routines', () {
    final r = RoutineHistory(
      routineId: 'r',
      schedule: const HabitSchedule.daily(),
      createdOn: today.addDays(-6),
      completedDates: {today.addDays(-1), today.addDays(-2)},
    );
    final v = build(routines: [r], routineMeta: {'r': meta});
    expect(v.routineCount, 1);
    expect(v.weekRoutineRate, const CompletionRate(completed: 2, scheduled: 6));
  });
}
