import 'package:daylight/core/database/app_database.dart';
import 'package:daylight/core/domain/routine_templates.dart';
import 'package:daylight/core/sync/sync_engine.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;

import '../core/database/test_database.dart';
import '../core/sync/in_memory_remote_sync_gateway.dart';

void main() {
  late AppDatabase db;
  late FixedClock clock;
  late ProviderContainer container;

  ProviderContainer make({List overrides = const []}) {
    final c = ProviderContainer(overrides: [
      databaseProvider.overrideWithValue(db),
      clockProvider.overrideWithValue(clock),
      ...overrides.cast(),
    ]);
    addTearDown(c.dispose);
    return c;
  }

  /// Listens to [provider] (Riverpod 3 pauses unlistened providers) and waits
  /// until it holds a value satisfying [until].
  Future<T> settle<T>(ProviderContainer c, ProviderListenable<AsyncValue<T>> provider,
      {bool Function(T value)? until}) async {
    final sub = c.listen(provider, (_, _) {});
    addTearDown(sub.close);
    for (var i = 0; i < 200; i++) {
      final v = c.read(provider);
      if (v.hasValue && !v.isLoading && (until == null || until(v.requireValue))) return v.requireValue;
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    throw StateError('Provider did not settle: ${c.read(provider)}');
  }

  setUp(() {
    db = newTestDatabase();
    clock = FixedClock(DateTime(2026, 3, 11, 9)); // Wednesday
    container = make();
  });
  tearDown(() => db.close());

  test('todayProvider follows the clock and refreshes', () {
    expect(container.read(todayProvider), LocalDate(2026, 3, 11));
    clock.set(DateTime(2026, 3, 12, 0, 0, 5));
    container.read(todayProvider.notifier).refresh();
    expect(container.read(todayProvider), LocalDate(2026, 3, 12));
  });

  test('dailyProgressProvider is computed from real habits, tasks and routines', () async {
    final habits = container.read(habitRepositoryProvider);
    final tasks = container.read(taskRepositoryProvider);
    final routines = container.read(routineRepositoryProvider);
    final today = container.read(todayProvider);

    expect((await settle(container, dailyProgressProvider)).isEmpty, isTrue);

    final h1 = await habits.create(const HabitDraft(name: 'A', icon: 'book', color: 1), isPremium: false);
    await habits.create(const HabitDraft(name: 'B', icon: 'book', color: 1), isPremium: false);
    await habits.complete(h1.id, today);
    final t = await tasks.add('Task', today);
    await tasks.toggle(t.id);
    await tasks.add('Task 2', today);
    final r = await routines.createFromTemplate(kWorkoutTemplate);
    final run = await routines.startRun(r.id, today);
    await routines.completeRun(run.id, markRemainingDone: true);

    final progress = await settle(container, dailyProgressProvider, until: (p) => p.total == 5 && p.completed == 3);
    expect(progress.habitsDue, 2);
    expect(progress.habitsCompleted, 1);
    expect(progress.tasksTotal, 2);
    expect(progress.tasksCompleted, 1);
    expect(progress.routinesDue, 1);
    expect(progress.routinesCompleted, 1);
    expect(progress.fraction, 3 / 5);
  });

  test('todayHabitStatusProvider and perfectDayStreakProvider', () async {
    final habits = container.read(habitRepositoryProvider);
    final today = container.read(todayProvider);
    final h = await habits.create(const HabitDraft(name: 'A', icon: 'book', color: 1), isPremium: false);
    await habits.complete(h.id, today);
    final statuses = await settle(container, todayHabitStatusProvider, until: (s) => s.isNotEmpty && s.single.isDone);
    expect(statuses.single.doneToday, isTrue);
    expect(statuses.single.streak.current, 1);
    final perfect = await settle(container, perfectDayStreakProvider, until: (p) => p.current > 0);
    expect(perfect.current, 1);
  });

  test('profile, theme and accent providers', () async {
    expect((await settle(container, profileProvider)).id, 'local');
    expect(await settle(container, themeModeProvider), ThemeMode.system);
    await container.read(preferencesRepositoryProvider).setThemeMode(ThemePreference.dark);
    expect(await settle(container, themeModeProvider, until: (m) => m == ThemeMode.dark), ThemeMode.dark);
    expect(await settle(container, accentKeyProvider), 'amber');
  });

  test('sync engine is disabled by default and enabled by overriding the gateway', () async {
    expect(container.read(syncEngineProvider).status, isA<SyncDisabled>());

    final remote = InMemoryRemoteSyncGateway();
    final c2 = make(overrides: [remoteSyncGatewayProvider.overrideWithValue(remote)]);
    final engine = c2.read(syncEngineProvider);
    expect(engine.isEnabled, isTrue);
    await c2.read(habitRepositoryProvider).create(const HabitDraft(name: 'A', icon: 'book', color: 1), isPremium: false);
    await engine.syncNow();
    expect(remote.store['habits'], hasLength(1));
  });
}
