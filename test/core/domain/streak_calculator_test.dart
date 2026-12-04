import 'package:daylight/core/domain/dates.dart';
import 'package:daylight/core/domain/schedule.dart';
import 'package:daylight/core/domain/streak_calculator.dart';
import 'package:flutter_test/flutter_test.dart';

// 2026-03-02 is a Monday.
final LocalDate mon = LocalDate(2026, 3, 2);
LocalDate d(int offset) => mon.addDays(offset);
Set<LocalDate> days(Iterable<int> offsets) => {for (final o in offsets) d(o)};
List<ScheduleVersion> v(HabitSchedule s, [int from = 0]) => [ScheduleVersion(effectiveFrom: d(from), schedule: s)];
Iterable<int> span(int from, int toInclusive) sync* {
  for (var i = from; i <= toInclusive; i++) {
    yield i;
  }
}

HabitStreak compute({
  required List<ScheduleVersion> versions,
  int createdOn = 0,
  required Set<LocalDate> completions,
  required int today,
  int? archivedOn,
}) =>
    StreakCalculator.compute(
      versions: versions,
      createdOn: d(createdOn),
      completions: completions,
      today: d(today),
      archivedOn: archivedOn == null ? null : d(archivedOn),
    );

void main() {
  const daily = HabitSchedule.daily();

  group('daily habits', () {
    test('no completions → zero streak in days', () {
      final s = compute(versions: v(daily), completions: {}, today: 10);
      expect(s, const HabitStreak(current: 0, longest: 0, unit: StreakUnit.days));
    });

    test('consecutive days including today', () {
      final s = compute(versions: v(daily), completions: days(span(6, 10)), today: 10);
      expect(s.current, 5);
      expect(s.longest, 5);
    });

    test('today pending does not break the streak', () {
      final s = compute(versions: v(daily), completions: days(span(5, 9)), today: 10);
      expect(s.current, 5);
    });

    test('a missed day before today breaks the streak', () {
      // done 0..4, missed 5, done 6..9; today 10 pending.
      final s = compute(versions: v(daily), completions: days([...span(0, 4), ...span(6, 9)]), today: 10);
      expect(s.current, 4);
      expect(s.longest, 5);
    });

    test('missed yesterday and today pending → 0', () {
      final s = compute(versions: v(daily), completions: days(span(0, 8)), today: 10);
      expect(s.current, 0);
      expect(s.longest, 9);
    });

    test('missed yesterday but done today → 1', () {
      final s = compute(versions: v(daily), completions: days([...span(0, 8), 10]), today: 10);
      expect(s.current, 1);
    });

    test('days before creation are ignored (incl. completions)', () {
      // Created on day 5; completions on days 0..10 (0..4 predate creation).
      final s = compute(versions: v(daily, 5), createdOn: 5, completions: days(span(0, 10)), today: 10);
      expect(s.current, 6);
      expect(s.longest, 6);
    });

    test('created today with nothing done → 0, not broken', () {
      final s = compute(versions: v(daily, 10), createdOn: 10, completions: {}, today: 10);
      expect(s.current, 0);
    });

    test('future completions are ignored', () {
      final s = compute(versions: v(daily), completions: days([8, 9, 11, 12, 13]), today: 10);
      expect(s.current, 2);
      expect(s.longest, 2);
    });

    test('long gaps keep the longest run but reset current', () {
      final s = compute(versions: v(daily), completions: days(span(0, 29)), today: 400);
      expect(s.current, 0);
      expect(s.longest, 30);
    });

    test('streak across a DST transition counts every calendar day', () {
      final start = LocalDate(2026, 3, 25); // EU DST starts 2026-03-29
      final completions = {for (var i = 0; i < 10; i++) start.addDays(i)};
      final s = StreakCalculator.compute(
        versions: [ScheduleVersion(effectiveFrom: start, schedule: daily)],
        createdOn: start,
        completions: completions,
        today: start.addDays(9),
      );
      expect(s.current, 10);
    });

    test('empty version list falls back to daily', () {
      final s = compute(versions: const [], completions: days(span(8, 10)), today: 10);
      expect(s.current, 3);
    });
  });

  group('weekday habits (rest days)', () {
    final mwf = HabitSchedule.weekdays({1, 3, 5});

    test('non-scheduled days are rest days', () {
      // Two weeks of Mon/Wed/Fri; today is Sunday of week 2.
      final s = compute(versions: v(mwf), completions: days([0, 2, 4, 7, 9, 11]), today: 13);
      expect(s.current, 6);
      expect(s.unit, StreakUnit.days);
    });

    test('completions on non-scheduled days neither extend nor break', () {
      final s = compute(versions: v(mwf), completions: days([0, 1, 2, 3, 4, 5, 6]), today: 6);
      expect(s.current, 3);
      expect(s.longest, 3);
    });

    test('missing a scheduled day breaks even if an unscheduled day was done', () {
      // Mon done, Tue done (rest), Wed missed, Fri done; today Sat.
      final s = compute(versions: v(mwf), completions: days([0, 1, 4]), today: 5);
      expect(s.current, 1);
      expect(s.longest, 1);
    });

    test('today unscheduled: streak shows through last scheduled day', () {
      final s = compute(versions: v(mwf), completions: days([0, 2, 4]), today: 5);
      expect(s.current, 3);
    });

    test('today scheduled and pending does not break', () {
      final s = compute(versions: v(mwf), completions: days([0, 2, 4]), today: 7);
      expect(s.current, 3);
    });
  });

  group('weekly-target habits', () {
    final thrice = HabitSchedule.weekly(3);

    test('counts consecutive weeks meeting the target', () {
      final s = compute(versions: v(thrice), completions: days([0, 1, 2, 7, 9, 13, 15, 16, 20]), today: 20);
      expect(s.unit, StreakUnit.weeks);
      expect(s.current, 3);
      expect(s.longest, 3);
    });

    test('current week in progress neither counts nor breaks', () {
      // Weeks 1 and 2 met; week 3 (days 14..20) has 1 completion, today is Wed of week 3.
      final s = compute(versions: v(thrice), completions: days([0, 1, 2, 7, 8, 9, 14]), today: 16);
      expect(s.current, 2);
    });

    test('current week counts once the target is met', () {
      final s = compute(versions: v(thrice), completions: days([0, 1, 2, 7, 8, 9, 14, 15, 16]), today: 16);
      expect(s.current, 3);
    });

    test('a past week below target breaks the streak', () {
      // Week 1 met, week 2 only 2 of 3, week 3 met.
      final s = compute(versions: v(thrice), completions: days([0, 1, 2, 7, 8, 14, 15, 16]), today: 20);
      expect(s.current, 1);
      expect(s.longest, 1);
    });

    test('Sunday with unmet target still does not break (week in progress)', () {
      final s = compute(versions: v(thrice), completions: days([0, 1, 2, 7, 8]), today: 13);
      expect(s.current, 1);
    });

    test('partial first week only requires the remaining days', () {
      // Created Saturday (day 5) with target 3: only 2 days remain that week.
      final s = compute(
        versions: v(thrice, 5),
        createdOn: 5,
        completions: days([5, 6, 7, 8, 9]),
        today: 9,
      );
      expect(s.current, 2);
    });

    test('several completions on one day count once (set of dates)', () {
      final s = compute(versions: v(HabitSchedule.weekly(1)), completions: days([0, 7, 14]), today: 14);
      expect(s.current, 3);
    });

    test('long gap in weeks', () {
      final s = compute(versions: v(HabitSchedule.weekly(1)), completions: days([0, 7, 14, 21]), today: 70);
      expect(s.current, 0);
      expect(s.longest, 4);
    });
  });

  group('schedule versions', () {
    test('changes within the same unit carry the streak over', () {
      // Daily for week 1, then weekdays Mon/Wed/Fri from day 7.
      final versions = [
        ScheduleVersion(effectiveFrom: d(0), schedule: daily),
        ScheduleVersion(effectiveFrom: d(7), schedule: HabitSchedule.weekdays({1, 3, 5})),
      ];
      final s = compute(versions: versions, completions: days([...span(0, 6), 7, 9, 11]), today: 13);
      expect(s.current, 10);
    });

    test('each day is evaluated against the version in effect that day', () {
      // Weekdays Mon only in week 1; daily from day 7. Day 3 (Thu) was a rest
      // day under the old schedule, so not doing it must not break.
      final versions = [
        ScheduleVersion(effectiveFrom: d(0), schedule: HabitSchedule.weekdays({1})),
        ScheduleVersion(effectiveFrom: d(7), schedule: daily),
      ];
      final s = compute(versions: versions, completions: days([0, 7, 8, 9]), today: 9);
      expect(s.current, 4);
    });

    test('switching to a weekly target changes the unit and restarts the run', () {
      final versions = [
        ScheduleVersion(effectiveFrom: d(0), schedule: daily),
        ScheduleVersion(effectiveFrom: d(7), schedule: HabitSchedule.weekly(2)),
      ];
      final s = compute(versions: versions, completions: days([...span(0, 6), 7, 8, 14, 15]), today: 16);
      expect(s.unit, StreakUnit.weeks);
      expect(s.current, 2);
    });

    test('switching back to daily measures days only from the switch', () {
      final versions = [
        ScheduleVersion(effectiveFrom: d(0), schedule: HabitSchedule.weekly(1)),
        ScheduleVersion(effectiveFrom: d(14), schedule: daily),
      ];
      final s = compute(versions: versions, completions: days([0, 7, 14, 15, 16]), today: 16);
      expect(s.unit, StreakUnit.days);
      expect(s.current, 3);
    });
  });

  group('archived habits', () {
    test('streak is frozen at the archive date, not broken afterwards', () {
      final s = compute(versions: v(daily), completions: days(span(0, 9)), today: 30, archivedOn: 9);
      expect(s.current, 10);
    });

    test('archive day pending does not break', () {
      final s = compute(versions: v(daily), completions: days(span(0, 8)), today: 30, archivedOn: 9);
      expect(s.current, 9);
    });
  });
}
