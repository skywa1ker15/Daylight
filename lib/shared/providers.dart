/// Global data-layer providers (ARCHITECTURE §1, §5).
///
/// Platform services add their providers in
/// `lib/core/services/service_providers.dart`; the platform module overrides
/// [remoteSyncGatewayProvider] to enable cloud sync.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;

import '../core/database/app_database.dart';
import '../core/domain/daily_progress.dart';
import '../core/domain/dates.dart';
import '../core/domain/habit_history.dart';
import '../core/domain/perfect_day_streak.dart';
import '../core/sync/sync_engine.dart';
import 'models/models.dart';
import 'repositories/repositories.dart';

export '../core/domain/dates.dart' show LocalDate, Clock, SystemClock, FixedClock;
export 'models/models.dart';
export 'repositories/repositories.dart';

// ------------------------------------------------------------------ core

/// The app database. Override in tests with
/// `databaseProvider.overrideWithValue(AppDatabase.forTesting(NativeDatabase.memory()))`.
final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final clockProvider = Provider<Clock>((ref) => const SystemClock());

/// Today's local date; updates itself just after local midnight. Call
/// `ref.read(todayProvider.notifier).refresh()` on app resume to catch up
/// after the device slept or the time zone changed.
final todayProvider = NotifierProvider<TodayNotifier, LocalDate>(TodayNotifier.new);

class TodayNotifier extends Notifier<LocalDate> {
  Timer? _timer;

  @override
  LocalDate build() {
    final clock = ref.watch(clockProvider);
    ref.onDispose(() => _timer?.cancel());
    _schedule(clock);
    return LocalDate.today(clock);
  }

  /// Re-reads the clock (e.g. on app resume or a time-zone change).
  void refresh() {
    final clock = ref.read(clockProvider);
    final now = LocalDate.today(clock);
    if (now != state) state = now;
    _schedule(clock);
  }

  void _schedule(Clock clock) {
    _timer?.cancel();
    // A small margin guarantees we're past midnight when the timer fires.
    _timer = Timer(timeUntilNextMidnight(clock.now()) + const Duration(seconds: 1), refresh);
  }
}

// ------------------------------------------------------------------ sync

/// Cloud gateway; null = cloud sync off (guest, Firebase not configured, or
/// not entitled). Overridden by the platform module.
final remoteSyncGatewayProvider = Provider<RemoteSyncGateway?>((ref) => null);

final syncEngineProvider = Provider<SyncEngine>((ref) {
  final engine = SyncEngine(ref.watch(databaseProvider), null, ref.watch(clockProvider));
  ref.listen<RemoteSyncGateway?>(
    remoteSyncGatewayProvider,
    (_, next) => engine.setGateway(next),
    fireImmediately: true,
  );
  ref.onDispose(engine.dispose);
  return engine;
});

final syncStatusProvider = StreamProvider<SyncStatus>((ref) => ref.watch(syncEngineProvider).statusStream);

// ---------------------------------------------------------- repositories

final profileRepositoryProvider = Provider<ProfileRepository>(
  (ref) => ProfileRepository(ref.watch(databaseProvider), ref.watch(clockProvider), ref.watch(syncEngineProvider)),
);

final habitRepositoryProvider = Provider<HabitRepository>(
  (ref) => HabitRepository(ref.watch(databaseProvider), ref.watch(clockProvider), ref.watch(syncEngineProvider)),
);

final routineRepositoryProvider = Provider<RoutineRepository>(
  (ref) => RoutineRepository(ref.watch(databaseProvider), ref.watch(clockProvider), ref.watch(syncEngineProvider)),
);

final taskRepositoryProvider = Provider<TaskRepository>(
  (ref) => TaskRepository(ref.watch(databaseProvider), ref.watch(clockProvider), ref.watch(syncEngineProvider)),
);

final dailyResetRepositoryProvider = Provider<DailyResetRepository>(
  (ref) =>
      DailyResetRepository(ref.watch(databaseProvider), ref.watch(clockProvider), ref.watch(syncEngineProvider)),
);

final preferencesRepositoryProvider = Provider<PreferencesRepository>(
  (ref) =>
      PreferencesRepository(ref.watch(databaseProvider), ref.watch(clockProvider), ref.watch(syncEngineProvider)),
);

final subscriptionCacheRepositoryProvider = Provider<SubscriptionCacheRepository>(
  (ref) => SubscriptionCacheRepository(ref.watch(databaseProvider)),
);

// ------------------------------------------------------- derived streams

final profileProvider = StreamProvider<UserProfile>((ref) => ref.watch(profileRepositoryProvider).watch());

final activeHabitsProvider =
    StreamProvider<List<Habit>>((ref) => ref.watch(habitRepositoryProvider).watchActive());

final archivedHabitsProvider =
    StreamProvider<List<Habit>>((ref) => ref.watch(habitRepositoryProvider).watchArchived());

/// Active habits with due/done state and streak for today.
final todayHabitStatusProvider = StreamProvider<List<HabitDayStatus>>(
  (ref) => ref.watch(habitRepositoryProvider).watchDayStatuses(ref.watch(todayProvider)),
);

final todayTasksProvider = StreamProvider<List<DayTask>>(
  (ref) => ref.watch(taskRepositoryProvider).watchForDate(ref.watch(todayProvider)),
);

final routinesProvider = StreamProvider<List<Routine>>((ref) => ref.watch(routineRepositoryProvider).watchAll());

final todayRoutineStatusProvider = StreamProvider<List<RoutineDayStatus>>(
  (ref) => ref.watch(routineRepositoryProvider).watchDayStatuses(ref.watch(todayProvider)),
);

/// Today's progress computed from real habit, task and routine state.
/// Loading until all three sources have data; surfaces the first error.
final dailyProgressProvider = Provider<AsyncValue<DailyProgress>>((ref) {
  final habits = ref.watch(todayHabitStatusProvider);
  final tasks = ref.watch(todayTasksProvider);
  final routines = ref.watch(todayRoutineStatusProvider);
  return _combine3(habits, tasks, routines, (h, t, r) {
    return DailyProgress.compute(
      habitsDueToday: h.where((x) => x.isDue).map((x) => x.habit.id),
      completedHabitIdsToday: h.where((x) => x.isDone).map((x) => x.habit.id),
      tasksTotal: t.length,
      tasksCompleted: t.where((x) => x.isDone).length,
      routinesDueToday: r.where((x) => x.isDue).map((x) => x.routine.id),
      completedRoutineIdsToday: r.where((x) => x.isCompletedToday).map((x) => x.routine.id),
    );
  });
});

AsyncValue<R> _combine3<A, B, C, R>(
  AsyncValue<A> a,
  AsyncValue<B> b,
  AsyncValue<C> c,
  R Function(A a, B b, C c) combine,
) {
  for (final v in [a, b, c]) {
    if (v.hasError) return AsyncError<R>(v.error!, v.stackTrace ?? StackTrace.empty);
  }
  if (!a.hasValue || !b.hasValue || !c.hasValue) return AsyncLoading<R>();
  return AsyncData(combine(a.requireValue, b.requireValue, c.requireValue));
}

/// Histories of all non-deleted habits (archived included).
final habitHistoriesProvider =
    StreamProvider<List<HabitHistory>>((ref) => ref.watch(habitRepositoryProvider).watchHistories());

final routineHistoriesProvider =
    StreamProvider<List<RoutineHistory>>((ref) => ref.watch(routineRepositoryProvider).watchHistories());

/// Consecutive days on which every scheduled habit was completed.
final perfectDayStreakProvider = Provider<AsyncValue<PerfectDayStats>>((ref) {
  final today = ref.watch(todayProvider);
  return ref.watch(habitHistoriesProvider).whenData((h) => PerfectDayStreak.compute(habits: h, today: today));
});

/// Detail stats for one habit relative to today.
final habitStatsProvider = StreamProvider.family<HabitStats?, String>(
  (ref, habitId) => ref.watch(habitRepositoryProvider).watchStats(habitId, ref.watch(todayProvider)),
);

final habitProvider = StreamProvider.family<Habit?, String>(
  (ref, habitId) => ref.watch(habitRepositoryProvider).watchHabit(habitId),
);

final routineProvider = StreamProvider.family<Routine?, String>(
  (ref, routineId) => ref.watch(routineRepositoryProvider).watchRoutine(routineId),
);

final routineStepsProvider = StreamProvider.family<List<RoutineStep>, String>(
  (ref, routineId) => ref.watch(routineRepositoryProvider).watchSteps(routineId),
);

final todayDailyResetProvider = StreamProvider<DailyReset?>(
  (ref) => ref.watch(dailyResetRepositoryProvider).watchForDate(ref.watch(todayProvider)),
);

final dailyResetHistoryProvider =
    StreamProvider<List<DailyReset>>((ref) => ref.watch(dailyResetRepositoryProvider).watchHistory());

/// Theme mode for `MaterialApp.themeMode`.
final themeModeProvider = StreamProvider<ThemeMode>(
  (ref) => ref.watch(preferencesRepositoryProvider).watchThemeMode().map(
        (p) => switch (p) {
          ThemePreference.system => ThemeMode.system,
          ThemePreference.light => ThemeMode.light,
          ThemePreference.dark => ThemeMode.dark,
        },
      ),
);

/// Selected accent key (`amber` by default).
final accentKeyProvider =
    StreamProvider<String>((ref) => ref.watch(preferencesRepositoryProvider).watchAccentKey());
