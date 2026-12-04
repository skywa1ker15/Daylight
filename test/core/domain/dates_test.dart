import 'package:daylight/core/domain/dates.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('LocalDate', () {
    test('equality, hashCode and compareTo', () {
      expect(LocalDate(2026, 3, 1), LocalDate(2026, 3, 1));
      expect(LocalDate(2026, 3, 1).hashCode, LocalDate(2026, 3, 1).hashCode);
      expect(LocalDate(2026, 3, 1).compareTo(LocalDate(2026, 3, 2)), lessThan(0));
      expect(LocalDate(2026, 3, 2) > LocalDate(2026, 3, 1), isTrue);
    });

    test('normalises out-of-range fields like DateTime', () {
      expect(LocalDate(2026, 13, 1), LocalDate(2027, 1, 1));
      expect(LocalDate(2026, 3, 0), LocalDate(2026, 2, 28));
    });

    test('addDays crosses month, year and leap day boundaries', () {
      expect(LocalDate(2028, 2, 28).addDays(1), LocalDate(2028, 2, 29));
      expect(LocalDate(2028, 2, 29).addDays(1), LocalDate(2028, 3, 1));
      expect(LocalDate(2026, 12, 31).addDays(1), LocalDate(2027, 1, 1));
      expect(LocalDate(2027, 1, 1).addDays(-1), LocalDate(2026, 12, 31));
      expect(LocalDate(2026, 1, 1).addDays(365), LocalDate(2027, 1, 1));
    });

    test('day arithmetic is immune to DST transitions', () {
      // EU DST starts 2026-03-29, US 2026-03-08; ends 2026-10-25 / 2026-11-01.
      for (final d in [LocalDate(2026, 3, 29), LocalDate(2026, 3, 8), LocalDate(2026, 10, 25), LocalDate(2026, 11, 1)]) {
        expect(d.addDays(-1).daysUntil(d.addDays(1)), 2);
        expect(d.addDays(1), isNot(d));
      }
      final start = LocalDate(2026, 1, 1);
      final dates = LocalDate.range(start, LocalDate(2026, 12, 31)).toList();
      expect(dates.length, 365);
      expect(dates.toSet().length, 365);
    });

    test('weekday, startOfWeek (Monday) and endOfWeek (Sunday)', () {
      final wed = LocalDate(2026, 3, 11);
      expect(wed.weekday, DateTime.wednesday);
      expect(wed.startOfWeek(), LocalDate(2026, 3, 9));
      expect(wed.endOfWeek(), LocalDate(2026, 3, 15));
      expect(LocalDate(2026, 3, 9).startOfWeek(), LocalDate(2026, 3, 9));
      expect(LocalDate(2026, 3, 15).startOfWeek(), LocalDate(2026, 3, 9));
    });

    test('daysUntil', () {
      expect(LocalDate(2026, 3, 1).daysUntil(LocalDate(2026, 3, 31)), 30);
      expect(LocalDate(2026, 3, 31).daysUntil(LocalDate(2026, 3, 1)), -30);
    });

    test('ISO round trip and parse validation', () {
      final d = LocalDate(2026, 3, 7);
      expect(d.toIsoString(), '2026-03-07');
      expect(LocalDate.parse('2026-03-07'), d);
      expect(() => LocalDate.parse('2026-02-30'), throwsFormatException);
      expect(() => LocalDate.parse('2026-3-7'), throwsFormatException);
      expect(LocalDate.tryParse('nope'), isNull);
    });

    test('fromDateTime uses the calendar fields as-is', () {
      expect(LocalDate.fromDateTime(DateTime(2026, 3, 7, 23, 59)), LocalDate(2026, 3, 7));
      expect(LocalDate.fromDateTime(DateTime(2026, 3, 8, 0, 0)), LocalDate(2026, 3, 8));
    });

    test('epochDay round trip', () {
      final d = LocalDate(2026, 7, 4);
      expect(LocalDate.fromEpochDay(d.epochDay), d);
      expect(LocalDate(1970, 1, 1).epochDay, 0);
    });
  });

  group('Clock', () {
    test('FixedClock and today()', () {
      final clock = FixedClock(DateTime(2026, 3, 11, 23, 30));
      expect(today(clock), LocalDate(2026, 3, 11));
      clock.advance(const Duration(hours: 1));
      expect(today(clock), LocalDate(2026, 3, 12));
      clock.set(DateTime(2027, 1, 1, 0, 1));
      expect(LocalDate.today(clock), LocalDate(2027, 1, 1));
    });

    test('timeUntilNextMidnight', () {
      expect(timeUntilNextMidnight(DateTime(2026, 3, 11, 23, 0)), const Duration(hours: 1));
      expect(timeUntilNextMidnight(DateTime(2026, 12, 31, 12, 0)), const Duration(hours: 12));
    });
  });
}
