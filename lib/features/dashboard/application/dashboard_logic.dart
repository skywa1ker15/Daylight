import '../../../core/domain/daily_progress.dart';
import '../../../core/domain/dates.dart';
import '../../../core/utilities/formatting.dart';
import '../../../shared/models/models.dart';

/// Pure presentation logic for the Today dashboard (unit tested).
abstract final class DashboardText {
  static const List<String> _weekdays = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  static const List<String> _months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  /// `Thursday, 4 December`.
  static String longDate(LocalDate date) => '${_weekdays[date.weekday - 1]}, ${date.day} ${_months[date.month - 1]}';

  /// Time-of-day greeting, personalised with the first word of [displayName].
  static String greeting(DateTime now, String? displayName) {
    final base = Formatting.greetingForHour(now.hour);
    final name = firstName(displayName);
    return name == null ? base : '$base, $name';
  }

  static String? firstName(String? displayName) {
    final trimmed = displayName?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    return trimmed.split(RegExp(r'\s+')).first;
  }

  /// Short headline for the progress hero, derived from real counts.
  static String progressHeadline(DailyProgress p) {
    if (p.isEmpty) return 'A calm day';
    if (p.isComplete) return 'All done for today';
    if (p.completed == 0) return 'Ready when you are';
    return '${p.completed} of ${p.total} done';
  }

  static String progressCaption(DailyProgress p) {
    if (p.isEmpty) return 'Nothing is scheduled. Add a task if you\'d like a focus.';
    if (p.isComplete) return 'Everything you planned is complete. Enjoy the rest of your day.';
    if (p.completed == 0) return 'Start with the easiest thing on your list.';
    return '${Formatting.plural(p.remaining, 'item')} left. Keep the rhythm going.';
  }

  /// Subtitle for a habit row: weekly target progress, streak or schedule.
  static String habitSubtitle(HabitDayStatus s) {
    final schedule = s.habit.schedule;
    if (schedule.isWeekly) return '${s.completionsThisWeek}/${schedule.weeklyTarget} this week';
    if (s.streak.current > 0) return '${s.streak.current}-day streak';
    return schedule.label;
  }

  static String routineSubtitle(RoutineDayStatus s) {
    final run = s.activeRun;
    if (s.isCompletedToday) return 'Completed today';
    if (run != null) {
      return 'In progress · ${run.completedStepIds.length}/${run.totalSteps} steps';
    }
    final steps = s.stepCount == 0 ? 'No steps yet' : Formatting.plural(s.stepCount, 'step');
    return '${s.routine.timeOfDay.label} · $steps';
  }
}

/// Parts of the day used to order routines.
enum DayPart { morning, afternoon, evening }

DayPart dayPartFor(DateTime now) {
  if (now.hour < 12) return DayPart.morning;
  if (now.hour < 17) return DayPart.afternoon;
  return DayPart.evening;
}

/// Whether [now] is at or after the user's preferred evening time.
bool isEveningFor(DateTime now, int eveningMinutes) => now.hour * 60 + now.minute >= eveningMinutes;

/// Today's due routines in the order the user should meet them:
/// in-progress runs first, then the current part of the day, then
/// "anytime", then later parts of the day, then earlier (still doable) ones;
/// routines already completed today go last.
List<RoutineDayStatus> orderRoutinesForToday(List<RoutineDayStatus> statuses, DateTime now) {
  final current = dayPartFor(now).index;
  int rank(RoutineDayStatus s) {
    if (s.isCompletedToday) return 100;
    if (s.activeRun != null) return 0;
    final t = s.routine.timeOfDay;
    if (t == RoutineTimeOfDay.anytime) return 2;
    final part = switch (t) {
      RoutineTimeOfDay.morning => 0,
      RoutineTimeOfDay.afternoon => 1,
      _ => 2,
    };
    if (part == current) return 1;
    if (part > current) return 3 + part;
    return 10 + part;
  }

  final due = statuses.where((s) => s.isDue).toList();
  final indexed = [for (var i = 0; i < due.length; i++) (i, due[i])];
  indexed.sort((a, b) {
    final byRank = rank(a.$2).compareTo(rank(b.$2));
    return byRank != 0 ? byRank : a.$1.compareTo(b.$1);
  });
  return [for (final e in indexed) e.$2];
}
