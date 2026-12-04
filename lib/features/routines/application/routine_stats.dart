import '../../../core/domain/completion_rates.dart';
import '../../../core/domain/dates.dart';
import '../../../core/domain/schedule.dart';
import '../../../core/utilities/formatting.dart';
import '../../../shared/models/routine.dart';

/// How a routine stands today, as shown on its card.
enum RoutineTodayState { done, inProgress, notStarted, notToday }

RoutineTodayState todayStateOf(RoutineDayStatus s) {
  if (s.isCompletedToday) return RoutineTodayState.done;
  if (s.activeRun != null) return RoutineTodayState.inProgress;
  if (s.isDue) return RoutineTodayState.notStarted;
  return RoutineTodayState.notToday;
}

const List<String> kWeekdayShort = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const List<String> kWeekdayInitial = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

/// "Daily", "Weekdays", "Weekends", or "Mon, Wed, Fri".
String scheduleLabel(HabitSchedule s) {
  if (s.type != ScheduleType.weekdays) return 'Daily';
  final days = s.weekdays.toList()..sort();
  if (days.length == 7) return 'Daily';
  if (days.length == 5 && days.every((d) => d <= 5)) return 'Weekdays';
  if (days.length == 2 && days.contains(6) && days.contains(7)) return 'Weekends';
  return days.map((d) => kWeekdayShort[d - 1]).join(', ');
}

/// "Under a minute", "12 min", "1 h 5 min".
String formatTimeTaken(Duration d) {
  if (d.inSeconds < 60) return 'Under a minute';
  return Formatting.durationMinutes(d.inMinutes);
}

/// Countdown text `m:ss`.
String formatCountdown(int seconds) {
  final s = seconds < 0 ? 0 : seconds;
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

/// Sum of step durations (null when no step has one).
int? totalMinutes(Iterable<RoutineStep> steps) {
  final withDuration = steps.where((s) => s.durationMinutes != null);
  if (withDuration.isEmpty) return null;
  return withDuration.fold<int>(0, (sum, s) => sum + s.durationMinutes!);
}

/// Detail statistics computed from a routine's real runs.
class RoutineStats {
  const RoutineStats({
    required this.completedRuns,
    required this.rate30,
    required this.lastCompleted,
    required this.averageDuration,
  });

  /// Number of completed runs ever.
  final int completedRuns;

  /// Share of scheduled days completed in the last 30 days; null when there
  /// were no scheduled days to measure yet.
  final CompletionRate rate30;
  final LocalDate? lastCompleted;

  /// Average time taken by completed runs (null when none).
  final Duration? averageDuration;

  static RoutineStats compute({required Routine routine, required List<RoutineRun> runs, required LocalDate today}) {
    final completed = runs.where((r) => r.isCompleted).toList();
    final dates = completed.map((r) => r.localDate).toSet();
    final rate = CompletionRates.rate(
      versions: [ScheduleVersion(effectiveFrom: routine.createdOn, schedule: routine.schedule)],
      createdOn: routine.createdOn,
      completions: dates,
      from: today.addDays(-29),
      to: today,
      today: today,
    );
    LocalDate? last;
    for (final d in dates) {
      if (last == null || d > last) last = d;
    }
    final durations = [
      for (final r in completed)
        if (r.completedAt != null && !r.completedAt!.isBefore(r.startedAt)) r.completedAt!.difference(r.startedAt),
    ];
    final avg = durations.isEmpty
        ? null
        : Duration(microseconds: durations.fold<int>(0, (s, d) => s + d.inMicroseconds) ~/ durations.length);
    return RoutineStats(completedRuns: completed.length, rate30: rate, lastCompleted: last, averageDuration: avg);
  }
}

/// Index of the first step not in [done], searching forward from [from] and
/// wrapping around. Returns null when every step is done.
int? nextUndoneIndex(List<RoutineStep> steps, Set<String> done, {int from = 0}) {
  if (steps.isEmpty) return null;
  for (var i = 0; i < steps.length; i++) {
    final idx = (from + i) % steps.length;
    if (!done.contains(steps[idx].id)) return idx;
  }
  return null;
}

/// "Today", "Yesterday" or "Mon 9 Mar".
String relativeDayLabel(LocalDate date, LocalDate today) {
  if (date == today) return 'Today';
  if (date == today.addDays(-1)) return 'Yesterday';
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final base = '${kWeekdayShort[date.weekday - 1]} ${date.day} ${months[date.month - 1]}';
  return date.year == today.year ? base : '$base ${date.year}';
}
