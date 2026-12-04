import 'package:daylight/core/domain/dates.dart';
import 'package:daylight/core/domain/schedule.dart';
import 'package:daylight/core/domain/streak_calculator.dart';
import 'package:daylight/core/errors/app_exception.dart';
import 'package:daylight/shared/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

void main() {
  late Harness h;
  setUp(() => h = Harness());
  tearDown(() => h.dispose());

  HabitDraft draft(String name, {HabitSchedule schedule = const HabitSchedule.daily()}) =>
      HabitDraft(name: name, icon: 'book', color: 0xFFF2A93B, schedule: schedule);

  group('creation & validation', () {
    test('creates a habit with trimmed name, first schedule version and sync entries', () async {
      final habit = await h.habits.create(
        const HabitDraft(name: '  Read  ', description: '   ', icon: 'book', color: 1, reminderMinutes: 480),
        isPremium: false,
      );
      expect(habit.name, 'Read');
      expect(habit.description, isNull);
      expect(habit.reminderMinutes, 480);
      expect(habit.userId, 'local');
      final versions = await h.habits.scheduleVersions(habit.id);
      expect(versions.single.effectiveFrom, h.today);
      expect(await h.queued('habits'), {habit.id});
      expect(await h.queued('habit_schedule_versions'), hasLength(1));
      expect(await h.habits.watchActive().first, [habit]);
    });

    test('rejects empty and too long names, long descriptions, bad schedules and times', () async {
      expect(() => h.habits.create(draft('  '), isPremium: false), throwsA(isA<ValidationException>()));
      expect(() => h.habits.create(draft('x' * 61), isPremium: false), throwsA(isA<ValidationException>()));
      expect(
        () => h.habits.create(draft('ok').copyWith(description: 'x' * 281), isPremium: false),
        throwsA(isA<ValidationException>()),
      );
      expect(() => h.habits.create(draft('ok', schedule: HabitSchedule.weekdays({})), isPremium: false),
          throwsA(isA<ValidationException>().having((e) => e.field, 'field', 'schedule')));
      expect(() => h.habits.create(draft('ok', schedule: HabitSchedule.weekly(0)), isPremium: false),
          throwsA(isA<ValidationException>()));
      expect(() => h.habits.create(draft('ok').copyWith(reminderMinutes: 2000), isPremium: false),
          throwsA(isA<ValidationException>()));
      expect(await h.habits.countActive(), 0);
    });

    test('free plan is limited to 5 active habits; premium is unlimited', () async {
      for (var i = 0; i < 5; i++) {
        await h.habits.create(draft('H$i'), isPremium: false);
      }
      await expectLater(
        h.habits.create(draft('H6'), isPremium: false),
        throwsA(isA<LimitReachedException>().having((e) => e.limit, 'limit', 5)),
      );
      expect(await h.habits.countActive(), 5);
      await h.habits.create(draft('H6'), isPremium: true);
      expect(await h.habits.countActive(), 6);
    });

    test('archived habits free a slot; unarchive respects the limit', () async {
      final habits = [for (var i = 0; i < 5; i++) await h.habits.create(draft('H$i'), isPremium: false)];
      await h.habits.archive(habits.first.id);
      expect(await h.habits.countActive(), 4);
      await h.habits.create(draft('New'), isPremium: false);
      await expectLater(h.habits.unarchive(habits.first.id, isPremium: false), throwsA(isA<LimitReachedException>()));
      await h.habits.unarchive(habits.first.id, isPremium: true);
      expect(await h.habits.countActive(), 6);
      // Over limit after expiry: existing habits stay editable.
      final edited = await h.habits.update(habits[1].copyWith(name: 'Renamed'));
      expect(edited.name, 'Renamed');
    });

    test('sort order appends and reorder persists', () async {
      final a = await h.habits.create(draft('A'), isPremium: false);
      final b = await h.habits.create(draft('B'), isPremium: false);
      final c = await h.habits.create(draft('C'), isPremium: false);
      expect((await h.habits.watchActive().first).map((x) => x.name), ['A', 'B', 'C']);
      await h.habits.reorder([c.id, a.id, b.id]);
      expect((await h.habits.watchActive().first).map((x) => x.name), ['C', 'A', 'B']);
    });
  });

  group('archive / delete', () {
    test('archive hides from active, shows in archived; delete soft-deletes everything', () async {
      final habit = await h.habits.create(draft('Read'), isPremium: false);
      await h.habits.complete(habit.id, h.today);
      await h.habits.archive(habit.id);
      expect(await h.habits.watchActive().first, isEmpty);
      expect((await h.habits.watchArchived().first).single.id, habit.id);
      await expectLater(h.habits.complete(habit.id, h.today), throwsA(isA<InvalidStateException>()));

      await h.habits.delete(habit.id);
      expect(await h.habits.watchArchived().first, isEmpty);
      expect(await h.habits.watchHabit(habit.id).first, isNull);
      final completionRow = await h.db.select(h.db.habitCompletions).getSingle();
      expect(completionRow.deletedAt, isNotNull);
      final versionRows = await h.db.select(h.db.habitScheduleVersions).get();
      expect(versionRows.every((v) => v.deletedAt != null), isTrue);
      expect(await h.queued('habit_completions'), {completionRow.id});
      await expectLater(h.habits.complete(habit.id, h.today), throwsA(isA<NotFoundException>()));
    });
  });

  group('completion / undo / revive', () {
    test('complete is idempotent, undo tombstones, re-complete revives the same row', () async {
      final habit = await h.habits.create(draft('Read'), isPremium: false);
      final c1 = await h.habits.complete(habit.id, h.today);
      final again = await h.habits.complete(habit.id, h.today);
      expect(again.id, c1.id);
      expect(await h.habits.watchCompletions(habitId: habit.id).first, hasLength(1));

      await h.habits.uncomplete(habit.id, h.today);
      expect(await h.habits.watchCompletions(habitId: habit.id).first, isEmpty);
      final tomb = await h.db.select(h.db.habitCompletions).getSingle();
      expect(tomb.deletedAt, isNotNull);

      h.clock.advance(const Duration(minutes: 5));
      final revived = await h.habits.complete(habit.id, h.today);
      expect(revived.id, c1.id);
      final rows = await h.db.select(h.db.habitCompletions).get();
      expect(rows, hasLength(1));
      expect(rows.single.deletedAt, isNull);
      expect(rows.single.dirty, isTrue);
    });

    test('toggle flips state', () async {
      final habit = await h.habits.create(draft('Read'), isPremium: false);
      expect(await h.habits.toggle(habit.id, h.today), isTrue);
      expect(await h.habits.toggle(habit.id, h.today), isFalse);
      expect(await h.habits.toggle(habit.id, h.today), isTrue);
    });

    test('future dates are rejected; past dates allowed', () async {
      final habit = await h.habits.create(draft('Read'), isPremium: false);
      await expectLater(h.habits.complete(habit.id, h.today.addDays(1)), throwsA(isA<ValidationException>()));
      await h.habits.complete(habit.id, h.today.addDays(-1));
    });

    test('completion keeps the local date it was recorded with', () async {
      final habit = await h.habits.create(draft('Read'), isPremium: false);
      h.clock.set(DateTime(2026, 3, 11, 23, 59));
      await h.habits.complete(habit.id, h.today);
      h.clock.set(DateTime(2026, 3, 12, 0, 1));
      final list = await h.habits.watchCompletions(habitId: habit.id).first;
      expect(list.single.localDate, LocalDate(2026, 3, 11));
    });

    test('watchCompletions filters by range', () async {
      final habit = await h.habits.create(draft('Read'), isPremium: false);
      for (var i = 0; i < 5; i++) {
        await h.habits.complete(habit.id, h.today.addDays(-i));
      }
      final ranged =
          await h.habits.watchCompletions(habitId: habit.id, from: h.today.addDays(-2), to: h.today.addDays(-1)).first;
      expect(ranged.map((c) => c.localDate), [h.today.addDays(-1), h.today.addDays(-2)]);
    });
  });

  group('day status & streaks', () {
    test('today status reports due/done/streak from stored data', () async {
      final habit = await h.habits.create(draft('Read'), isPremium: false);
      var status = (await h.habits.loadDayStatuses(h.today)).single;
      expect(status.isDue, isTrue);
      expect(status.isDone, isFalse);
      expect(status.streak.current, 0);

      await h.habits.complete(habit.id, h.today);
      status = (await h.habits.loadDayStatuses(h.today)).single;
      expect(status.isDone, isTrue);
      expect(status.streak.current, 1);

      // Next days.
      h.advanceDays(1);
      status = (await h.habits.loadDayStatuses(h.today)).single;
      expect(status.isDone, isFalse);
      expect(status.streak.current, 1, reason: 'today pending does not break');
      h.advanceDays(1);
      status = (await h.habits.loadDayStatuses(h.today)).single;
      expect(status.streak.current, 0, reason: 'missed yesterday');
      expect(status.streak.longest, 1);
    });

    test('weekly-target habit is due until the weekly target is met', () async {
      // 2026-03-09 is Monday.
      h.clock.set(DateTime(2026, 3, 9, 9));
      final habit = await h.habits.create(draft('Gym', schedule: HabitSchedule.weekly(2)), isPremium: false);
      await h.habits.complete(habit.id, h.today);
      h.advanceDays(1);
      var s = (await h.habits.loadDayStatuses(h.today)).single;
      expect(s.isDue, isTrue);
      expect(s.remainingThisWeek, 1);
      await h.habits.complete(habit.id, h.today);
      s = (await h.habits.loadDayStatuses(h.today)).single;
      expect(s.isDue, isTrue, reason: 'completed today stays visible as done');
      expect(s.streak.unit, StreakUnit.weeks);
      expect(s.streak.current, 1);
      h.advanceDays(1);
      s = (await h.habits.loadDayStatuses(h.today)).single;
      expect(s.isDue, isFalse, reason: 'target met for the week');
    });

    test('weekday habit not due on rest days', () async {
      // Wednesday 2026-03-11; schedule Mon only.
      await h.habits.create(draft('Plan', schedule: HabitSchedule.weekdays({1})), isPremium: false);
      expect((await h.habits.loadDayStatuses(h.today)).single.isDue, isFalse);
    });

    test('watchDayStatuses emits on changes', () async {
      final habit = await h.habits.create(draft('Read'), isPremium: false);
      final stream = h.habits.watchDayStatuses(h.today);
      final expectation = expectLater(
        stream.map((l) => l.single.isDone),
        emitsThrough(true),
      );
      await h.habits.complete(habit.id, h.today);
      await expectation;
    });
  });

  group('schedule versions', () {
    test('changing the schedule creates a version; history keeps the old one', () async {
      final habit = await h.habits.create(draft('Read'), isPremium: false);
      h.advanceDays(3);
      await h.habits.updateSchedule(habit.id, HabitSchedule.weekdays({1, 3, 5}));
      final versions = await h.habits.scheduleVersions(habit.id);
      expect(versions, hasLength(2));
      expect(versions.first.schedule, const HabitSchedule.daily());
      expect(versions.last.schedule, HabitSchedule.weekdays({1, 3, 5}));
      expect(versions.last.effectiveFrom, h.today);
      expect((await h.habits.getHabit(habit.id))!.schedule, HabitSchedule.weekdays({1, 3, 5}));
    });

    test('same-day changes update the version; reverting collapses it', () async {
      final habit = await h.habits.create(draft('Read'), isPremium: false);
      h.advanceDays(2);
      await h.habits.updateSchedule(habit.id, HabitSchedule.weekdays({1}));
      await h.habits.updateSchedule(habit.id, HabitSchedule.weekdays({2}));
      expect(await h.habits.scheduleVersions(habit.id), hasLength(2));
      await h.habits.updateSchedule(habit.id, const HabitSchedule.daily());
      expect(await h.habits.scheduleVersions(habit.id), hasLength(1));
    });

    test('changing on the creation day replaces the first version', () async {
      final habit = await h.habits.create(draft('Read'), isPremium: false);
      await h.habits.updateSchedule(habit.id, HabitSchedule.weekly(3));
      final versions = await h.habits.scheduleVersions(habit.id);
      expect(versions.single.schedule, HabitSchedule.weekly(3));
    });

    test('future effective dates rejected; dates before creation clamp to creation', () async {
      final habit = await h.habits.create(draft('Read'), isPremium: false);
      await expectLater(
        h.habits.updateSchedule(habit.id, HabitSchedule.weekly(2), effectiveFrom: h.today.addDays(1)),
        throwsA(isA<ValidationException>()),
      );
      await h.habits.updateSchedule(habit.id, HabitSchedule.weekly(2), effectiveFrom: h.today.addDays(-10));
      final versions = await h.habits.scheduleVersions(habit.id);
      expect(versions.single.effectiveFrom, h.today);
    });

    test('update() with a new schedule records a version', () async {
      final habit = await h.habits.create(draft('Read'), isPremium: false);
      h.advanceDays(1);
      await h.habits.update(habit.copyWith(schedule: HabitSchedule.weekly(4), name: 'Read more'));
      expect(await h.habits.scheduleVersions(habit.id), hasLength(2));
      expect((await h.habits.getHabit(habit.id))!.name, 'Read more');
    });

    test('streak respects the schedule version in effect each day', () async {
      // Created Mon 2026-03-02 daily; from Mon 03-09 only Mondays.
      h.clock.set(DateTime(2026, 3, 2, 9));
      final habit = await h.habits.create(draft('Read'), isPremium: false);
      h.clock.set(DateTime(2026, 3, 9, 9));
      for (var i = 0; i < 7; i++) {
        await h.habits.complete(habit.id, LocalDate(2026, 3, 2).addDays(i));
      }
      await h.habits.updateSchedule(habit.id, HabitSchedule.weekdays({1}));
      await h.habits.complete(habit.id, h.today);
      h.clock.set(DateTime(2026, 3, 15, 9)); // Sunday, rest days since Monday
      final stats = await h.habits.watchStats(habit.id, h.today).first;
      expect(stats!.streak.current, 8);
      expect(stats.totalCompletions, 8);
      expect(stats.isScheduledOn(LocalDate(2026, 3, 4)), isTrue);
      expect(stats.isScheduledOn(LocalDate(2026, 3, 11)), isFalse);
    });
  });

  test('histories include archived habits with archive date', () async {
    final a = await h.habits.create(draft('A'), isPremium: false);
    await h.habits.create(draft('B'), isPremium: false);
    await h.habits.complete(a.id, h.today);
    await h.habits.archive(a.id);
    final histories = await h.habits.loadHistories();
    expect(histories, hasLength(2));
    final ha = histories.firstWhere((x) => x.habitId == a.id);
    expect(ha.archivedOn, h.today);
    expect(ha.completions, {h.today});
    expect(await h.habits.loadHistories(includeArchived: false), hasLength(1));
  });
}
