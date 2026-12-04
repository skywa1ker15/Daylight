import 'dates.dart';
import 'schedule.dart';

/// Unit a streak is measured in.
enum StreakUnit { days, weeks }

/// Result of a streak computation.
class HabitStreak {
  const HabitStreak({required this.current, required this.longest, required this.unit});

  static const HabitStreak none = HabitStreak(current: 0, longest: 0, unit: StreakUnit.days);

  /// Consecutive scheduled days (or weeks) completed, ending at the most
  /// recent evaluated period. A pending today/current week does not break it.
  final int current;

  /// Best run ever achieved (in the same unit).
  final int longest;

  final StreakUnit unit;

  @override
  bool operator ==(Object other) =>
      other is HabitStreak && other.current == current && other.longest == longest && other.unit == unit;

  @override
  int get hashCode => Object.hash(current, longest, unit);

  @override
  String toString() => 'HabitStreak(current: $current, longest: $longest, ${unit.name})';
}

/// Streak rules (see ARCHITECTURE §6):
///
/// * Days before [createdOn] and after today are ignored (future completions
///   never count).
/// * Days/weekdays habits: days that are not scheduled are rest days and are
///   skipped. A missed scheduled day before today breaks the streak. Today
///   being incomplete does not break it. Completions on non-scheduled days are
///   ignored (they neither extend nor break a streak).
/// * Weekly-target habits count consecutive Monday-based **weeks** that met the
///   target. The current week counts once met and never breaks while in
///   progress. A partial first week (created mid-week) only requires as many
///   completions as there were days left in it.
/// * Each day is evaluated against the schedule version in effect that day.
///   Changing between a per-day schedule and a weekly-target schedule changes
///   the streak unit; runs are counted within stretches of the same unit, so
///   the current streak restarts at such a switch while changes within the
///   same unit (e.g. Mon/Wed/Fri → Tue/Thu) carry the streak over.
/// * An archived habit is evaluated up to its archive date (inclusive, treated
///   like a pending "today") so its streak is frozen, not broken.
/// * All dates are local calendar dates; DST and time-zone changes cannot
///   create or remove days.
abstract final class StreakCalculator {
  static HabitStreak compute({
    required List<ScheduleVersion> versions,
    required LocalDate createdOn,
    required Set<LocalDate> completions,
    required LocalDate today,
    LocalDate? archivedOn,
  }) {
    final timeline = ScheduleTimeline(
      versions.isEmpty
          ? [ScheduleVersion(effectiveFrom: createdOn, schedule: const HabitSchedule.daily())]
          : versions,
    );
    final end = (archivedOn != null && archivedOn < today) ? archivedOn : today;
    final endUnit = _unitOf(timeline.scheduleOn(end)!);
    if (createdOn > end) {
      return HabitStreak(current: 0, longest: 0, unit: endUnit);
    }

    // Split [createdOn, end] into maximal stretches with the same unit.
    final segments = <_Segment>[];
    var segStart = createdOn;
    var segUnit = _unitOf(timeline.scheduleOn(createdOn)!);
    for (var d = createdOn.addDays(1); d <= end; d = d.addDays(1)) {
      final u = _unitOf(timeline.scheduleOn(d)!);
      if (u != segUnit) {
        segments.add(_Segment(segStart, d.addDays(-1), segUnit));
        segStart = d;
        segUnit = u;
      }
    }
    segments.add(_Segment(segStart, end, segUnit));

    var longest = 0;
    var current = 0;
    for (var i = 0; i < segments.length; i++) {
      final seg = segments[i];
      if (seg.unit != endUnit) continue;
      final result = seg.unit == StreakUnit.days
          ? _daySegment(seg, timeline, completions, end)
          : _weekSegment(seg, timeline, completions, end);
      if (result.best > longest) longest = result.best;
      if (i == segments.length - 1) current = result.run;
    }
    return HabitStreak(current: current, longest: longest, unit: endUnit);
  }

  static StreakUnit _unitOf(HabitSchedule s) => s.isWeekly ? StreakUnit.weeks : StreakUnit.days;

  static _Run _daySegment(_Segment seg, ScheduleTimeline timeline, Set<LocalDate> done, LocalDate end) {
    var run = 0;
    var best = 0;
    for (var d = seg.start; d <= seg.end; d = d.addDays(1)) {
      if (!timeline.scheduleOn(d)!.isScheduledOn(d)) continue; // rest day
      if (done.contains(d)) {
        run++;
        if (run > best) best = run;
      } else if (d == end) {
        // Today (or archive day) still pending: does not break the streak.
      } else {
        run = 0;
      }
    }
    return _Run(run, best);
  }

  static _Run _weekSegment(_Segment seg, ScheduleTimeline timeline, Set<LocalDate> done, LocalDate end) {
    var run = 0;
    var best = 0;
    for (var weekStart = seg.start.startOfWeek(); weekStart <= seg.end; weekStart = weekStart.addDays(7)) {
      final weekEnd = weekStart.addDays(6);
      final from = LocalDate.max(weekStart, seg.start);
      final to = LocalDate.min(weekEnd, seg.end);
      // The portion ending at `end` is the week in progress: it counts once
      // the target is met and never breaks the streak while pending.
      final containsEnd = to == end;
      // Days available to complete the target in this portion of the week.
      final available = containsEnd ? from.daysUntil(weekEnd) + 1 : from.daysUntil(to) + 1;
      final target = timeline.scheduleOn(to)!.weeklyTarget;
      final required = target < available ? target : available;
      var count = 0;
      for (var d = from; d <= to; d = d.addDays(1)) {
        if (done.contains(d)) count++;
      }
      if (count >= required) {
        run++;
        if (run > best) best = run;
      } else if (containsEnd) {
        // Current week in progress: neither counts nor breaks.
      } else {
        run = 0;
      }
    }
    return _Run(run, best);
  }
}

class _Segment {
  const _Segment(this.start, this.end, this.unit);
  final LocalDate start;
  final LocalDate end;
  final StreakUnit unit;
}

class _Run {
  const _Run(this.run, this.best);
  final int run;
  final int best;
}
