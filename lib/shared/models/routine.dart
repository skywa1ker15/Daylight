import '../../core/domain/dates.dart';
import '../../core/domain/routine_templates.dart';
import '../../core/domain/schedule.dart';
import 'copy_sentinel.dart';

export '../../core/domain/routine_templates.dart' show RoutineTimeOfDay;

class Routine {
  const Routine({
    required this.id,
    required this.userId,
    required this.name,
    required this.icon,
    required this.color,
    required this.timeOfDay,
    required this.schedule,
    required this.createdAt,
    required this.updatedAt,
    this.description,
    this.templateKey,
    this.reminderMinutes,
    this.sortOrder = 0,
    this.archivedAt,
  });

  final String id;
  final String userId;
  final String name;
  final String? description;
  final String icon;
  final int color;

  /// `morning` | `evening` | `study` | `workout` when created from a template.
  final String? templateKey;
  final RoutineTimeOfDay timeOfDay;

  /// Daily or specific weekdays (weekly-target = flexible, any day).
  final HabitSchedule schedule;
  final int? reminderMinutes;
  final int sortOrder;
  final DateTime createdAt;
  final DateTime? archivedAt;
  final DateTime updatedAt;

  /// Custom routines count towards the free-plan limit; template routines don't.
  bool get isCustom => templateKey == null;
  bool get isArchived => archivedAt != null;
  LocalDate get createdOn => LocalDate.fromDateTime(createdAt.toLocal());

  Routine copyWith({
    String? name,
    Object? description = unset,
    String? icon,
    int? color,
    RoutineTimeOfDay? timeOfDay,
    HabitSchedule? schedule,
    Object? reminderMinutes = unset,
    int? sortOrder,
    Object? archivedAt = unset,
    DateTime? updatedAt,
  }) =>
      Routine(
        id: id,
        userId: userId,
        name: name ?? this.name,
        description: pick(description, this.description),
        icon: icon ?? this.icon,
        color: color ?? this.color,
        templateKey: templateKey,
        timeOfDay: timeOfDay ?? this.timeOfDay,
        schedule: schedule ?? this.schedule,
        reminderMinutes: pick(reminderMinutes, this.reminderMinutes),
        sortOrder: sortOrder ?? this.sortOrder,
        createdAt: createdAt,
        archivedAt: pick(archivedAt, this.archivedAt),
        updatedAt: updatedAt ?? this.updatedAt,
      );

  @override
  String toString() => 'Routine($id, $name)';
}

class RoutineStep {
  const RoutineStep({
    required this.id,
    required this.routineId,
    required this.title,
    required this.position,
    this.description,
    this.durationMinutes,
  });

  final String id;
  final String routineId;
  final String title;
  final String? description;

  /// 0-based order within the routine.
  final int position;
  final int? durationMinutes;

  RoutineStep copyWith({
    String? title,
    Object? description = unset,
    int? position,
    Object? durationMinutes = unset,
  }) =>
      RoutineStep(
        id: id,
        routineId: routineId,
        title: title ?? this.title,
        description: pick(description, this.description),
        position: position ?? this.position,
        durationMinutes: pick(durationMinutes, this.durationMinutes),
      );

  @override
  bool operator ==(Object other) =>
      other is RoutineStep &&
      other.id == id &&
      other.title == title &&
      other.description == description &&
      other.position == position &&
      other.durationMinutes == durationMinutes;

  @override
  int get hashCode => Object.hash(id, title, description, position, durationMinutes);

  @override
  String toString() => 'RoutineStep($position: $title)';
}

/// Input for a new step.
class RoutineStepDraft {
  const RoutineStepDraft({required this.title, this.description, this.durationMinutes});

  final String title;
  final String? description;
  final int? durationMinutes;
}

/// Input for creating a routine.
class RoutineDraft {
  const RoutineDraft({
    required this.name,
    required this.icon,
    required this.color,
    this.description,
    this.timeOfDay = RoutineTimeOfDay.anytime,
    this.schedule = const HabitSchedule.daily(),
    this.reminderMinutes,
    this.steps = const [],
  });

  final String name;
  final String? description;
  final String icon;
  final int color;
  final RoutineTimeOfDay timeOfDay;
  final HabitSchedule schedule;
  final int? reminderMinutes;
  final List<RoutineStepDraft> steps;
}

enum RoutineRunStatus {
  inProgress,
  completed,
  exited;

  static RoutineRunStatus fromName(String? name) =>
      RoutineRunStatus.values.firstWhere((s) => s.name == name, orElse: () => RoutineRunStatus.exited);
}

/// One execution of a routine on a local date (table `routine_completions`).
class RoutineRun {
  const RoutineRun({
    required this.id,
    required this.routineId,
    required this.userId,
    required this.localDate,
    required this.startedAt,
    required this.completedStepIds,
    required this.totalSteps,
    required this.status,
    this.completedAt,
  });

  final String id;
  final String routineId;
  final String userId;
  final LocalDate localDate;
  final DateTime startedAt;
  final DateTime? completedAt;
  final List<String> completedStepIds;
  final int totalSteps;
  final RoutineRunStatus status;

  bool get isInProgress => status == RoutineRunStatus.inProgress;
  bool get isCompleted => status == RoutineRunStatus.completed;

  /// 0..1 share of steps done.
  double get progress => totalSteps == 0 ? 0 : (completedStepIds.length / totalSteps).clamp(0.0, 1.0);

  bool isStepDone(String stepId) => completedStepIds.contains(stepId);

  RoutineRun copyWith({
    Object? completedAt = unset,
    List<String>? completedStepIds,
    int? totalSteps,
    RoutineRunStatus? status,
  }) =>
      RoutineRun(
        id: id,
        routineId: routineId,
        userId: userId,
        localDate: localDate,
        startedAt: startedAt,
        completedAt: pick(completedAt, this.completedAt),
        completedStepIds: completedStepIds ?? this.completedStepIds,
        totalSteps: totalSteps ?? this.totalSteps,
        status: status ?? this.status,
      );

  @override
  String toString() => 'RoutineRun($id, ${status.name}, ${completedStepIds.length}/$totalSteps)';
}

/// Name used by the data model in the product spec.
typedef RoutineCompletion = RoutineRun;

/// A routine with its state for one day.
class RoutineDayStatus {
  const RoutineDayStatus({
    required this.routine,
    required this.date,
    required this.stepCount,
    required this.isDue,
    required this.isCompletedToday,
    this.activeRun,
  });

  final Routine routine;
  final LocalDate date;
  final int stepCount;
  final bool isDue;

  /// At least one run completed on [date].
  final bool isCompletedToday;

  /// The in-progress run for [date], if any (resume target).
  final RoutineRun? activeRun;
}
