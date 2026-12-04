import 'dates.dart';

/// How a habit (or routine) is scheduled. Persisted by [name].
enum ScheduleType {
  /// Every day.
  daily,

  /// Specific weekdays only.
  weekdays,

  /// N times per week, on any days.
  weekly;

  static ScheduleType fromName(String? name) =>
      ScheduleType.values.firstWhere((t) => t.name == name, orElse: () => ScheduleType.daily);
}

const int kAllWeekdaysMask = 0x7F;

/// Immutable schedule definition.
class HabitSchedule {
  const HabitSchedule._(this.type, this.weekdays, this.weeklyTarget);

  /// Every day.
  const HabitSchedule.daily() : this._(ScheduleType.daily, const {1, 2, 3, 4, 5, 6, 7}, 7);

  /// Only on [days] (1 = Monday … 7 = Sunday).
  factory HabitSchedule.weekdays(Set<int> days) =>
      HabitSchedule._(ScheduleType.weekdays, Set.unmodifiable(days), days.length.clamp(0, 7));

  /// [timesPerWeek] times per (Monday-based) week, any days.
  factory HabitSchedule.weekly(int timesPerWeek) =>
      HabitSchedule._(ScheduleType.weekly, const {1, 2, 3, 4, 5, 6, 7}, timesPerWeek);

  /// Rebuilds a schedule from its persisted columns.
  factory HabitSchedule.fromMask({
    required ScheduleType type,
    required int weekdayMask,
    int weeklyTarget = 1,
  }) {
    switch (type) {
      case ScheduleType.daily:
        return const HabitSchedule.daily();
      case ScheduleType.weekdays:
        return HabitSchedule.weekdays(weekdaysFromMask(weekdayMask));
      case ScheduleType.weekly:
        return HabitSchedule.weekly(weeklyTarget);
    }
  }

  final ScheduleType type;

  /// Weekdays (1..7) the habit is due on. For [ScheduleType.daily] and
  /// [ScheduleType.weekly] this is all seven days.
  final Set<int> weekdays;

  /// Target completions per week. Meaningful for [ScheduleType.weekly].
  final int weeklyTarget;

  bool get isWeekly => type == ScheduleType.weekly;

  /// Whether [date] is a day the habit is expected on. Weekly-target habits are
  /// flexible, so every day is eligible.
  bool isScheduledOn(LocalDate date) => switch (type) {
        ScheduleType.daily => true,
        ScheduleType.weekdays => weekdays.contains(date.weekday),
        ScheduleType.weekly => true,
      };

  /// Bit `(weekday - 1)` set for each scheduled weekday.
  int get weekdayMask => switch (type) {
        ScheduleType.weekdays => maskFromWeekdays(weekdays),
        _ => kAllWeekdaysMask,
      };

  /// Whether the schedule can be saved.
  bool get isValid => switch (type) {
        ScheduleType.daily => true,
        ScheduleType.weekdays => weekdays.isNotEmpty && weekdays.every((d) => d >= 1 && d <= 7),
        ScheduleType.weekly => weeklyTarget >= 1 && weeklyTarget <= 7,
      };

  /// Expected completions in a full week.
  int get occurrencesPerWeek => switch (type) {
        ScheduleType.daily => 7,
        ScheduleType.weekdays => weekdays.length,
        ScheduleType.weekly => weeklyTarget,
      };

  /// Short English description, e.g. "Every day", "Mon, Wed, Fri", "3× a week".
  String get label {
    switch (type) {
      case ScheduleType.daily:
        return 'Every day';
      case ScheduleType.weekly:
        return weeklyTarget == 1 ? 'Once a week' : '$weeklyTarget× a week';
      case ScheduleType.weekdays:
        final sorted = weekdays.toList()..sort();
        if (sorted.length == 7) return 'Every day';
        if (_setEquals(weekdays, const {1, 2, 3, 4, 5})) return 'Weekdays';
        if (_setEquals(weekdays, const {6, 7})) return 'Weekends';
        return sorted.map((d) => kWeekdayShortNames[d - 1]).join(', ');
    }
  }

  static Set<int> weekdaysFromMask(int mask) => {
        for (var d = 1; d <= 7; d++)
          if (mask & (1 << (d - 1)) != 0) d,
      };

  static int maskFromWeekdays(Iterable<int> days) =>
      days.where((d) => d >= 1 && d <= 7).fold(0, (m, d) => m | (1 << (d - 1)));

  @override
  bool operator ==(Object other) =>
      other is HabitSchedule &&
      other.type == type &&
      (type != ScheduleType.weekdays || other.weekdayMask == weekdayMask) &&
      (type != ScheduleType.weekly || other.weeklyTarget == weeklyTarget);

  @override
  int get hashCode => Object.hash(
        type,
        type == ScheduleType.weekdays ? weekdayMask : 0,
        type == ScheduleType.weekly ? weeklyTarget : 0,
      );

  @override
  String toString() => 'HabitSchedule($label)';
}

const List<String> kWeekdayShortNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

bool _setEquals(Set<int> a, Set<int> b) => a.length == b.length && a.containsAll(b);

/// A schedule that applies from [effectiveFrom] (inclusive) until the next
/// version's effectiveFrom.
class ScheduleVersion {
  const ScheduleVersion({required this.effectiveFrom, required this.schedule});

  final LocalDate effectiveFrom;
  final HabitSchedule schedule;

  @override
  bool operator ==(Object other) =>
      other is ScheduleVersion && other.effectiveFrom == effectiveFrom && other.schedule == schedule;

  @override
  int get hashCode => Object.hash(effectiveFrom, schedule);

  @override
  String toString() => 'ScheduleVersion($effectiveFrom, $schedule)';
}

/// Efficient lookup of the schedule in effect on any date.
class ScheduleTimeline {
  /// [versions] may be unsorted; duplicates for the same date keep the last.
  factory ScheduleTimeline(Iterable<ScheduleVersion> versions) {
    final byDate = <LocalDate, ScheduleVersion>{for (final v in versions) v.effectiveFrom: v};
    final sorted = byDate.values.toList()..sort((a, b) => a.effectiveFrom.compareTo(b.effectiveFrom));
    return ScheduleTimeline._(List.unmodifiable(sorted));
  }

  const ScheduleTimeline._(this.versions);

  final List<ScheduleVersion> versions;

  bool get isEmpty => versions.isEmpty;

  /// The schedule in effect on [date]. Dates before the first version use the
  /// first version. Returns null only when there are no versions.
  HabitSchedule? scheduleOn(LocalDate date) {
    if (versions.isEmpty) return null;
    var lo = 0;
    var hi = versions.length - 1;
    var found = 0;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      if (versions[mid].effectiveFrom <= date) {
        found = mid;
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    return versions[found].schedule;
  }

  bool isScheduledOn(LocalDate date) => scheduleOn(date)?.isScheduledOn(date) ?? false;
}
