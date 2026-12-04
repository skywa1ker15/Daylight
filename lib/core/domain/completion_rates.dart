import 'dates.dart';
import 'schedule.dart';

/// Completed vs. expected occurrences in a window.
class CompletionRate {
  const CompletionRate({required this.completed, required this.scheduled});

  static const CompletionRate empty = CompletionRate(completed: 0, scheduled: 0);

  final int completed;
  final int scheduled;

  /// `completed / scheduled`, or null when nothing was expected.
  double? get value => scheduled == 0 ? null : completed / scheduled;

  CompletionRate operator +(CompletionRate other) =>
      CompletionRate(completed: completed + other.completed, scheduled: scheduled + other.scheduled);

  @override
  bool operator ==(Object other) =>
      other is CompletionRate && other.completed == completed && other.scheduled == scheduled;

  @override
  int get hashCode => Object.hash(completed, scheduled);

  @override
  String toString() => 'CompletionRate($completed/$scheduled)';
}

/// Completion-rate rules (ARCHITECTURE §6):
///
/// rate = completed scheduled occurrences / scheduled occurrences in the
/// window. Today is counted only if it is already completed, so an unfinished
/// today never lowers the rate. Days before creation / from the archive date
/// on are excluded. Completions on non-scheduled days are ignored.
///
/// Weekly-target habits are evaluated per Monday-based week overlapping the
/// window: a past week expects `target` completions (capped by the days that
/// existed after creation); the current week only counts the progress made so
/// far (it can never lower the rate while in progress).
abstract final class CompletionRates {
  /// Rolling 7-day window ending today.
  static double? weekly({
    required List<ScheduleVersion> versions,
    required LocalDate createdOn,
    required Set<LocalDate> completions,
    required LocalDate today,
    LocalDate? archivedOn,
  }) =>
      rate(
        versions: versions,
        createdOn: createdOn,
        completions: completions,
        from: today.addDays(-6),
        to: today,
        today: today,
        archivedOn: archivedOn,
      ).value;

  /// Rolling 30-day window ending today.
  static double? monthly({
    required List<ScheduleVersion> versions,
    required LocalDate createdOn,
    required Set<LocalDate> completions,
    required LocalDate today,
    LocalDate? archivedOn,
  }) =>
      rate(
        versions: versions,
        createdOn: createdOn,
        completions: completions,
        from: today.addDays(-29),
        to: today,
        today: today,
        archivedOn: archivedOn,
      ).value;

  /// Completion counts for the inclusive window [from, to].
  static CompletionRate rate({
    required List<ScheduleVersion> versions,
    required LocalDate createdOn,
    required Set<LocalDate> completions,
    required LocalDate from,
    required LocalDate to,
    required LocalDate today,
    LocalDate? archivedOn,
  }) {
    final timeline = ScheduleTimeline(
      versions.isEmpty
          ? [ScheduleVersion(effectiveFrom: createdOn, schedule: const HabitSchedule.daily())]
          : versions,
    );
    // Last day the habit can be expected on.
    var last = LocalDate.min(to, today);
    if (archivedOn != null) last = LocalDate.min(last, archivedOn.addDays(-1));
    final first = LocalDate.max(from, createdOn);
    if (first > last) return CompletionRate.empty;

    var completed = 0;
    var scheduled = 0;
    final weeksSeen = <LocalDate>{};

    for (var d = first; d <= last; d = d.addDays(1)) {
      final schedule = timeline.scheduleOn(d)!;
      if (schedule.isWeekly) {
        final weekStart = d.startOfWeek();
        if (!weeksSeen.add(weekStart)) continue;
        final r = _weekRate(timeline, completions, weekStart, createdOn, today, archivedOn);
        completed += r.completed;
        scheduled += r.scheduled;
        continue;
      }
      if (!schedule.isScheduledOn(d)) continue;
      final done = completions.contains(d);
      if (d == today && !done) continue; // pending today
      scheduled++;
      if (done) completed++;
    }
    return CompletionRate(completed: completed, scheduled: scheduled);
  }

  static CompletionRate _weekRate(
    ScheduleTimeline timeline,
    Set<LocalDate> completions,
    LocalDate weekStart,
    LocalDate createdOn,
    LocalDate today,
    LocalDate? archivedOn,
  ) {
    final weekEnd = weekStart.addDays(6);
    final start = LocalDate.max(weekStart, createdOn);
    var stop = weekEnd;
    if (archivedOn != null) stop = LocalDate.min(stop, archivedOn.addDays(-1));
    final inProgress = today <= weekEnd && today >= weekStart;
    final countUntil = LocalDate.min(stop, today);
    // Only days of this week that are governed by a weekly schedule count.
    var weeklyDays = 0;
    var count = 0;
    HabitSchedule? lastWeekly;
    for (var d = start; d <= stop; d = d.addDays(1)) {
      final s = timeline.scheduleOn(d)!;
      if (!s.isWeekly) continue;
      weeklyDays++;
      lastWeekly = s;
      if (d <= countUntil && completions.contains(d)) count++;
    }
    if (lastWeekly == null || weeklyDays == 0) return CompletionRate.empty;
    final target = lastWeekly.weeklyTarget < weeklyDays ? lastWeekly.weeklyTarget : weeklyDays;
    final achieved = count < target ? count : target;
    if (inProgress) {
      // In-progress week: only progress made so far.
      return CompletionRate(completed: achieved, scheduled: achieved);
    }
    return CompletionRate(completed: achieved, scheduled: target);
  }
}
