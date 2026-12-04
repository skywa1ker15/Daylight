import 'dates.dart';
import 'schedule.dart';

/// Everything the pure engines need to know about one habit's history.
///
/// Build it from repository data; the engines never touch the database.
class HabitHistory {
  HabitHistory({
    required this.habitId,
    required List<ScheduleVersion> versions,
    required this.createdOn,
    required Set<LocalDate> completions,
    this.archivedOn,
  })  : timeline = ScheduleTimeline(versions),
        completions = Set.unmodifiable(completions);

  final String habitId;
  final ScheduleTimeline timeline;

  /// Local date the habit was created. Earlier days are ignored.
  final LocalDate createdOn;

  /// Local date the habit was archived, if archived. The habit is not
  /// expected on this day or later.
  final LocalDate? archivedOn;

  /// Local dates on which the habit was completed (tombstones excluded).
  final Set<LocalDate> completions;

  List<ScheduleVersion> get versions => timeline.versions;

  /// Whether the habit existed and was active on [date].
  bool isActiveOn(LocalDate date) =>
      date >= createdOn && (archivedOn == null || date < archivedOn!);

  HabitSchedule scheduleOn(LocalDate date) =>
      timeline.scheduleOn(date) ?? const HabitSchedule.daily();
}

/// A routine's history for completion-rate insights.
class RoutineHistory {
  RoutineHistory({
    required this.routineId,
    required this.schedule,
    required this.createdOn,
    required Set<LocalDate> completedDates,
    this.archivedOn,
  }) : completedDates = Set.unmodifiable(completedDates);

  final String routineId;
  final HabitSchedule schedule;
  final LocalDate createdOn;
  final LocalDate? archivedOn;

  /// Days with at least one fully completed run.
  final Set<LocalDate> completedDates;
}
