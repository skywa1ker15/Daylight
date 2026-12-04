import 'package:daylight/core/database/app_database.dart';
import 'package:daylight/core/errors/app_exception.dart';
import 'package:daylight/core/services/entitlement_providers.dart';
import 'package:daylight/features/dashboard/application/dashboard_controller.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';

import '../../core/database/test_database.dart';

void main() {
  late AppDatabase db;
  late FixedClock clock;
  late ProviderContainer container;
  late DashboardController controller;

  ProviderContainer make({bool premium = false}) {
    final c = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(clock),
        premiumProvider.overrideWithValue(premium),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  Future<T> settle<T>(ProviderListenable<AsyncValue<T>> provider, {bool Function(T value)? until}) async {
    final sub = container.listen(provider, (_, _) {});
    addTearDown(sub.close);
    for (var i = 0; i < 200; i++) {
      final v = container.read(provider);
      if (v.hasValue && !v.isLoading && (until == null || until(v.requireValue))) return v.requireValue;
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    throw StateError('Provider did not settle: ${container.read(provider)}');
  }

  setUp(() {
    db = newTestDatabase();
    clock = FixedClock(DateTime(2026, 3, 11, 9)); // Wednesday morning
    container = make();
    controller = container.read(dashboardControllerProvider);
  });
  tearDown(() => db.close());

  Future<Habit> habit(String name) => container
      .read(habitRepositoryProvider)
      .create(HabitDraft(name: name, icon: 'book', color: 0xFFE8912D), isPremium: false);

  test('completing a habit from the dashboard updates daily progress', () async {
    final a = await habit('Read');
    await habit('Walk');
    var p = await settle(dailyProgressProvider, until: (p) => p.total == 2);
    expect(p.completed, 0);
    expect(p.percent, 0);

    await controller.setHabitDone(a.id, true);
    p = await settle(dailyProgressProvider, until: (p) => p.completed == 1);
    expect(p.percent, 50);
    expect(p.remaining, 1);

    await controller.setHabitDone(a.id, false);
    p = await settle(dailyProgressProvider, until: (p) => p.completed == 0);
    expect(p.percent, 0);
  });

  test('tasks: add, toggle, rename, move to tomorrow', () async {
    final t = await controller.addTask('  Call the dentist ');
    expect(t.title, 'Call the dentist');
    expect(t.localDate, LocalDate(2026, 3, 11));

    var tasks = await settle(todayTasksProvider, until: (l) => l.length == 1);
    expect(tasks.single.isDone, isFalse);

    await controller.toggleTask(t.id);
    tasks = await settle(todayTasksProvider, until: (l) => l.single.isDone);
    final p = await settle(dailyProgressProvider, until: (p) => p.tasksCompleted == 1);
    expect(p.percent, 100);

    await controller.renameTask(t.id, 'Book the dentist');
    tasks = await settle(todayTasksProvider, until: (l) => l.single.title == 'Book the dentist');

    await controller.moveTaskToTomorrow(t.id);
    tasks = await settle(todayTasksProvider, until: (l) => l.isEmpty);
    final tomorrow = await container.read(taskRepositoryProvider).watchForDate(LocalDate(2026, 3, 12)).first;
    expect(tomorrow.single.id, t.id);
  });

  test('empty task titles are rejected with a friendly message', () async {
    expect(() => controller.addTask('   '), throwsA(isA<ValidationException>()));
  });

  test('delete then undo restores title, done state and position', () async {
    final a = await controller.addTask('First');
    final b = await controller.addTask('Second');
    final c = await controller.addTask('Third');
    await controller.toggleTask(b.id);
    final before = await settle(todayTasksProvider, until: (l) => l.length == 3 && l[1].isDone);

    final deleted = await controller.deleteTask(before[1], before);
    var tasks = await settle(todayTasksProvider, until: (l) => l.length == 2);
    expect(tasks.map((t) => t.title), ['First', 'Third']);

    await controller.restoreTask(deleted);
    tasks = await settle(todayTasksProvider, until: (l) => l.length == 3 && l[1].title == 'Second');
    expect(tasks.map((t) => t.title), ['First', 'Second', 'Third']);
    expect(tasks[1].isDone, isTrue);
    expect(tasks.first.id, a.id);
    expect(tasks.last.id, c.id);
  });

  test('limit checks follow the free plan and premium', () async {
    for (var i = 0; i < 5; i++) {
      await habit('Habit $i');
    }
    final blocked = await controller.checkNewHabit();
    expect(blocked.allowed, isFalse);
    expect(blocked.message, contains('5 active habits'));
    expect((await controller.checkNewRoutine()).allowed, isTrue);

    container = make(premium: true);
    final premium = container.read(dashboardControllerProvider);
    expect((await premium.checkNewHabit()).allowed, isTrue);
  });

  test('dashboardHasContentProvider is false for a new user, true once anything exists', () async {
    expect(await settle(dashboardHasContentProvider), isFalse);
    await controller.addTask('Plan the week');
    expect(await settle(dashboardHasContentProvider, until: (v) => v), isTrue);
  });

  test('evening flag follows the clock and profile evening time', () async {
    await settle(profileProvider);
    expect(container.read(dashboardEveningProvider), isFalse);

    clock.set(DateTime(2026, 3, 11, 21, 5));
    container.read(dashboardNowProvider.notifier).refresh();
    expect(container.read(dashboardEveningProvider), isTrue);
  });
}
