import 'package:daylight/core/domain/schedule.dart';
import 'package:daylight/core/errors/app_exception.dart';
import 'package:daylight/core/services/entitlement_providers.dart';
import 'package:daylight/features/habits/application/habit_form.dart';
import 'package:daylight/features/habits/application/habits_controller.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../shared/harness.dart';

void main() {
  late Harness h;
  late ProviderContainer container;

  ProviderContainer make({bool premium = false}) => ProviderContainer(overrides: [
        databaseProvider.overrideWithValue(h.db),
        clockProvider.overrideWithValue(h.clock),
        premiumProvider.overrideWithValue(premium),
      ]);

  setUp(() {
    h = Harness(now: DateTime(2026, 3, 11, 9));
    container = make();
  });

  tearDown(() async {
    container.dispose();
    await h.dispose();
  });

  HabitsController controller() => container.read(habitsControllerProvider);

  test('create validates the form before touching the database', () async {
    await expectLater(
      controller().create(const HabitForm(name: '  ')),
      throwsA(isA<ValidationException>().having((e) => e.field, 'field', 'name')),
    );
    expect(await h.habits.countActive(), 0);
    final habit = await controller().create(const HabitForm(name: ' Read ', reminderEnabled: true));
    expect(habit.name, 'Read');
    expect(habit.reminderMinutes, kDefaultHabitReminderMinutes);
  });

  test('free plan is limited to 5 active habits; premium is not', () async {
    for (var i = 0; i < 5; i++) {
      await controller().create(HabitForm(name: 'H$i'));
    }
    expect((await controller().checkNewHabit()).blocked, isTrue);
    await expectLater(controller().create(const HabitForm(name: 'Sixth')), throwsA(isA<LimitReachedException>()));

    final premium = make(premium: true);
    addTearDown(premium.dispose);
    expect((await premium.read(habitsControllerProvider).checkNewHabit()).allowed, isTrue);
    await premium.read(habitsControllerProvider).create(const HabitForm(name: 'Sixth'));
    expect(await h.habits.countActive(), 6);
  });

  test('a schedule change creates a new version and keeps history', () async {
    final habit = await controller().create(const HabitForm(name: 'Gym'));
    h.advanceDays(3);
    container.dispose();
    container = make();
    final form = HabitForm.fromHabit(habit)
        .copyWith(scheduleType: ScheduleType.weekdays, weekdays: {1, 3, 5}, name: 'Gym time');
    final saved = await controller().update(habit, form);
    expect(saved.name, 'Gym time');
    expect(saved.schedule, HabitSchedule.weekdays({1, 3, 5}));
    final versions = await h.habits.scheduleVersions(habit.id);
    expect(versions.length, 2);
    expect(versions.first.schedule, const HabitSchedule.daily());
    expect(versions.last.effectiveFrom, h.today);
  });

  test('completions can only change within the last 7 days', () async {
    final habit = await controller().create(const HabitForm(name: 'Read'));
    final today = h.today;
    await controller().setDone(habit.id, today.addDays(-6), true);
    await expectLater(
      controller().setDone(habit.id, today.addDays(-7), true),
      throwsA(isA<InvalidStateException>()),
    );
    await expectLater(
      controller().setDone(habit.id, today.addDays(1), true),
      throwsA(isA<ValidationException>()),
    );
    await controller().setDoneToday(habit.id, true);
    final dates = (await h.habits.watchCompletions(habitId: habit.id).first).map((c) => c.localDate).toSet();
    expect(dates, {today, today.addDays(-6)});
    await controller().setDoneToday(habit.id, false);
    expect((await h.habits.watchCompletions(habitId: habit.id).first).length, 1);
  });

  test('archive frees a slot; unarchive respects the limit', () async {
    final habits = [for (var i = 0; i < 5; i++) await controller().create(HabitForm(name: 'H$i'))];
    await controller().archive(habits.first.id);
    await controller().create(const HabitForm(name: 'New'));
    await expectLater(controller().unarchive(habits.first.id), throwsA(isA<LimitReachedException>()));
    await controller().archive(habits[1].id);
    await controller().unarchive(habits.first.id);
    expect((await h.habits.getHabit(habits.first.id))!.isArchived, isFalse);
  });
}
