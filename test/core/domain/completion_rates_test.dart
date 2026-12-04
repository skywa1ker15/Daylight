import 'package:daylight/core/domain/completion_rates.dart';
import 'package:daylight/core/domain/dates.dart';
import 'package:daylight/core/domain/schedule.dart';
import 'package:flutter_test/flutter_test.dart';

final LocalDate mon = LocalDate(2026, 3, 2);
LocalDate d(int o) => mon.addDays(o);
Set<LocalDate> days(Iterable<int> o) => {for (final x in o) d(x)};
List<ScheduleVersion> v(HabitSchedule s, [int from = 0]) => [ScheduleVersion(effectiveFrom: d(from), schedule: s)];

void main() {
  const daily = HabitSchedule.daily();

  test('null when nothing was scheduled yet (created today, not done)', () {
    expect(CompletionRates.weekly(versions: v(daily, 10), createdOn: d(10), completions: {}, today: d(10)), isNull);
  });

  test('today counts only when completed', () {
    // Window days 4..10; created day 0; done 4..9, today pending.
    final pending = CompletionRates.rate(
        versions: v(daily), createdOn: d(0), completions: days([4, 5, 6, 7, 8, 9]), from: d(4), to: d(10), today: d(10));
    expect(pending, const CompletionRate(completed: 6, scheduled: 6));
    final done = CompletionRates.rate(
        versions: v(daily), createdOn: d(0), completions: days([4, 5, 6, 7, 8, 9, 10]), from: d(4), to: d(10), today: d(10));
    expect(done.value, 1.0);
  });

  test('weekly (7-day) and monthly (30-day) daily rates', () {
    final completions = days([for (var i = 0; i < 40; i += 2) i]); // every other day
    final weekly = CompletionRates.weekly(versions: v(daily), createdOn: d(0), completions: completions, today: d(39));
    // window 33..39 → done on 34,36,38 ; today (39) pending excluded → 3/6
    expect(weekly, closeTo(0.5, 1e-9));
    final monthly = CompletionRates.monthly(versions: v(daily), createdOn: d(0), completions: completions, today: d(39));
    // window 10..39 → 15 done of 29 scheduled (today excluded)
    expect(monthly, closeTo(15 / 29, 1e-9));
  });

  test('weekdays: only scheduled days count; unscheduled completions ignored', () {
    final r = CompletionRates.rate(
      versions: v(HabitSchedule.weekdays({1, 3, 5})),
      createdOn: d(0),
      completions: days([0, 1, 2, 3]), // Mon, Tue(rest), Wed, Thu(rest)
      from: d(0),
      to: d(6),
      today: d(6),
    );
    expect(r, const CompletionRate(completed: 2, scheduled: 3));
  });

  test('window clipped to creation date', () {
    final r = CompletionRates.rate(
        versions: v(daily, 5), createdOn: d(5), completions: days([5, 6]), from: d(0), to: d(6), today: d(6));
    expect(r, const CompletionRate(completed: 2, scheduled: 2));
  });

  test('archived habits stop expecting occurrences from the archive date', () {
    final r = CompletionRates.rate(
      versions: v(daily),
      createdOn: d(0),
      completions: days([0, 1, 2]),
      from: d(0),
      to: d(13),
      today: d(13),
      archivedOn: d(3),
    );
    expect(r, const CompletionRate(completed: 3, scheduled: 3));
  });

  test('weekly-target: past weeks expect the target, current week only progress', () {
    final thrice = HabitSchedule.weekly(3);
    // Week 1 (0..6): 2 done; week 2 (7..13): 4 done (capped at 3); week 3 (14..): 1 done, today = 15.
    final r = CompletionRates.rate(
      versions: v(thrice),
      createdOn: d(0),
      completions: days([1, 3, 7, 8, 9, 10, 14]),
      from: d(0),
      to: d(15),
      today: d(15),
    );
    expect(r, const CompletionRate(completed: 2 + 3 + 1, scheduled: 3 + 3 + 1));
  });

  test('weekly-target partial first week caps the target by available days', () {
    final r = CompletionRates.rate(
      versions: v(HabitSchedule.weekly(3), 5),
      createdOn: d(5),
      completions: days([5]),
      from: d(0),
      to: d(8),
      today: d(8),
    );
    // Week 1: only Sat+Sun existed → target 2, 1 done. Week 2 in progress, 0 done.
    expect(r, const CompletionRate(completed: 1, scheduled: 2));
  });

  test('mixed versions: weekdays then weekly target', () {
    final versions = [
      ScheduleVersion(effectiveFrom: d(0), schedule: HabitSchedule.weekdays({1, 2, 3, 4, 5, 6, 7})),
      ScheduleVersion(effectiveFrom: d(7), schedule: HabitSchedule.weekly(2)),
    ];
    final r = CompletionRates.rate(
      versions: versions,
      createdOn: d(0),
      completions: days([0, 1, 2, 3, 4, 5, 6, 8]),
      from: d(0),
      to: d(13),
      today: d(14),
    );
    expect(r, const CompletionRate(completed: 7 + 1, scheduled: 7 + 2));
  });

  test('CompletionRate arithmetic', () {
    const a = CompletionRate(completed: 1, scheduled: 2);
    const b = CompletionRate(completed: 2, scheduled: 2);
    expect(a + b, const CompletionRate(completed: 3, scheduled: 4));
    expect(CompletionRate.empty.value, isNull);
  });
}
