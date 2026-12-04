import '../../shared/models/habit.dart';
import '../../shared/models/routine.dart';
import '../domain/dates.dart';
import '../domain/schedule.dart';
import 'hashing.dart';

/// Android notification channels owned by Daylight.
enum ReminderChannel {
  /// Habit and routine reminders.
  reminders('daylight_reminders', 'Habit & routine reminders', 'Reminders you set on habits and routines.'),

  /// Morning plan and evening Daily Reset.
  daily('daylight_daily', 'Daily check-ins', 'Morning plan and evening Daily Reset reminders.');

  const ReminderChannel(this.id, this.title, this.description);
  final String id;
  final String title;
  final String description;
}

/// Deterministic notification ids (stable across runs and app versions).
abstract final class NotificationIds {
  /// Positive 31-bit id for [stableKey] (optionally one weekday variant).
  static int forKey(String stableKey, {int? weekday}) =>
      Hashing.fnv1a32(weekday == null ? stableKey : '$stableKey#wd$weekday') & 0x7FFFFFFF;

  /// Every id a key can occupy (daily + 7 weekday variants).
  static Set<int> allForKey(String stableKey) => {
        forKey(stableKey),
        for (var d = DateTime.monday; d <= DateTime.sunday; d++) forKey(stableKey, weekday: d),
      };
}

/// One logical reminder.
class ReminderSpec {
  ReminderSpec({
    required this.stableKey,
    required this.title,
    required this.body,
    required this.minutes,
    Set<int>? weekdays,
    this.channel = ReminderChannel.reminders,
    this.payload,
    this.onDate,
  })  : assert(minutes >= 0 && minutes < 24 * 60),
        weekdays = (weekdays == null || weekdays.length >= 7 || weekdays.isEmpty)
            ? null
            : Set.unmodifiable(weekdays.where((d) => d >= 1 && d <= 7));

  /// e.g. `habit:<id>`, `routine:<id>`, `morning`, `evening`.
  final String stableKey;
  final String title;
  final String body;

  /// Minutes after local midnight.
  final int minutes;

  /// 1 = Monday … 7 = Sunday; null = every day.
  final Set<int>? weekdays;
  final ReminderChannel channel;

  /// Route opened when the notification is tapped.
  final String? payload;

  /// When set, a one-off reminder on this date only (not repeating).
  final LocalDate? onDate;

  bool get isOneShot => onDate != null;

  /// Concrete (id, weekday) notifications for this spec.
  List<ScheduledReminder> expand() {
    if (isOneShot || weekdays == null) {
      return [ScheduledReminder(id: NotificationIds.forKey(stableKey), spec: this)];
    }
    final days = weekdays!.toList()..sort();
    return [
      for (final d in days) ScheduledReminder(id: NotificationIds.forKey(stableKey, weekday: d), spec: this, weekday: d),
    ];
  }

  @override
  String toString() => 'ReminderSpec($stableKey @ $minutes${weekdays == null ? '' : ' $weekdays'})';
}

/// A single platform notification derived from a [ReminderSpec].
class ScheduledReminder {
  const ScheduledReminder({required this.id, required this.spec, this.weekday});
  final int id;
  final ReminderSpec spec;
  final int? weekday;
}

/// The complete set of reminders the app wants scheduled.
class ReminderPlan {
  ReminderPlan({required this.enabled, List<ReminderSpec> reminders = const []})
      : reminders = enabled ? List.unmodifiable(reminders) : const [];

  /// Notifications switched off by the user: nothing may be scheduled.
  ReminderPlan.disabled() : this(enabled: false);

  final bool enabled;
  final List<ReminderSpec> reminders;

  List<ScheduledReminder> get scheduled => [for (final r in reminders) ...r.expand()];

  Set<int> get ids => {for (final s in scheduled) s.id};
}

/// Everything needed to decide which reminders exist.
class ReminderInputs {
  const ReminderInputs({
    required this.notificationsEnabled,
    required this.morningEnabled,
    required this.eveningEnabled,
    required this.habitRemindersEnabled,
    required this.routineRemindersEnabled,
    required this.streakGuardEnabled,
    required this.isPremium,
    required this.morningMinutes,
    required this.eveningMinutes,
    required this.habits,
    required this.routines,
    required this.today,
    required this.nowMinutes,
    this.openHabitsToday = 0,
    this.streakGuardMinutes = 20 * 60,
  });

  final bool notificationsEnabled;
  final bool morningEnabled;
  final bool eveningEnabled;
  final bool habitRemindersEnabled;
  final bool routineRemindersEnabled;
  final bool streakGuardEnabled;
  final bool isPremium;
  final int morningMinutes;
  final int eveningMinutes;

  /// Active (non-archived) habits.
  final List<Habit> habits;
  final List<Routine> routines;
  final LocalDate today;

  /// Minutes after local midnight right now.
  final int nowMinutes;

  /// Habits due today and not yet completed (for the streak guard).
  final int openHabitsToday;
  final int streakGuardMinutes;
}

/// Pure plan builder (unit tested).
abstract final class ReminderPlanBuilder {
  static const String morningKey = 'daily:morning';
  static const String eveningKey = 'daily:evening';
  static const String streakGuardKey = 'daily:streak_guard';
  static String habitKey(String id) => 'habit:$id';
  static String routineKey(String id) => 'routine:$id';

  static Set<int>? _weekdaysFor(HabitSchedule s) => switch (s.type) {
        ScheduleType.weekdays => s.weekdays.isEmpty ? null : s.weekdays,
        _ => null,
      };

  static int _clampMinutes(int m) => m.clamp(0, 24 * 60 - 1);

  static ReminderPlan build(ReminderInputs i) {
    if (!i.notificationsEnabled) return ReminderPlan.disabled();
    final specs = <ReminderSpec>[];

    if (i.morningEnabled) {
      specs.add(ReminderSpec(
        stableKey: morningKey,
        title: 'Good morning',
        body: 'Take a moment to look at today\'s plan.',
        minutes: _clampMinutes(i.morningMinutes),
        channel: ReminderChannel.daily,
        payload: '/today',
      ));
    }
    if (i.eveningEnabled) {
      specs.add(ReminderSpec(
        stableKey: eveningKey,
        title: 'Time for your Daily Reset',
        body: 'Two minutes to reflect on today and set up tomorrow.',
        minutes: _clampMinutes(i.eveningMinutes),
        channel: ReminderChannel.daily,
        payload: '/daily-reset',
      ));
    }
    if (i.habitRemindersEnabled) {
      for (final h in i.habits) {
        final m = h.reminderMinutes;
        if (m == null || h.archivedAt != null) continue;
        if (h.schedule.type == ScheduleType.weekdays && h.schedule.weekdays.isEmpty) continue;
        specs.add(ReminderSpec(
          stableKey: habitKey(h.id),
          title: h.name,
          body: 'A gentle reminder for your habit today.',
          minutes: _clampMinutes(m),
          weekdays: _weekdaysFor(h.schedule),
          payload: '/habits/${h.id}',
        ));
      }
    }
    if (i.routineRemindersEnabled) {
      for (final r in i.routines) {
        final m = r.reminderMinutes;
        if (m == null || r.archivedAt != null) continue;
        if (r.schedule.type == ScheduleType.weekdays && r.schedule.weekdays.isEmpty) continue;
        specs.add(ReminderSpec(
          stableKey: routineKey(r.id),
          title: r.name,
          body: 'Your routine is ready when you are.',
          minutes: _clampMinutes(m),
          weekdays: _weekdaysFor(r.schedule),
          payload: '/routines/${r.id}',
        ));
      }
    }
    // Streak guard (Daylight Plus): a one-off evening nudge only when habits
    // are still open today and the time hasn't passed.
    if (i.streakGuardEnabled && i.isPremium && i.openHabitsToday > 0 && i.nowMinutes < i.streakGuardMinutes) {
      final n = i.openHabitsToday;
      specs.add(ReminderSpec(
        stableKey: streakGuardKey,
        title: 'Keep your streaks going',
        body: n == 1 ? 'One habit is still open today.' : '$n habits are still open today.',
        minutes: _clampMinutes(i.streakGuardMinutes),
        channel: ReminderChannel.reminders,
        payload: '/today',
        onDate: i.today,
      ));
    }
    return ReminderPlan(enabled: true, reminders: specs);
  }
}
