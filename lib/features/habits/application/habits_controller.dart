import 'package:daylight/core/domain/limit_policy.dart';
import 'package:daylight/core/errors/app_exception.dart';
import 'package:daylight/core/services/entitlement_providers.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'habit_calendar.dart';
import 'habit_form.dart';

/// Habit mutations used by the habits screens. Limits are enforced by the
/// repository; this controller adds the UI-level rules (edit window) and
/// passes the server-verified premium state through.
class HabitsController {
  HabitsController(this._ref);

  final Ref _ref;

  HabitRepository get _repo => _ref.read(habitRepositoryProvider);
  bool get _premium => _ref.read(premiumProvider);
  LocalDate get _today => _ref.read(todayProvider);

  /// Whether a new active habit may be created right now.
  Future<LimitDecision> checkNewHabit() async =>
      LimitPolicy.canAddActiveHabit(activeCount: await _repo.countActive(), isPremium: _premium);

  /// Creates a habit from [form]. Throws [ValidationException] (first invalid
  /// field) or [LimitReachedException].
  Future<Habit> create(HabitForm form) async {
    _throwIfInvalid(form);
    return _repo.create(form.toDraft(), isPremium: _premium);
  }

  /// Saves [form] onto [habit]. A schedule change is recorded as a new
  /// schedule version effective today, so earlier days keep their schedule.
  Future<Habit> update(Habit habit, HabitForm form) async {
    _throwIfInvalid(form);
    final next = form.applyTo(habit);
    final saved = await _repo.update(next.copyWith(schedule: habit.schedule));
    if (habit.schedule != form.schedule) {
      await _repo.updateSchedule(habit.id, form.schedule);
      return (await _repo.getHabit(habit.id)) ?? saved;
    }
    return saved;
  }

  Future<void> archive(String id) => _repo.archive(id);

  /// Restores [id]. Throws [LimitReachedException] when the free limit is full.
  Future<void> unarchive(String id) => _repo.unarchive(id, isPremium: _premium);

  /// Soft-deletes the habit and its history.
  Future<void> delete(String id) => _repo.delete(id);

  Future<void> reorder(List<String> ids) => _repo.reorder(ids);

  /// Sets today's completion.
  Future<void> setDoneToday(String id, bool done) => setDone(id, _today, done);

  /// Sets the completion for [date]. Days outside the editable window are
  /// rejected so history can't be rewritten after the fact.
  Future<void> setDone(String id, LocalDate date, bool done) async {
    final today = _today;
    if (date > today) {
      throw const ValidationException('date', 'You can\'t complete a habit for a future day.');
    }
    if (date < today.addDays(-(kHabitEditableDays - 1))) {
      throw const InvalidStateException(
        'Only the last $kHabitEditableDays days can be changed, so your history stays honest.',
      );
    }
    if (done) {
      await _repo.complete(id, date);
    } else {
      await _repo.uncomplete(id, date);
    }
  }

  static void _throwIfInvalid(HabitForm form) {
    final errors = form.validate();
    if (errors.isEmpty) return;
    final first = errors.entries.first;
    throw ValidationException(first.key, first.value);
  }
}

final habitsControllerProvider = Provider<HabitsController>(HabitsController.new);

/// Whether habit reminders can actually fire: notifications are on and habit
/// reminders aren't switched off in settings.
final habitRemindersAvailableProvider = StreamProvider<bool>((ref) {
  final prefs = ref.watch(preferencesRepositoryProvider);
  final enabled = ref.watch(_notificationsEnabledProvider);
  return prefs.watchBool(PreferenceKeys.habitRemindersEnabled).map((habits) => habits && (enabled.value ?? false));
});

final _notificationsEnabledProvider = StreamProvider<bool>(
  (ref) => ref.watch(preferencesRepositoryProvider).watchBool(PreferenceKeys.notificationsEnabled),
);

/// Whether the archived section is expanded on the habits screen.
final showArchivedHabitsProvider = NotifierProvider<_ShowArchived, bool>(_ShowArchived.new);

class _ShowArchived extends Notifier<bool> {
  @override
  bool build() => false;

  void toggle() => state = !state;
}
