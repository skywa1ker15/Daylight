import 'dates.dart';
import 'schedule.dart';

/// Today's progress across habits, tasks and routines. Always computed from
/// stored data — never hard-coded.
class DailyProgress {
  const DailyProgress({
    required this.habitsDue,
    required this.habitsCompleted,
    required this.tasksTotal,
    required this.tasksCompleted,
    required this.routinesDue,
    required this.routinesCompleted,
  });

  static const DailyProgress empty = DailyProgress(
    habitsDue: 0,
    habitsCompleted: 0,
    tasksTotal: 0,
    tasksCompleted: 0,
    routinesDue: 0,
    routinesCompleted: 0,
  );

  final int habitsDue;
  final int habitsCompleted;
  final int tasksTotal;
  final int tasksCompleted;
  final int routinesDue;
  final int routinesCompleted;

  int get total => habitsDue + tasksTotal + routinesDue;
  int get completed => habitsCompleted + tasksCompleted + routinesCompleted;
  int get remaining => total - completed;

  /// 0..1; 0 when there is nothing to do.
  double get fraction => total == 0 ? 0 : completed / total;

  /// Whole percentage 0..100.
  int get percent => (fraction * 100).round();

  bool get isEmpty => total == 0;
  bool get isComplete => total > 0 && completed >= total;

  /// Counts only items that are due: a completed habit/routine that is not in
  /// the due set is ignored, so progress can never exceed 100%.
  static DailyProgress compute({
    required Iterable<String> habitsDueToday,
    required Iterable<String> completedHabitIdsToday,
    required int tasksTotal,
    required int tasksCompleted,
    required Iterable<String> routinesDueToday,
    required Iterable<String> completedRoutineIdsToday,
  }) {
    final habitsDue = habitsDueToday.toSet();
    final routinesDue = routinesDueToday.toSet();
    return DailyProgress(
      habitsDue: habitsDue.length,
      habitsCompleted: completedHabitIdsToday.toSet().where(habitsDue.contains).length,
      tasksTotal: tasksTotal,
      tasksCompleted: tasksCompleted.clamp(0, tasksTotal),
      routinesDue: routinesDue.length,
      routinesCompleted: completedRoutineIdsToday.toSet().where(routinesDue.contains).length,
    );
  }

  /// Whether a habit with [schedule] is due on [date].
  ///
  /// Weekly-target habits are due while the week's target is unmet, or if
  /// they were completed on [date] (so finishing the target today still shows
  /// as done rather than disappearing).
  static bool isHabitDue({
    required HabitSchedule schedule,
    required LocalDate date,
    required int completionsThisWeekBeforeDate,
    required bool completedOnDate,
  }) {
    if (schedule.isWeekly) {
      return completedOnDate || completionsThisWeekBeforeDate < schedule.weeklyTarget;
    }
    return schedule.isScheduledOn(date);
  }

  @override
  bool operator ==(Object other) =>
      other is DailyProgress &&
      other.habitsDue == habitsDue &&
      other.habitsCompleted == habitsCompleted &&
      other.tasksTotal == tasksTotal &&
      other.tasksCompleted == tasksCompleted &&
      other.routinesDue == routinesDue &&
      other.routinesCompleted == routinesCompleted;

  @override
  int get hashCode =>
      Object.hash(habitsDue, habitsCompleted, tasksTotal, tasksCompleted, routinesDue, routinesCompleted);

  @override
  String toString() => 'DailyProgress($completed/$total)';
}
