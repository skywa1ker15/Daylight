import 'completion_rates.dart';
import 'dates.dart';
import 'habit_history.dart';
import 'streak_calculator.dart';

/// One day's habit activity.
class DayActivity {
  const DayActivity({required this.date, required this.completed, required this.scheduled});

  final LocalDate date;

  /// Habits completed that were due that day.
  final int completed;

  /// Habits due that day (weekly-target habits count only when completed).
  final int scheduled;

  /// null when nothing was due.
  double? get rate => scheduled == 0 ? null : completed / scheduled;

  @override
  bool operator ==(Object other) =>
      other is DayActivity && other.date == date && other.completed == completed && other.scheduled == scheduled;

  @override
  int get hashCode => Object.hash(date, completed, scheduled);

  @override
  String toString() => 'DayActivity($date, $completed/$scheduled)';
}

class HabitConsistency {
  const HabitConsistency({required this.habitId, required this.rate, required this.streak});

  final String habitId;
  final CompletionRate rate;
  final HabitStreak streak;
}

class WeekdayConsistency {
  const WeekdayConsistency({required this.weekday, required this.rate});

  /// 1 = Monday … 7 = Sunday.
  final int weekday;
  final CompletionRate rate;
}

class RoutineConsistency {
  const RoutineConsistency({required this.routineId, required this.rate});

  final String routineId;
  final CompletionRate rate;
}

/// Aggregated insights for one window. Use [isSufficient] to decide between
/// charts and an "insufficient history" empty state.
class InsightsSnapshot {
  const InsightsSnapshot({
    required this.windowDays,
    required this.activity,
    required this.overall,
    required this.habits,
    required this.bestHabits,
    required this.weekdays,
    required this.routines,
    required this.totalCompletions,
    required this.bestCurrentStreak,
    required this.bestLongestStreak,
  });

  final int windowDays;
  final List<DayActivity> activity;
  final CompletionRate overall;
  final List<HabitConsistency> habits;
  final List<HabitConsistency> bestHabits;
  final List<WeekdayConsistency> weekdays;
  final List<RoutineConsistency> routines;
  final int totalCompletions;
  final int bestCurrentStreak;
  final int bestLongestStreak;

  /// Enough scheduled occurrences to show meaningful statistics.
  bool get isSufficient => overall.scheduled >= InsightsCalculator.minimumOccurrences;

  /// The single most consistent weekday (null when no data).
  WeekdayConsistency? get mostConsistentWeekday {
    WeekdayConsistency? best;
    for (final w in weekdays) {
      final v = w.rate.value;
      if (v == null || w.rate.scheduled < 2) continue;
      if (best == null || v > best.rate.value! || (v == best.rate.value! && w.rate.scheduled > best.rate.scheduled)) {
        best = w;
      }
    }
    return best;
  }
}

/// Insights over real stored history. Never fabricates numbers: values that
/// cannot be computed are null / empty.
abstract final class InsightsCalculator {
  /// Fewer scheduled occurrences than this is reported as insufficient.
  static const int minimumOccurrences = 3;

  /// Per-day activity for the inclusive range. Today's bar shows progress so
  /// far (due habits, including those still pending).
  static List<DayActivity> dailyActivity({
    required List<HabitHistory> habits,
    required LocalDate from,
    required LocalDate to,
  }) {
    return [
      for (final d in LocalDate.range(from, to)) _activityOn(habits, d),
    ];
  }

  /// Last 7 days ending today (7 bars).
  static List<DayActivity> weeklyActivity({required List<HabitHistory> habits, required LocalDate today}) =>
      dailyActivity(habits: habits, from: today.addDays(-6), to: today);

  /// Last [days] days ending today (30 / 90 / 365 points).
  static List<DayActivity> completionTrend({
    required List<HabitHistory> habits,
    required LocalDate today,
    int days = 30,
  }) =>
      dailyActivity(habits: habits, from: today.addDays(-(days - 1)), to: today);

  static DayActivity _activityOn(List<HabitHistory> habits, LocalDate d) {
    var completed = 0;
    var scheduled = 0;
    for (final h in habits) {
      if (!h.isActiveOn(d)) continue;
      final s = h.scheduleOn(d);
      final done = h.completions.contains(d);
      if (s.isWeekly) {
        if (done) {
          completed++;
          scheduled++;
        }
        continue;
      }
      if (!s.isScheduledOn(d)) continue;
      scheduled++;
      if (done) completed++;
    }
    return DayActivity(date: d, completed: completed, scheduled: scheduled);
  }

  static CompletionRate habitRate(HabitHistory h, {required LocalDate today, required int days}) =>
      CompletionRates.rate(
        versions: h.versions,
        createdOn: h.createdOn,
        completions: h.completions,
        from: today.addDays(-(days - 1)),
        to: today,
        today: today,
        archivedOn: h.archivedOn,
      );

  static HabitStreak habitStreak(HabitHistory h, {required LocalDate today}) => StreakCalculator.compute(
        versions: h.versions,
        createdOn: h.createdOn,
        completions: h.completions,
        today: today,
        archivedOn: h.archivedOn,
      );

  /// Consistency per habit over the window.
  static List<HabitConsistency> habitConsistency({
    required List<HabitHistory> habits,
    required LocalDate today,
    required int days,
  }) =>
      [
        for (final h in habits)
          HabitConsistency(
            habitId: h.habitId,
            rate: habitRate(h, today: today, days: days),
            streak: habitStreak(h, today: today),
          ),
      ];

  /// Habits ranked by completion rate (ties: more completions first). Habits
  /// with fewer than [minimumOccurrences] expected occurrences are excluded.
  static List<HabitConsistency> bestHabits({
    required List<HabitHistory> habits,
    required LocalDate today,
    required int days,
    int limit = 3,
  }) {
    final ranked = habitConsistency(habits: habits, today: today, days: days)
        .where((c) => c.rate.scheduled >= minimumOccurrences)
        .toList()
      ..sort((a, b) {
        final byRate = b.rate.value!.compareTo(a.rate.value!);
        if (byRate != 0) return byRate;
        return b.rate.completed.compareTo(a.rate.completed);
      });
    return ranked.take(limit).toList();
  }

  /// Completion rate by weekday for per-day schedules (weekly-target habits
  /// are flexible and excluded). Today counts only if completed.
  static List<WeekdayConsistency> weekdayConsistency({
    required List<HabitHistory> habits,
    required LocalDate today,
    required int days,
  }) {
    final completed = List<int>.filled(7, 0);
    final scheduled = List<int>.filled(7, 0);
    for (final d in LocalDate.range(today.addDays(-(days - 1)), today)) {
      for (final h in habits) {
        if (!h.isActiveOn(d)) continue;
        final s = h.scheduleOn(d);
        if (s.isWeekly || !s.isScheduledOn(d)) continue;
        final done = h.completions.contains(d);
        if (d == today && !done) continue;
        scheduled[d.weekday - 1]++;
        if (done) completed[d.weekday - 1]++;
      }
    }
    return [
      for (var i = 0; i < 7; i++)
        WeekdayConsistency(
          weekday: i + 1,
          rate: CompletionRate(completed: completed[i], scheduled: scheduled[i]),
        ),
    ];
  }

  /// Routine completion rate: days with a completed run / scheduled days.
  static List<RoutineConsistency> routineCompletionRates({
    required List<RoutineHistory> routines,
    required LocalDate today,
    required int days,
  }) {
    return [
      for (final r in routines)
        RoutineConsistency(
          routineId: r.routineId,
          rate: _routineRate(r, today, days),
        ),
    ];
  }

  static CompletionRate _routineRate(RoutineHistory r, LocalDate today, int days) {
    final from = LocalDate.max(today.addDays(-(days - 1)), r.createdOn);
    var last = today;
    if (r.archivedOn != null) last = LocalDate.min(last, r.archivedOn!.addDays(-1));
    var completed = 0;
    var scheduled = 0;
    for (final d in LocalDate.range(from, last)) {
      final done = r.completedDates.contains(d);
      if (r.schedule.isWeekly) {
        // Flexible routines: only count the days they were actually done.
        if (done) {
          completed++;
          scheduled++;
        }
        continue;
      }
      if (!r.schedule.isScheduledOn(d)) continue;
      if (d == today && !done) continue;
      scheduled++;
      if (done) completed++;
    }
    return CompletionRate(completed: completed, scheduled: scheduled);
  }

  /// Everything the insights screen needs for one window.
  static InsightsSnapshot snapshot({
    required List<HabitHistory> habits,
    required List<RoutineHistory> routines,
    required LocalDate today,
    required int days,
  }) {
    final consistency = habitConsistency(habits: habits, today: today, days: days);
    final overall = consistency.fold(CompletionRate.empty, (acc, c) => acc + c.rate);
    final from = today.addDays(-(days - 1));
    var total = 0;
    for (final h in habits) {
      total += h.completions.where((d) => d >= from && d <= today).length;
    }
    var bestCurrent = 0;
    var bestLongest = 0;
    for (final c in consistency) {
      if (c.streak.current > bestCurrent) bestCurrent = c.streak.current;
      if (c.streak.longest > bestLongest) bestLongest = c.streak.longest;
    }
    return InsightsSnapshot(
      windowDays: days,
      activity: completionTrend(habits: habits, today: today, days: days),
      overall: overall,
      habits: consistency,
      bestHabits: bestHabits(habits: habits, today: today, days: days),
      weekdays: weekdayConsistency(habits: habits, today: today, days: days),
      routines: routineCompletionRates(routines: routines, today: today, days: days),
      totalCompletions: total,
      bestCurrentStreak: bestCurrent,
      bestLongestStreak: bestLongest,
    );
  }
}
