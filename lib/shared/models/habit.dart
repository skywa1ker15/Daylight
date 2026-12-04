import '../../core/domain/dates.dart';
import '../../core/domain/schedule.dart';
import '../../core/domain/streak_calculator.dart';
import 'copy_sentinel.dart';

class Habit {
  const Habit({
    required this.id,
    required this.userId,
    required this.name,
    required this.icon,
    required this.color,
    required this.schedule,
    required this.createdAt,
    required this.updatedAt,
    this.description,
    this.reminderMinutes,
    this.sortOrder = 0,
    this.archivedAt,
  });

  final String id;
  final String userId;
  final String name;
  final String? description;

  /// Icon key (see design system `kHabitIcons`).
  final String icon;

  /// ARGB colour.
  final int color;

  /// The schedule currently in effect (latest version ≤ today).
  final HabitSchedule schedule;

  /// Reminder time, minutes after local midnight.
  final int? reminderMinutes;
  final int sortOrder;
  final DateTime createdAt;
  final DateTime? archivedAt;
  final DateTime updatedAt;

  bool get isArchived => archivedAt != null;

  /// Local calendar date of creation on this device.
  LocalDate get createdOn => LocalDate.fromDateTime(createdAt.toLocal());

  LocalDate? get archivedOn => archivedAt == null ? null : LocalDate.fromDateTime(archivedAt!.toLocal());

  Habit copyWith({
    String? name,
    Object? description = unset,
    String? icon,
    int? color,
    HabitSchedule? schedule,
    Object? reminderMinutes = unset,
    int? sortOrder,
    Object? archivedAt = unset,
    DateTime? updatedAt,
  }) =>
      Habit(
        id: id,
        userId: userId,
        name: name ?? this.name,
        description: pick(description, this.description),
        icon: icon ?? this.icon,
        color: color ?? this.color,
        schedule: schedule ?? this.schedule,
        reminderMinutes: pick(reminderMinutes, this.reminderMinutes),
        sortOrder: sortOrder ?? this.sortOrder,
        createdAt: createdAt,
        archivedAt: pick(archivedAt, this.archivedAt),
        updatedAt: updatedAt ?? this.updatedAt,
      );

  @override
  bool operator ==(Object other) =>
      other is Habit &&
      other.id == id &&
      other.name == name &&
      other.description == description &&
      other.icon == icon &&
      other.color == color &&
      other.schedule == schedule &&
      other.reminderMinutes == reminderMinutes &&
      other.sortOrder == sortOrder &&
      other.archivedAt == archivedAt &&
      other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(id, name, description, icon, color, schedule, reminderMinutes, sortOrder, archivedAt, updatedAt);

  @override
  String toString() => 'Habit($id, $name, ${schedule.label})';
}

/// Input for creating a habit.
class HabitDraft {
  const HabitDraft({
    required this.name,
    required this.icon,
    required this.color,
    this.schedule = const HabitSchedule.daily(),
    this.description,
    this.reminderMinutes,
  });

  final String name;
  final String? description;
  final String icon;
  final int color;
  final HabitSchedule schedule;
  final int? reminderMinutes;

  HabitDraft copyWith({
    String? name,
    Object? description = unset,
    String? icon,
    int? color,
    HabitSchedule? schedule,
    Object? reminderMinutes = unset,
  }) =>
      HabitDraft(
        name: name ?? this.name,
        description: pick(description, this.description),
        icon: icon ?? this.icon,
        color: color ?? this.color,
        schedule: schedule ?? this.schedule,
        reminderMinutes: pick(reminderMinutes, this.reminderMinutes),
      );
}

class HabitCompletion {
  const HabitCompletion({
    required this.id,
    required this.habitId,
    required this.userId,
    required this.localDate,
    required this.completedAt,
  });

  final String id;
  final String habitId;
  final String userId;

  /// The user's local date when they completed it (never re-derived).
  final LocalDate localDate;
  final DateTime completedAt;

  HabitCompletion copyWith({LocalDate? localDate, DateTime? completedAt}) => HabitCompletion(
        id: id,
        habitId: habitId,
        userId: userId,
        localDate: localDate ?? this.localDate,
        completedAt: completedAt ?? this.completedAt,
      );

  @override
  bool operator ==(Object other) =>
      other is HabitCompletion && other.id == id && other.localDate == localDate && other.completedAt == completedAt;

  @override
  int get hashCode => Object.hash(id, localDate, completedAt);
}

/// A habit together with its state for one day (usually today).
class HabitDayStatus {
  const HabitDayStatus({
    required this.habit,
    required this.date,
    required this.isDue,
    required this.isDone,
    required this.streak,
    required this.completionsThisWeek,
  });

  final Habit habit;
  final LocalDate date;

  /// Whether the habit is expected on [date] (weekly-target habits: while
  /// the week's target is unmet, or when completed on [date]).
  final bool isDue;

  /// Completed on [date].
  final bool isDone;
  final HabitStreak streak;

  /// Completions in [date]'s Monday-based week, up to and including [date].
  final int completionsThisWeek;

  /// Alias used by the dashboard.
  bool get scheduledToday => isDue;
  bool get doneToday => isDone;

  /// For weekly-target habits: completions still needed this week.
  int get remainingThisWeek {
    if (!habit.schedule.isWeekly) return 0;
    final r = habit.schedule.weeklyTarget - completionsThisWeek;
    return r < 0 ? 0 : r;
  }
}
