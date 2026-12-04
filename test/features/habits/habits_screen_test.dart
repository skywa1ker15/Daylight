import 'package:daylight/core/domain/schedule.dart';
import 'package:daylight/features/habits/presentation/habits_screen.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/harness.dart';
import 'habits_test_app.dart';

void main() {
  late Harness h;
  late HabitsTestApp app;

  setUp(() {
    h = Harness(now: DateTime(2026, 3, 11, 9)); // Wednesday
    app = HabitsTestApp(h);
  });

  tearDown(() async => h.dispose());

  testHabits('new user sees a friendly empty state that opens the editor', (tester) async {
    await app.pump(tester);
    expect(find.text('Build your first habit'), findsOneWidget);
    expect(find.text('0 of 5 active habits on the free plan'), findsOneWidget);
    await tester.tap(find.text('Create a habit'));
    await app.settle(tester);
    expect(find.text('New habit'), findsOneWidget);
  });

  testHabits('lists active habits with schedule, streak and a working check', (tester) async {
    late Habit read;
    await tester.runAsync(() async {
      read = await app.seedHabit('Read');
      await app.seedHabit('Gym', schedule: HabitSchedule.weekdays({1, 5}));
      await app.seedHabit('Run', schedule: HabitSchedule.weekly(3));
    });
    await app.pump(tester);

    expect(find.byType(HabitListRow), findsNWidgets(3));
    expect(find.text('Every day'), findsOneWidget);
    expect(find.text('Mon, Fri · Rest day today'), findsOneWidget);
    expect(find.text('3× a week · 0 of 3 this week'), findsOneWidget);

    await tester.tap(find.byKey(ValueKey('habit-check-${read.id}')));
    await app.settle(tester);
    final done = await app.db(tester, () => h.habits.watchCompletions(habitId: read.id).first);
    expect(done.single.localDate, h.today);

    await tester.tap(find.text('Read'));
    await app.settle(tester);
    expect(find.text('Current streak'), findsOneWidget);
  });

  testHabits('free limit blocks a sixth habit and explains the upgrade', (tester) async {
    await tester.runAsync(() async {
      for (var i = 0; i < 5; i++) {
        await app.seedHabit('Habit $i');
      }
    });
    await app.pump(tester);
    expect(find.text('5 of 5 active habits on the free plan'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('habits-add')));
    await app.settle(tester);
    expect(find.byKey(const ValueKey('habit-limit-sheet')), findsOneWidget);
    expect(find.textContaining('The free plan includes up to 5 active habits'), findsOneWidget);

    await tester.tap(find.text('See Daylight Plus'));
    await app.settle(tester);
    expect(find.text('stub:/premium'), findsOneWidget);
  });

  testHabits('over-limit habits stay visible after premium lapses', (tester) async {
    await tester.runAsync(() async {
      for (var i = 0; i < 7; i++) {
        await app.seedHabit('Habit $i');
      }
    });
    await app.pump(tester);
    expect(find.byKey(const ValueKey('habits-over-limit')), findsOneWidget);
    expect(find.text('All 7 habits are still here'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Habit 6'), 200);
    expect(find.text('Habit 6'), findsOneWidget);
  });

  testHabits('premium users have no limit', (tester) async {
    await tester.runAsync(() async {
      for (var i = 0; i < 5; i++) {
        await app.seedHabit('Habit $i');
      }
    });
    await app.pump(tester, premium: true);
    expect(find.text('5 active habits'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('habits-add')));
    await app.settle(tester);
    expect(find.text('New habit'), findsOneWidget);
  });

  testHabits('archived section toggles and restores a habit', (tester) async {
    late Habit old;
    await tester.runAsync(() async {
      old = await app.seedHabit('Old habit');
      await app.seedHabit('Current');
      await h.habits.archive(old.id);
    });
    await app.pump(tester);
    expect(find.text('Archived'), findsOneWidget);
    expect(find.text('Old habit'), findsNothing);

    await tester.tap(find.text('Show'));
    await app.settle(tester);
    expect(find.text('Old habit'), findsOneWidget);

    await tester.tap(find.byKey(ValueKey('restore-${old.id}')));
    await app.settle(tester);
    final restored = await app.db(tester, () => h.habits.getHabit(old.id));
    expect(restored!.isArchived, isFalse);
    expect(find.byType(HabitListRow), findsNWidgets(2));
  });

  testHabits('long-press drag reorders habits', (tester) async {
    await tester.runAsync(() async {
      await app.seedHabit('First');
      await app.seedHabit('Second');
    });
    await app.pump(tester);
    final first = tester.getCenter(find.text('First'));
    final gesture = await tester.startGesture(first);
    await tester.pump(const Duration(milliseconds: 600));
    await gesture.moveBy(const Offset(0, 120));
    await tester.pump(const Duration(milliseconds: 100));
    await gesture.moveBy(const Offset(0, 40));
    await tester.pump(const Duration(milliseconds: 100));
    await gesture.up();
    await app.settle(tester);

    final active = await app.db(tester, () => h.habits.watchActive().first);
    expect(active.map((x) => x.name), ['Second', 'First']);
  });

  testHabits('renders in dark theme', (tester) async {
    await tester.runAsync(() => app.seedHabit('Read'));
    await app.pump(tester, mode: ThemeMode.dark);
    expect(find.text('Read'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
