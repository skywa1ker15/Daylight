/// Small, locale-independent formatting helpers shared across features.
abstract final class Formatting {
  /// `0.756` → `76%`. Null → `–`.
  static String percent(double? fraction) {
    if (fraction == null) return '–';
    final clamped = fraction.clamp(0.0, 1.0);
    return '${(clamped * 100).round()}%';
  }

  /// Minutes after midnight → `07:05` (24h).
  static String minutesToHhMm(int minutes) {
    final m = minutes % 1440;
    final h = (m ~/ 60).toString().padLeft(2, '0');
    final mm = (m % 60).toString().padLeft(2, '0');
    return '$h:$mm';
  }

  /// Minutes after midnight → `7:05 AM` (12h).
  static String minutesTo12h(int minutes) {
    final m = minutes % 1440;
    final h24 = m ~/ 60;
    final suffix = h24 < 12 ? 'AM' : 'PM';
    final h12 = h24 % 12 == 0 ? 12 : h24 % 12;
    return '$h12:${(m % 60).toString().padLeft(2, '0')} $suffix';
  }

  /// `5` → `5 min`, `75` → `1 h 15 min`.
  static String durationMinutes(int minutes) {
    if (minutes < 60) return '$minutes min';
    final h = minutes ~/ 60;
    final m = minutes % 60;
    return m == 0 ? '$h h' : '$h h $m min';
  }

  /// `1` → `1 day`, `3` → `3 days`.
  static String plural(int count, String singular, [String? pluralForm]) =>
      '$count ${count == 1 ? singular : (pluralForm ?? '${singular}s')}';

  /// Time-of-day greeting for a local hour.
  static String greetingForHour(int hour) {
    if (hour >= 5 && hour < 12) return 'Good morning';
    if (hour >= 12 && hour < 17) return 'Good afternoon';
    if (hour >= 17 && hour < 22) return 'Good evening';
    return 'Hello';
  }
}
