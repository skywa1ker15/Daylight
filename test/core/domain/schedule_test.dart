import 'package:daylight/core/domain/dates.dart';
import 'package:daylight/core/domain/schedule.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final mon = LocalDate(2026, 3, 9);

  test('daily is scheduled every day', () {
    const s = HabitSchedule.daily();
    for (var i = 0; i < 7; i++) {
      expect(s.isScheduledOn(mon.addDays(i)), isTrue);
    }
    expect(s.weekdayMask, kAllWeekdaysMask);
    expect(s.occurrencesPerWeek, 7);
    expect(s.label, 'Every day');
  });

  test('weekdays only on selected days', () {
    final s = HabitSchedule.weekdays({1, 3, 5});
    expect([for (var i = 0; i < 7; i++) s.isScheduledOn(mon.addDays(i))],
        [true, false, true, false, true, false, false]);
    expect(s.weekdayMask, 0x15);
    expect(s.occurrencesPerWeek, 3);
    expect(s.label, 'Mon, Wed, Fri');
    expect(HabitSchedule.weekdays({1, 2, 3, 4, 5}).label, 'Weekdays');
    expect(HabitSchedule.weekdays({6, 7}).label, 'Weekends');
  });

  test('weekly target is flexible (every day eligible)', () {
    final s = HabitSchedule.weekly(3);
    expect(s.isScheduledOn(mon), isTrue);
    expect(s.isScheduledOn(mon.addDays(6)), isTrue);
    expect(s.occurrencesPerWeek, 3);
    expect(s.label, '3× a week');
    expect(HabitSchedule.weekly(1).label, 'Once a week');
  });

  test('mask round trip and fromMask', () {
    expect(HabitSchedule.weekdaysFromMask(HabitSchedule.maskFromWeekdays({2, 4, 7})), {2, 4, 7});
    expect(
      HabitSchedule.fromMask(type: ScheduleType.weekdays, weekdayMask: 0x15),
      HabitSchedule.weekdays({1, 3, 5}),
    );
    expect(HabitSchedule.fromMask(type: ScheduleType.weekly, weekdayMask: 0x7F, weeklyTarget: 4),
        HabitSchedule.weekly(4));
    expect(HabitSchedule.fromMask(type: ScheduleType.daily, weekdayMask: 0), const HabitSchedule.daily());
    expect(ScheduleType.fromName('weekly'), ScheduleType.weekly);
    expect(ScheduleType.fromName('bogus'), ScheduleType.daily);
  });

  test('validity', () {
    expect(const HabitSchedule.daily().isValid, isTrue);
    expect(HabitSchedule.weekdays({}).isValid, isFalse);
    expect(HabitSchedule.weekdays({8}).isValid, isFalse);
    expect(HabitSchedule.weekly(0).isValid, isFalse);
    expect(HabitSchedule.weekly(8).isValid, isFalse);
    expect(HabitSchedule.weekly(7).isValid, isTrue);
  });

  test('ScheduleTimeline picks the version in effect', () {
    final t = ScheduleTimeline([
      ScheduleVersion(effectiveFrom: LocalDate(2026, 3, 10), schedule: HabitSchedule.weekdays({1})),
      ScheduleVersion(effectiveFrom: LocalDate(2026, 3, 1), schedule: const HabitSchedule.daily()),
      ScheduleVersion(effectiveFrom: LocalDate(2026, 3, 20), schedule: HabitSchedule.weekly(2)),
    ]);
    expect(t.scheduleOn(LocalDate(2026, 2, 1)), const HabitSchedule.daily()); // before first → first
    expect(t.scheduleOn(LocalDate(2026, 3, 9)), const HabitSchedule.daily());
    expect(t.scheduleOn(LocalDate(2026, 3, 10)), HabitSchedule.weekdays({1}));
    expect(t.scheduleOn(LocalDate(2026, 3, 19)), HabitSchedule.weekdays({1}));
    expect(t.scheduleOn(LocalDate(2026, 3, 20)), HabitSchedule.weekly(2));
    expect(t.scheduleOn(LocalDate(2027, 1, 1)), HabitSchedule.weekly(2));
    expect(ScheduleTimeline(const []).scheduleOn(LocalDate(2026, 1, 1)), isNull);
  });
}
