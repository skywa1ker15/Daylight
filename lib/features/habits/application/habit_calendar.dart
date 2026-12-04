import 'package:daylight/core/domain/dates.dart';
import 'package:daylight/core/domain/schedule.dart';
import 'package:daylight/core/domain/streak_calculator.dart';
import 'package:daylight/shared/repositories/habit_repository.dart';

/// How a single day looks in the habit calendar.
enum HabitDayState {
  /// Completed on this day.
  completed,

  /// A scheduled day in the past that was not completed.
  missed,

  /// Not a scheduled day (specific-weekday habits).
  rest,

  /// A past day of a weekly-goal habit that wasn't used (not a miss: any
  /// day of the week can count towards the goal).
  open,

  /// Today, not completed yet.
  today,

  /// After today.
  future,

  /// Before the habit existed, or after it was archived.
  inactive,
}

/// How many days back (including today) a completion may be changed.
const int kHabitEditableDays = 7;

abstract final class HabitCalendar {
  /// State of [date] for the habit described by [stats], relative to [today].
  static HabitDayState stateOf(HabitStats stats, LocalDate date, LocalDate today) {
    final archivedOn = stats.habit.archivedOn;
    final done = stats.completedDates.contains(date);
    if (date > today) return HabitDayState.future;
    if (date < stats.createdOn) return done ? HabitDayState.completed : HabitDayState.inactive;
    if (archivedOn != null && date > archivedOn) return done ? HabitDayState.completed : HabitDayState.inactive;
    if (done) return HabitDayState.completed;
    final timeline = ScheduleTimeline(stats.versions);
    final schedule = timeline.scheduleOn(date) ?? stats.habit.schedule;
    if (!schedule.isScheduledOn(date)) return HabitDayState.rest;
    if (date == today) return HabitDayState.today;
    if (schedule.isWeekly) return HabitDayState.open;
    return HabitDayState.missed;
  }

  /// Whether the completion on [date] may still be changed: within the last
  /// [kHabitEditableDays] days (today included), not before creation, and
  /// only while the habit is active.
  static bool canEdit(HabitStats stats, LocalDate date, LocalDate today) =>
      !stats.habit.isArchived &&
      date <= today &&
      date >= today.addDays(-(kHabitEditableDays - 1)) &&
      date >= stats.createdOn;

  /// Days shown for [month] (any date inside it), Monday-first, padded with
  /// nulls so the grid starts on Monday and fills complete weeks.
  static List<LocalDate?> monthGrid(LocalDate month) {
    final first = month.startOfMonth();
    final next = first.month == 12 ? LocalDate(first.year + 1, 1, 1) : LocalDate(first.year, first.month + 1, 1);
    final days = first.daysUntil(next);
    final leading = first.weekday - 1;
    final cells = <LocalDate?>[
      for (var i = 0; i < leading; i++) null,
      for (var i = 0; i < days; i++) first.addDays(i),
    ];
    while (cells.length % 7 != 0) {
      cells.add(null);
    }
    return cells;
  }

  /// First day of the month before / after [month].
  static LocalDate shiftMonth(LocalDate month, int delta) {
    final index = month.year * 12 + (month.month - 1) + delta;
    return LocalDate(index ~/ 12, index % 12 + 1, 1);
  }

  /// Whether the two dates are in the same calendar month.
  static bool sameMonth(LocalDate a, LocalDate b) => a.year == b.year && a.month == b.month;

  /// Which legend entries are relevant for [schedule] history.
  static List<HabitDayState> legendFor(HabitStats stats) {
    final hasRest = stats.versions.any((v) => v.schedule.type == ScheduleType.weekdays);
    final hasWeekly = stats.versions.any((v) => v.schedule.isWeekly);
    final hasStrict = stats.versions.any((v) => !v.schedule.isWeekly);
    return [
      HabitDayState.completed,
      if (hasStrict) HabitDayState.missed,
      if (hasRest) HabitDayState.rest,
      if (hasWeekly) HabitDayState.open,
      HabitDayState.future,
      HabitDayState.inactive,
    ];
  }

  static String legendLabel(HabitDayState state) => switch (state) {
        HabitDayState.completed => 'Completed',
        HabitDayState.missed => 'Missed',
        HabitDayState.rest => 'Rest day',
        HabitDayState.open => 'Not done',
        HabitDayState.today => 'Today',
        HabitDayState.future => 'Upcoming',
        HabitDayState.inactive => 'Not tracked',
      };
}

/// Readable text for streaks and dates (locale independent, English).
abstract final class HabitText {
  static const List<String> months = [
    'January', 'February', 'March', 'April', 'May', 'June', //
    'July', 'August', 'September', 'October', 'November', 'December',
  ];
  static const List<String> weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

  /// Singular unit word for [StreakBadge].
  static String unitWord(StreakUnit unit) => unit == StreakUnit.weeks ? 'week' : 'day';

  static String streakCount(int count, StreakUnit unit) {
    final word = unitWord(unit);
    return '$count ${count == 1 ? word : '${word}s'}';
  }

  /// "March 2026".
  static String monthTitle(LocalDate month) => '${months[month.month - 1]} ${month.year}';

  /// "Wednesday, 11 March 2026".
  static String longDate(LocalDate d) => '${weekdays[d.weekday - 1]}, ${d.day} ${months[d.month - 1]} ${d.year}';

  /// "Today", "Yesterday" or "Wed, 11 Mar".
  static String relativeDate(LocalDate d, LocalDate today) {
    if (d == today) return 'Today';
    if (d == today.addDays(-1)) return 'Yesterday';
    final year = d.year == today.year ? '' : ' ${d.year}';
    return '${weekdays[d.weekday - 1].substring(0, 3)}, ${d.day} ${months[d.month - 1].substring(0, 3)}$year';
  }

  /// Explains what the rolling rate measures for [schedule].
  static String rateExplanation(HabitSchedule schedule, {required int days}) => schedule.isWeekly
      ? 'Progress toward your weekly goal over the last $days days.'
      : 'Scheduled days completed in the last $days days.';
}
