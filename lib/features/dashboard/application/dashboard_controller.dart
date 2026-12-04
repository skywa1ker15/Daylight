import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/domain/limit_policy.dart';
import '../../../core/services/entitlement_providers.dart';
import '../../../shared/providers.dart';
import 'dashboard_logic.dart';

/// "Now", refreshed every minute so the greeting and the evening emphasis of
/// the Daily Reset card follow the clock while the screen stays open.
final dashboardNowProvider = NotifierProvider<DashboardNow, DateTime>(DashboardNow.new);

class DashboardNow extends Notifier<DateTime> {
  Timer? _timer;

  @override
  DateTime build() {
    final clock = ref.watch(clockProvider);
    ref.onDispose(() => _timer?.cancel());
    final now = clock.now().toLocal();
    _schedule(now);
    return now;
  }

  /// Re-reads the clock (e.g. when the app returns to the foreground).
  void refresh() {
    final now = ref.read(clockProvider).now().toLocal();
    state = now;
    _schedule(now);
  }

  void _schedule(DateTime now) {
    _timer?.cancel();
    _timer = Timer(Duration(seconds: 60 - now.second), refresh);
  }
}

/// Whether the dashboard has anything at all to show (habits, tasks today or
/// routines). `false` means a brand-new user and the welcome state.
final dashboardHasContentProvider = Provider<AsyncValue<bool>>((ref) {
  final sources = [
    ref.watch(todayHabitStatusProvider),
    ref.watch(todayTasksProvider),
    ref.watch(todayRoutineStatusProvider),
  ];
  for (final s in sources) {
    if (s.hasError) return AsyncError<bool>(s.error!, s.stackTrace ?? StackTrace.empty);
  }
  if (sources.any((s) => !s.hasValue)) return const AsyncLoading<bool>();
  return AsyncData(sources.any((s) => (s.requireValue as List).isNotEmpty));
});

/// Whether the evening emphasis of the Daily Reset card applies right now.
final dashboardEveningProvider = Provider<bool>((ref) {
  final now = ref.watch(dashboardNowProvider);
  final evening = ref.watch(profileProvider.select((p) => p.value?.eveningMinutes ?? 1260));
  return isEveningFor(now, evening);
});

/// Due routines for today in "up next" order.
final dashboardRoutinesProvider = Provider<AsyncValue<List<RoutineDayStatus>>>((ref) {
  final now = ref.watch(dashboardNowProvider);
  return ref.watch(todayRoutineStatusProvider).whenData((all) => orderRoutinesForToday(all, now));
});

/// A deleted task plus what is needed to put it back exactly where it was.
class DeletedTask {
  const DeletedTask({required this.task, required this.previousOrder});

  final DayTask task;

  /// Ids of that day's tasks (including [task]) in display order before the delete.
  final List<String> previousOrder;
}

final dashboardControllerProvider = Provider<DashboardController>(DashboardController.new);

/// Mutations triggered from the Today dashboard. Every method goes through
/// the repositories, so validation and limits are enforced by the data layer.
class DashboardController {
  DashboardController(this._ref);

  final Ref _ref;

  LocalDate get _today => _ref.read(todayProvider);
  HabitRepository get _habits => _ref.read(habitRepositoryProvider);
  TaskRepository get _tasks => _ref.read(taskRepositoryProvider);

  /// Completes or un-completes a habit for today.
  Future<void> setHabitDone(String habitId, bool done) async {
    if (done) {
      await _habits.complete(habitId, _today);
    } else {
      await _habits.uncomplete(habitId, _today);
    }
  }

  /// Adds a task for today. Throws `ValidationException` for an empty or
  /// too-long title.
  Future<DayTask> addTask(String title) => _tasks.add(title, _today);

  Future<DayTask> toggleTask(String id) => _tasks.toggle(id);

  Future<DayTask> renameTask(String id, String title) => _tasks.rename(id, title);

  Future<DayTask> moveTaskToTomorrow(String id) => _tasks.moveToDate(id, _today.addDays(1));

  /// Undo for [moveTaskToTomorrow].
  Future<DayTask> moveTaskToToday(String id) => _tasks.moveToDate(id, _today);

  /// Soft-deletes [task]; keep the result to [restoreTask] on undo.
  Future<DeletedTask> deleteTask(DayTask task, List<DayTask> visibleTasks) async {
    final order = [for (final t in visibleTasks) t.id];
    if (!order.contains(task.id)) order.add(task.id);
    await _tasks.delete(task.id);
    return DeletedTask(task: task, previousOrder: order);
  }

  /// Re-creates a deleted task with its title, done state and position.
  Future<DayTask> restoreTask(DeletedTask deleted) async {
    final original = deleted.task;
    var restored = await _tasks.add(original.title, original.localDate);
    if (original.isDone) restored = await _tasks.toggle(restored.id);
    final order = [for (final id in deleted.previousOrder) id == original.id ? restored.id : id];
    await _tasks.reorder(original.localDate, order);
    return restored;
  }

  /// Free-plan check before opening the habit editor.
  Future<LimitDecision> checkNewHabit() async => LimitPolicy.canAddActiveHabit(
        activeCount: await _habits.countActive(),
        isPremium: _ref.read(premiumProvider),
      );

  /// Free-plan check before opening the custom routine editor.
  Future<LimitDecision> checkNewRoutine() async => LimitPolicy.canAddCustomRoutine(
        customCount: await _ref.read(routineRepositoryProvider).countCustom(),
        isPremium: _ref.read(premiumProvider),
      );
}
