/// Local calendar dates and clocks.
///
/// A [LocalDate] is a calendar day in the user's local time zone. All date
/// arithmetic is done on UTC-based day numbers so daylight-saving transitions
/// never produce 23/25-hour "days" or skipped dates.
library;

/// Immutable calendar date (no time, no zone).
class LocalDate implements Comparable<LocalDate> {
  /// Creates a date. Out-of-range values are normalised (e.g. month 13 →
  /// January next year) exactly like [DateTime].
  factory LocalDate(int year, int month, int day) {
    final d = DateTime.utc(year, month, day);
    return LocalDate._(d.year, d.month, d.day);
  }

  const LocalDate._(this.year, this.month, this.day);

  /// Takes the calendar fields of [dateTime] as-is. Pass a *local* DateTime
  /// (e.g. `DateTime.now()` or `instant.toLocal()`).
  factory LocalDate.fromDateTime(DateTime dateTime) =>
      LocalDate._(dateTime.year, dateTime.month, dateTime.day);

  /// Today in the device's local time zone according to [clock].
  factory LocalDate.today(Clock clock) => LocalDate.fromDateTime(clock.now().toLocal());

  /// Date from a day number counted from 1970-01-01.
  factory LocalDate.fromEpochDay(int epochDay) {
    final d = DateTime.fromMillisecondsSinceEpoch(epochDay * Duration.millisecondsPerDay, isUtc: true);
    return LocalDate._(d.year, d.month, d.day);
  }

  /// Parses `yyyy-MM-dd`. Throws [FormatException] on invalid input.
  factory LocalDate.parse(String value) {
    final match = _isoPattern.firstMatch(value.trim());
    if (match == null) throw FormatException('Invalid local date', value);
    final y = int.parse(match.group(1)!);
    final m = int.parse(match.group(2)!);
    final d = int.parse(match.group(3)!);
    final result = LocalDate(y, m, d);
    if (result.year != y || result.month != m || result.day != d) {
      throw FormatException('Invalid local date', value);
    }
    return result;
  }

  /// Like [LocalDate.parse] but returns null on invalid input.
  static LocalDate? tryParse(String? value) {
    if (value == null) return null;
    try {
      return LocalDate.parse(value);
    } on FormatException {
      return null;
    }
  }

  static final RegExp _isoPattern = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

  final int year;
  final int month;
  final int day;

  DateTime get _utc => DateTime.utc(year, month, day);

  /// Days since 1970-01-01.
  int get epochDay => _utc.millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;

  /// ISO weekday: 1 = Monday … 7 = Sunday.
  int get weekday => _utc.weekday;

  LocalDate addDays(int days) => LocalDate.fromEpochDay(epochDay + days);

  LocalDate subtractDays(int days) => addDays(-days);

  /// Number of days from this date to [other] (positive when [other] is later).
  int daysUntil(LocalDate other) => other.epochDay - epochDay;

  /// The Monday of this date's week.
  LocalDate startOfWeek() => addDays(-(weekday - 1));

  /// The Sunday of this date's week.
  LocalDate endOfWeek() => addDays(7 - weekday);

  LocalDate startOfMonth() => LocalDate._(year, month, 1);

  bool isBefore(LocalDate other) => epochDay < other.epochDay;
  bool isAfter(LocalDate other) => epochDay > other.epochDay;
  bool isSameOrBefore(LocalDate other) => epochDay <= other.epochDay;
  bool isSameOrAfter(LocalDate other) => epochDay >= other.epochDay;

  bool operator <(LocalDate other) => isBefore(other);
  bool operator <=(LocalDate other) => isSameOrBefore(other);
  bool operator >(LocalDate other) => isAfter(other);
  bool operator >=(LocalDate other) => isSameOrAfter(other);

  /// Local midnight at the start of this date.
  DateTime toLocalDateTime() => DateTime(year, month, day);

  /// `yyyy-MM-dd`.
  String toIsoString() =>
      '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';

  /// Inclusive range of dates from [from] to [to]. Empty when [to] < [from].
  static Iterable<LocalDate> range(LocalDate from, LocalDate to) sync* {
    for (var e = from.epochDay; e <= to.epochDay; e++) {
      yield LocalDate.fromEpochDay(e);
    }
  }

  static LocalDate min(LocalDate a, LocalDate b) => a <= b ? a : b;
  static LocalDate max(LocalDate a, LocalDate b) => a >= b ? a : b;

  @override
  int compareTo(LocalDate other) => epochDay.compareTo(other.epochDay);

  @override
  bool operator ==(Object other) =>
      other is LocalDate && other.year == year && other.month == month && other.day == day;

  @override
  int get hashCode => Object.hash(year, month, day);

  @override
  String toString() => toIsoString();
}

/// Source of the current instant. Inject [FixedClock] in tests.
abstract class Clock {
  const Clock();

  DateTime now();

  /// Current instant in UTC milliseconds since epoch.
  int nowMs() => now().millisecondsSinceEpoch;
}

class SystemClock extends Clock {
  const SystemClock();

  @override
  DateTime now() => DateTime.now();
}

/// A controllable clock for tests.
class FixedClock extends Clock {
  FixedClock(this._now);

  DateTime _now;

  @override
  DateTime now() => _now;

  void set(DateTime value) => _now = value;

  void advance(Duration by) => _now = _now.add(by);
}

/// Today's local date according to [clock].
LocalDate today(Clock clock) => LocalDate.today(clock);

/// Duration from [now] until the next local midnight.
Duration timeUntilNextMidnight(DateTime now) {
  final local = now.toLocal();
  // Constructing with day + 1 lets DateTime handle month/year rollover and DST.
  final next = DateTime(local.year, local.month, local.day + 1);
  final diff = next.difference(local);
  return diff.isNegative ? Duration.zero : diff;
}
