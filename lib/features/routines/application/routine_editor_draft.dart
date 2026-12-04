import '../../../core/domain/schedule.dart';
import '../../../core/utilities/validation.dart';
import '../../../core/widgets/habit_icons.dart';
import '../../../shared/models/routine.dart';

/// One step while it is being edited. [id] is null for steps that are not
/// saved yet; [localKey] is stable for list keys and reordering.
class EditableStep {
  EditableStep({
    required this.localKey,
    required this.title,
    this.id,
    this.description,
    this.durationMinutes,
  });

  factory EditableStep.fromStep(RoutineStep s) => EditableStep(
        localKey: 'step-${s.id}',
        id: s.id,
        title: s.title,
        description: s.description,
        durationMinutes: s.durationMinutes,
      );

  final String localKey;
  final String? id;
  final String title;
  final String? description;
  final int? durationMinutes;

  EditableStep copyWith({String? title, String? description, int? durationMinutes, bool clearDuration = false}) =>
      EditableStep(
        localKey: localKey,
        id: id,
        title: title ?? this.title,
        description: description ?? this.description,
        durationMinutes: clearDuration ? null : (durationMinutes ?? this.durationMinutes),
      );

  RoutineStepDraft toDraft() =>
      RoutineStepDraft(title: title, description: description, durationMinutes: durationMinutes);

  /// Whether the saved [step] differs from this edit.
  bool differsFrom(RoutineStep step) =>
      step.title != title.trim() ||
      (step.description ?? '') != (description?.trim() ?? '') ||
      step.durationMinutes != durationMinutes;
}

/// Field errors found before saving.
class EditorErrors {
  const EditorErrors({this.name, this.steps, this.schedule});

  final String? name;
  final String? steps;
  final String? schedule;

  bool get isEmpty => name == null && steps == null && schedule == null;
}

/// Full editable state of a routine (new or existing).
class RoutineEditorDraft {
  RoutineEditorDraft({
    this.routineId,
    this.name = '',
    this.description = '',
    this.icon = HabitIcons.defaultKey,
    this.color = HabitIcons.defaultColor,
    this.timeOfDay = RoutineTimeOfDay.morning,
    this.scheduleType = ScheduleType.daily,
    Set<int>? weekdays,
    this.reminderMinutes,
    List<EditableStep>? steps,
  })  : weekdays = weekdays ?? {1, 2, 3, 4, 5},
        steps = steps ?? [];

  factory RoutineEditorDraft.fromRoutine(Routine r, List<RoutineStep> steps) => RoutineEditorDraft(
        routineId: r.id,
        name: r.name,
        description: r.description ?? '',
        icon: r.icon,
        color: r.color,
        timeOfDay: r.timeOfDay,
        scheduleType: r.schedule.type == ScheduleType.weekdays ? ScheduleType.weekdays : ScheduleType.daily,
        weekdays: r.schedule.type == ScheduleType.weekdays ? {...r.schedule.weekdays} : {1, 2, 3, 4, 5},
        reminderMinutes: r.reminderMinutes,
        steps: [for (final s in steps) EditableStep.fromStep(s)],
      );

  final String? routineId;
  String name;
  String description;
  String icon;
  int color;
  RoutineTimeOfDay timeOfDay;

  /// Only [ScheduleType.daily] or [ScheduleType.weekdays] for routines.
  ScheduleType scheduleType;
  Set<int> weekdays;
  int? reminderMinutes;
  List<EditableStep> steps;

  bool get isNew => routineId == null;

  HabitSchedule get schedule =>
      scheduleType == ScheduleType.weekdays ? HabitSchedule.weekdays(weekdays) : const HabitSchedule.daily();

  /// Friendly checks mirrored from the repository so the form can show them
  /// inline; the repository validates again on save.
  EditorErrors validate() {
    final trimmed = name.trim();
    String? nameError;
    if (trimmed.isEmpty) {
      nameError = 'Give your routine a name.';
    } else if (trimmed.runes.length > TextLimits.name) {
      nameError = 'Keep the name under ${TextLimits.name} characters.';
    }
    final stepsError = steps.isEmpty ? 'Add at least one step.' : null;
    final scheduleError =
        scheduleType == ScheduleType.weekdays && weekdays.isEmpty ? 'Choose at least one day of the week.' : null;
    return EditorErrors(name: nameError, steps: stepsError, schedule: scheduleError);
  }

  RoutineDraft toRoutineDraft() => RoutineDraft(
        name: name,
        description: description,
        icon: icon,
        color: color,
        timeOfDay: timeOfDay,
        schedule: schedule,
        reminderMinutes: reminderMinutes,
        steps: [for (final s in steps) s.toDraft()],
      );
}

/// Validates a single step's input (used by the step sheet).
String? validateStepTitle(String title) {
  final t = title.trim();
  if (t.isEmpty) return 'Give this step a title.';
  if (t.runes.length > TextLimits.stepTitle) return 'Keep the title under ${TextLimits.stepTitle} characters.';
  return null;
}

/// Parses an optional duration field. Returns `(minutes, error)`.
(int?, String?) parseStepDuration(String raw) {
  final t = raw.trim();
  if (t.isEmpty) return (null, null);
  final v = int.tryParse(t);
  if (v == null || v < 1 || v > 600) return (null, 'Use a duration between 1 and 600 minutes.');
  return (v, null);
}
