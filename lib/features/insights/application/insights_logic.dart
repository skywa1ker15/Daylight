import 'package:daylight/core/domain/completion_rates.dart';
import 'package:daylight/core/domain/dates.dart';
import 'package:daylight/core/domain/habit_history.dart';
import 'package:daylight/core/domain/insights_calculator.dart';
import 'package:daylight/core/domain/streak_calculator.dart';
import 'package:daylight/shared/models/models.dart';

/// Extended (Daylight Plus) insight windows.
enum InsightsRange {
  month(30, '30 days', 'Last 30 days'),
  quarter(90, '90 days', 'Last 90 days'),
  year(365, '1 year', 'Last 12 months');

  const InsightsRange(this.days, this.shortLabel, this.longLabel);

  final int days;
  final String shortLabel;
  final String longLabel;
}

/// Free insights always cover the last seven days.
const int kFreeWindowDays = 7;

/// Fewer days of history than this shows an "insights are warming up" state.
const int kMinimumHistoryDays = 3;

/// Display metadata for a habit or routine referenced by history.
class ItemMeta {
  const ItemMeta({required this.name, required this.color, required this.icon, this.archived = false});

  final String name;
  final int color;
  final String icon;
  final bool archived;
}

/// The habit holding the best current or longest streak.
class StreakHighlight {
  const StreakHighlight({required this.habitId, required this.count, required this.unit});

  final String habitId;
  final int count;
  final StreakUnit unit;

  String get unitLabel => unit == StreakUnit.weeks ? (count == 1 ? 'week' : 'weeks') : (count == 1 ? 'day' : 'days');
}

/// Summary of saved Daily Resets.
class ResetSummary {
  const ResetSummary({
    required this.thisWeek,
    required this.total,
    required this.averagePercentThisWeek,
    required this.lastDate,
  });

  /// Resets saved since Monday (inclusive) up to today.
  final int thisWeek;
  final int total;

  /// Mean of the saved completion snapshots this week; null with no resets.
  final int? averagePercentThisWeek;
  final LocalDate? lastDate;
}

/// Per-habit change between the current and the previous window.
class HabitTrend {
  const HabitTrend({required this.habitId, required this.current, required this.previous});

  final String habitId;
  final CompletionRate current;
  final CompletionRate previous;

  /// Change in percentage points; null when either window has no data.
  double? get deltaPoints {
    final c = current.value;
    final p = previous.value;
    if (c == null || p == null) return null;
    return (c - p) * 100;
  }
}

/// Current window vs. the window of the same length right before it.
class PeriodTrend {
  const PeriodTrend({
    required this.days,
    required this.current,
    required this.previous,
    required this.currentCompletions,
    required this.previousCompletions,
    required this.habits,
  });

  final int days;
  final CompletionRate current;
  final CompletionRate previous;
  final int currentCompletions;
  final int previousCompletions;
  final List<HabitTrend> habits;

  /// Both windows have enough expected occurrences to compare honestly.
  bool get isComparable =>
      current.scheduled >= InsightsCalculator.minimumOccurrences &&
      previous.scheduled >= InsightsCalculator.minimumOccurrences;

  double? get deltaPoints {
    if (!isComparable) return null;
    return (current.value! - previous.value!) * 100;
  }

  /// The habit whose rate improved most (only comparable habits, > 0 change).
  HabitTrend? get mostImproved {
    HabitTrend? best;
    for (final h in habits) {
      if (h.current.scheduled < InsightsCalculator.minimumOccurrences ||
          h.previous.scheduled < InsightsCalculator.minimumOccurrences) {
        continue;
      }
      final d = h.deltaPoints!;
      if (d <= 0) continue;
      if (best == null || d > best.deltaPoints!) best = h;
    }
    return best;
  }
}

/// One point of the completion trend chart (a day, week or month bucket).
class TrendPoint {
  const TrendPoint({required this.from, required this.to, required this.completed, required this.scheduled});

  final LocalDate from;
  final LocalDate to;
  final int completed;
  final int scheduled;

  double? get rate => scheduled == 0 ? null : completed / scheduled;
}

/// Sort orders for the habit comparison.
enum ComparisonSort { rate, streak, name }

/// Everything the insights screen renders, computed from stored data.
class InsightsView {
  const InsightsView({
    required this.today,
    required this.habitCount,
    required this.routineCount,
    required this.historyDays,
    required this.week,
    required this.extended,
    required this.range,
    required this.trend,
    required this.trendPoints,
    required this.habitMeta,
    required this.routineMeta,
    required this.resets,
    required this.currentStreak,
    required this.longestStreak,
  });

  final LocalDate today;
  final int habitCount;
  final int routineCount;

  /// Days since the first habit or routine was created (inclusive of today).
  final int historyDays;

  /// Free 7-day snapshot.
  final InsightsSnapshot week;

  /// Daylight Plus snapshot over [range]; null for free users.
  final InsightsSnapshot? extended;
  final InsightsRange range;
  final PeriodTrend? trend;
  final List<TrendPoint> trendPoints;
  final Map<String, ItemMeta> habitMeta;
  final Map<String, ItemMeta> routineMeta;
  final ResetSummary resets;
  final StreakHighlight? currentStreak;
  final StreakHighlight? longestStreak;

  bool get hasAnything => habitCount > 0 || routineCount > 0;
  bool get hasEnoughHistory => historyDays >= kMinimumHistoryDays;

  /// Seven-day routine completion across all routines.
  CompletionRate get weekRoutineRate => week.routines.fold(CompletionRate.empty, (a, r) => a + r.rate);
}

/// Pure computations behind the insights screen (unit tested).
abstract final class InsightsLogic {
  static InsightsView build({
    required LocalDate today,
    required List<HabitHistory> habits,
    required List<RoutineHistory> routines,
    required List<DailyReset> resets,
    required Map<String, ItemMeta> habitMeta,
    required Map<String, ItemMeta> routineMeta,
    required bool premium,
    required InsightsRange range,
  }) {
    // Only items we can name are shown (deleted items have no history).
    final knownHabits = habits.where((h) => habitMeta.containsKey(h.habitId)).toList();
    final knownRoutines = routines.where((r) => routineMeta.containsKey(r.routineId)).toList();

    final week = InsightsCalculator.snapshot(
      habits: knownHabits,
      routines: knownRoutines,
      today: today,
      days: kFreeWindowDays,
    );

    InsightsSnapshot? extended;
    PeriodTrend? trend;
    var points = const <TrendPoint>[];
    if (premium) {
      extended = InsightsCalculator.snapshot(
        habits: knownHabits,
        routines: knownRoutines,
        today: today,
        days: range.days,
      );
      trend = periodTrend(habits: knownHabits, today: today, days: range.days);
      points = bucket(extended.activity, range);
    }

    LocalDate? earliest;
    for (final d in [...knownHabits.map((h) => h.createdOn), ...knownRoutines.map((r) => r.createdOn)]) {
      if (earliest == null || d < earliest) earliest = d;
    }
    final historyDays = earliest == null ? 0 : earliest.daysUntil(today) + 1;

    return InsightsView(
      today: today,
      habitCount: knownHabits.where((h) => !(habitMeta[h.habitId]!.archived)).length,
      routineCount: knownRoutines.length,
      historyDays: historyDays < 0 ? 0 : historyDays,
      week: week,
      extended: extended,
      range: range,
      trend: trend,
      trendPoints: points,
      habitMeta: habitMeta,
      routineMeta: routineMeta,
      resets: resetSummary(resets, today),
      currentStreak: _best(week.habits, (c) => c.streak.current),
      longestStreak: _best(week.habits, (c) => c.streak.longest),
    );
  }

  static StreakHighlight? _best(List<HabitConsistency> habits, int Function(HabitConsistency) value) {
    HabitConsistency? best;
    for (final c in habits) {
      final v = value(c);
      if (v <= 0) continue;
      if (best == null || v > value(best)) best = c;
    }
    if (best == null) return null;
    return StreakHighlight(habitId: best.habitId, count: value(best), unit: best.streak.unit);
  }

  static ResetSummary resetSummary(List<DailyReset> resets, LocalDate today) {
    final monday = today.startOfWeek();
    final week = resets.where((r) => r.localDate >= monday && r.localDate <= today).toList();
    LocalDate? last;
    for (final r in resets) {
      if (r.localDate > today) continue;
      if (last == null || r.localDate > last) last = r.localDate;
    }
    return ResetSummary(
      thisWeek: week.length,
      total: resets.length,
      averagePercentThisWeek: week.isEmpty
          ? null
          : (week.fold<int>(0, (a, r) => a + r.completionPercent) / week.length).round(),
      lastDate: last,
    );
  }

  /// Compares the last [days] days with the [days] days before them.
  static PeriodTrend periodTrend({required List<HabitHistory> habits, required LocalDate today, required int days}) {
    final curFrom = today.addDays(-(days - 1));
    final prevTo = curFrom.addDays(-1);
    final prevFrom = prevTo.addDays(-(days - 1));
    var current = CompletionRate.empty;
    var previous = CompletionRate.empty;
    var curCount = 0;
    var prevCount = 0;
    final perHabit = <HabitTrend>[];
    for (final h in habits) {
      CompletionRate rateFor(LocalDate from, LocalDate to) => CompletionRates.rate(
            versions: h.versions,
            createdOn: h.createdOn,
            completions: h.completions,
            from: from,
            to: to,
            today: today,
            archivedOn: h.archivedOn,
          );
      final c = rateFor(curFrom, today);
      final p = rateFor(prevFrom, prevTo);
      current += c;
      previous += p;
      curCount += h.completions.where((d) => d >= curFrom && d <= today).length;
      prevCount += h.completions.where((d) => d >= prevFrom && d <= prevTo).length;
      perHabit.add(HabitTrend(habitId: h.habitId, current: c, previous: p));
    }
    return PeriodTrend(
      days: days,
      current: current,
      previous: previous,
      currentCompletions: curCount,
      previousCompletions: prevCount,
      habits: perHabit,
    );
  }

  /// Groups daily activity into chart points: daily for 30 days, weekly
  /// buckets for 90 days, 30-day buckets for a year. Buckets end today.
  static List<TrendPoint> bucket(List<DayActivity> activity, InsightsRange range) {
    final size = switch (range) {
      InsightsRange.month => 1,
      InsightsRange.quarter => 7,
      InsightsRange.year => 30,
    };
    final points = <TrendPoint>[];
    // Walk backwards so the newest bucket is always complete up to today.
    var end = activity.length;
    while (end > 0) {
      final start = end - size < 0 ? 0 : end - size;
      final slice = activity.sublist(start, end);
      points.add(TrendPoint(
        from: slice.first.date,
        to: slice.last.date,
        completed: slice.fold(0, (a, d) => a + d.completed),
        scheduled: slice.fold(0, (a, d) => a + d.scheduled),
      ));
      end = start;
    }
    return points.reversed.toList();
  }

  /// Habit comparison rows sorted by [sort]. Habits with nothing expected in
  /// the window sort last (they have no rate).
  static List<HabitConsistency> sortComparison(
    List<HabitConsistency> rows,
    Map<String, ItemMeta> meta,
    ComparisonSort sort,
  ) {
    final list = rows.where((r) => meta.containsKey(r.habitId)).toList();
    String name(HabitConsistency c) => meta[c.habitId]!.name.toLowerCase();
    int byName(HabitConsistency a, HabitConsistency b) => name(a).compareTo(name(b));
    list.sort((a, b) {
      switch (sort) {
        case ComparisonSort.name:
          return byName(a, b);
        case ComparisonSort.streak:
          final s = b.streak.current.compareTo(a.streak.current);
          return s != 0 ? s : byName(a, b);
        case ComparisonSort.rate:
          final av = a.rate.value;
          final bv = b.rate.value;
          if (av == null && bv == null) return byName(a, b);
          if (av == null) return 1;
          if (bv == null) return -1;
          final r = bv.compareTo(av);
          if (r != 0) return r;
          final c = b.rate.completed.compareTo(a.rate.completed);
          return c != 0 ? c : byName(a, b);
      }
    });
    return list;
  }

  /// Rate in whole percent, or null.
  static int? percent(CompletionRate rate) => rate.value == null ? null : (rate.value! * 100).round();
}
