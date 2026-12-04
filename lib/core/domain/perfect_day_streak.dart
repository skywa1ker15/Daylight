import 'dates.dart';
import 'habit_history.dart';

class PerfectDayStats {
  const PerfectDayStats({required this.current, required this.longest});

  static const PerfectDayStats none = PerfectDayStats(current: 0, longest: 0);

  final int current;
  final int longest;

  @override
  bool operator ==(Object other) =>
      other is PerfectDayStats && other.current == current && other.longest == longest;

  @override
  int get hashCode => Object.hash(current, longest);

  @override
  String toString() => 'PerfectDayStats(current: $current, longest: $longest)';
}

/// Consecutive days on which every habit scheduled that day was completed.
///
/// * A habit is considered on a day only if it existed (created on/before) and
///   was not archived yet. Deleted habits must not be passed in.
/// * Weekly-target habits are flexible and never make a day imperfect.
/// * Days with nothing scheduled are skipped (neither extend nor break).
/// * Today being incomplete does not break the streak.
abstract final class PerfectDayStreak {
  static PerfectDayStats compute({required List<HabitHistory> habits, required LocalDate today}) {
    if (habits.isEmpty) return PerfectDayStats.none;
    var start = habits.first.createdOn;
    for (final h in habits) {
      if (h.createdOn < start) start = h.createdOn;
    }
    var run = 0;
    var best = 0;
    for (var d = start; d <= today; d = d.addDays(1)) {
      var anyRequired = false;
      var allDone = true;
      for (final h in habits) {
        if (!h.isActiveOn(d)) continue;
        final schedule = h.scheduleOn(d);
        if (schedule.isWeekly || !schedule.isScheduledOn(d)) continue;
        anyRequired = true;
        if (!h.completions.contains(d)) {
          allDone = false;
          break;
        }
      }
      if (!anyRequired) continue;
      if (allDone) {
        run++;
        if (run > best) best = run;
      } else if (d != today) {
        run = 0;
      }
    }
    return PerfectDayStats(current: run, longest: best);
  }
}
