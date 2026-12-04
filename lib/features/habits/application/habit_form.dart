import 'package:daylight/core/domain/schedule.dart';
import 'package:daylight/core/utilities/validation.dart';
import 'package:daylight/core/widgets/habit_icons.dart';
import 'package:daylight/shared/models/habit.dart';

/// Default reminder time for a new reminder: 8:00 in the morning.
const int kDefaultHabitReminderMinutes = 8 * 60;

/// Editable state of the habit editor. Pure value type so the validation and
/// schedule rules can be unit tested without widgets.
class HabitForm {
  const HabitForm({
    this.name = '',
    this.description = '',
    this.icon = HabitIcons.defaultKey,
    this.color = HabitIcons.defaultColor,
    this.scheduleType = ScheduleType.daily,
    this.weekdays = const {1, 2, 3, 4, 5},
    this.weeklyTarget = 3,
    this.reminderEnabled = false,
    this.reminderMinutes = kDefaultHabitReminderMinutes,
  });

  /// Pre-fills the form from an existing habit.
  factory HabitForm.fromHabit(Habit habit) {
    final s = habit.schedule;
    return HabitForm(
      name: habit.name,
      description: habit.description ?? '',
      icon: habit.icon,
      color: habit.color,
      scheduleType: s.type,
      weekdays: s.type == ScheduleType.weekdays ? Set.unmodifiable(s.weekdays) : const {1, 2, 3, 4, 5},
      weeklyTarget: s.type == ScheduleType.weekly ? s.weeklyTarget : 3,
      reminderEnabled: habit.reminderMinutes != null,
      reminderMinutes: habit.reminderMinutes ?? kDefaultHabitReminderMinutes,
    );
  }

  static const int minWeeklyTarget = 1;
  static const int maxWeeklyTarget = 7;

  final String name;
  final String description;
  final String icon;
  final int color;
  final ScheduleType scheduleType;

  /// Selected weekdays (1 = Monday … 7 = Sunday) for [ScheduleType.weekdays].
  final Set<int> weekdays;

  /// Times per week for [ScheduleType.weekly].
  final int weeklyTarget;
  final bool reminderEnabled;

  /// Minutes after midnight; only saved when [reminderEnabled].
  final int reminderMinutes;

  /// The schedule the form describes.
  HabitSchedule get schedule => switch (scheduleType) {
        ScheduleType.daily => const HabitSchedule.daily(),
        ScheduleType.weekdays => HabitSchedule.weekdays(weekdays),
        ScheduleType.weekly => HabitSchedule.weekly(weeklyTarget),
      };

  int? get savedReminderMinutes => reminderEnabled ? reminderMinutes : null;

  String? get trimmedDescription {
    final d = description.trim();
    return d.isEmpty ? null : d;
  }

  HabitForm copyWith({
    String? name,
    String? description,
    String? icon,
    int? color,
    ScheduleType? scheduleType,
    Set<int>? weekdays,
    int? weeklyTarget,
    bool? reminderEnabled,
    int? reminderMinutes,
  }) =>
      HabitForm(
        name: name ?? this.name,
        description: description ?? this.description,
        icon: icon ?? this.icon,
        color: color ?? this.color,
        scheduleType: scheduleType ?? this.scheduleType,
        weekdays: weekdays ?? this.weekdays,
        weeklyTarget: weeklyTarget ?? this.weeklyTarget,
        reminderEnabled: reminderEnabled ?? this.reminderEnabled,
        reminderMinutes: reminderMinutes ?? this.reminderMinutes,
      );

  /// Toggles [weekday] in the weekday selection.
  HabitForm toggleWeekday(int weekday) {
    final next = {...weekdays};
    if (!next.remove(weekday)) next.add(weekday);
    return copyWith(weekdays: Set.unmodifiable(next));
  }

  /// Adjusts the weekly target by [delta], clamped to 1…7.
  HabitForm stepWeeklyTarget(int delta) =>
      copyWith(weeklyTarget: (weeklyTarget + delta).clamp(minWeeklyTarget, maxWeeklyTarget));

  /// Field → friendly message for everything that would block saving.
  /// Empty when the form can be saved.
  Map<String, String> validate() {
    final errors = <String, String>{};
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      errors['name'] = 'Give your habit a name.';
    } else if (trimmed.runes.length > TextLimits.name) {
      errors['name'] = 'Keep the name to ${TextLimits.name} characters or fewer.';
    }
    if (description.trim().runes.length > TextLimits.description) {
      errors['description'] = 'Keep the description to ${TextLimits.description} characters or fewer.';
    }
    if (scheduleType == ScheduleType.weekdays && weekdays.isEmpty) {
      errors['schedule'] = 'Choose at least one day of the week.';
    }
    if (scheduleType == ScheduleType.weekly && (weeklyTarget < minWeeklyTarget || weeklyTarget > maxWeeklyTarget)) {
      errors['schedule'] = 'Choose between 1 and 7 times per week.';
    }
    if (reminderEnabled && (reminderMinutes < 0 || reminderMinutes > 1439)) {
      errors['reminder'] = 'Please choose a valid time.';
    }
    return errors;
  }

  /// Draft for [HabitRepository.create].
  HabitDraft toDraft() => HabitDraft(
        name: name.trim(),
        description: trimmedDescription,
        icon: icon,
        color: color,
        schedule: schedule,
        reminderMinutes: savedReminderMinutes,
      );

  /// [habit] with this form's values applied (for [HabitRepository.update]).
  Habit applyTo(Habit habit) => habit.copyWith(
        name: name.trim(),
        description: trimmedDescription,
        icon: icon,
        color: color,
        schedule: schedule,
        reminderMinutes: savedReminderMinutes,
      );

  @override
  bool operator ==(Object other) =>
      other is HabitForm &&
      other.name == name &&
      other.description == description &&
      other.icon == icon &&
      other.color == color &&
      other.schedule == schedule &&
      other.reminderEnabled == reminderEnabled &&
      (!reminderEnabled || other.reminderMinutes == reminderMinutes);

  @override
  int get hashCode => Object.hash(name, description, icon, color, schedule, reminderEnabled,
      reminderEnabled ? reminderMinutes : 0);
}
