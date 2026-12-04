import 'package:drift/drift.dart';

import '../../core/database/app_database.dart';
import '../../core/domain/completion_rates.dart';
import '../../core/domain/daily_progress.dart';
import '../../core/domain/dates.dart';
import '../../core/domain/habit_history.dart';
import '../../core/domain/limit_policy.dart';
import '../../core/domain/schedule.dart';
import '../../core/domain/streak_calculator.dart';
import '../../core/errors/app_exception.dart';
import '../../core/sync/sync_engine.dart';
import '../../core/utilities/ids.dart';
import '../../core/utilities/validation.dart';
import '../models/habit.dart';
import 'repository_support.dart';

/// Detail statistics for one habit.
class HabitStats {
  const HabitStats({
    required this.habit,
    required this.streak,
    required this.weeklyRate,
    required this.monthlyRate,
    required this.totalCompletions,
    required this.completedDates,
    required this.versions,
    required this.createdOn,
  });

  final Habit habit;
  final HabitStreak streak;

  /// Rolling 7-day completion rate; null when nothing was expected yet.
  final double? weeklyRate;

  /// Rolling 30-day completion rate; null when nothing was expected yet.
  final double? monthlyRate;
  final int totalCompletions;

  /// Every completed local date (for the visual calendar / history).
  final Set<LocalDate> completedDates;
  final List<ScheduleVersion> versions;
  final LocalDate createdOn;

  /// Whether [date] was a scheduled day under the version in effect then.
  bool isScheduledOn(LocalDate date) => ScheduleTimeline(versions).isScheduledOn(date);
}

class HabitRepository {
  HabitRepository(this._db, this._clock, this._sync);

  final AppDatabase _db;
  final Clock _clock;
  final SyncEngine _sync;

  static const String _habitsTable = 'habits';
  static const String _versionsTable = 'habit_schedule_versions';
  static const String _completionsTable = 'habit_completions';

  LocalDate get _today => LocalDate.today(_clock);

  // ---------------------------------------------------------------- queries

  Stream<List<Habit>> watchActive() => (_db.select(_db.habits)
        ..where((h) => h.deletedAt.isNull() & h.archivedAt.isNull())
        ..orderBy([(h) => OrderingTerm.asc(h.sortOrder), (h) => OrderingTerm.asc(h.createdAt)]))
      .watch()
      .map((rows) => rows.map(_toHabit).toList());

  Stream<List<Habit>> watchArchived() => (_db.select(_db.habits)
        ..where((h) => h.deletedAt.isNull() & h.archivedAt.isNotNull())
        ..orderBy([(h) => OrderingTerm.desc(h.archivedAt)]))
      .watch()
      .map((rows) => rows.map(_toHabit).toList());

  /// Active or archived habit; null once deleted.
  Stream<Habit?> watchHabit(String id) =>
      (_db.select(_db.habits)..where((h) => h.id.equals(id) & h.deletedAt.isNull()))
          .watchSingleOrNull()
          .map((r) => r == null ? null : _toHabit(r));

  Future<Habit?> getHabit(String id) async {
    final row = await _liveRow(id);
    return row == null ? null : _toHabit(row);
  }

  Future<int> countActive() async {
    final count = _db.habits.id.count();
    final row = await (_db.selectOnly(_db.habits)
          ..addColumns([count])
          ..where(_db.habits.deletedAt.isNull() & _db.habits.archivedAt.isNull()))
        .getSingle();
    return row.read(count) ?? 0;
  }

  Stream<int> watchActiveCount() {
    final count = _db.habits.id.count();
    return (_db.selectOnly(_db.habits)
          ..addColumns([count])
          ..where(_db.habits.deletedAt.isNull() & _db.habits.archivedAt.isNull()))
        .watchSingle()
        .map((r) => r.read(count) ?? 0);
  }

  // -------------------------------------------------------------- mutations

  /// Creates a habit. Throws [ValidationException] for invalid input and
  /// [LimitReachedException] when a free user already has 5 active habits.
  Future<Habit> create(HabitDraft draft, {required bool isPremium}) async {
    final name = Validate.requiredText(draft.name, field: 'name', max: TextLimits.name);
    final description = Validate.optionalText(draft.description, field: 'description', max: TextLimits.description);
    final icon = _validateIcon(draft.icon);
    _validateSchedule(draft.schedule);
    final reminder = Validate.minutesOfDay(draft.reminderMinutes, field: 'reminder');

    final id = newId();
    await _db.transaction(() async {
      LimitPolicy.canAddActiveHabit(activeCount: await countActive(), isPremium: isPremium).throwIfBlocked();
      final now = _clock.nowMs();
      final owner = await currentOwnerId(_db);
      await _db.into(_db.habits).insert(HabitsCompanion.insert(
            id: id,
            userId: owner,
            name: name,
            description: Value(description),
            icon: icon,
            color: draft.color,
            scheduleType: draft.schedule.type.name,
            weekdayMask: draft.schedule.weekdayMask,
            weeklyTarget: draft.schedule.weeklyTarget,
            reminderMinutes: Value(reminder),
            sortOrder: Value(await _nextSortOrder()),
            createdAt: now,
            updatedAt: now,
          ));
      final versionId = newId();
      await _db.into(_db.habitScheduleVersions).insert(HabitScheduleVersionsCompanion.insert(
            id: versionId,
            habitId: id,
            effectiveFrom: _today.toIsoString(),
            scheduleType: draft.schedule.type.name,
            weekdayMask: draft.schedule.weekdayMask,
            weeklyTarget: draft.schedule.weeklyTarget,
            updatedAt: now,
          ));
      await _sync.enqueue(_habitsTable, id);
      await _sync.enqueue(_versionsTable, versionId);
    });
    return (await getHabit(id))!;
  }

  /// Saves name, description, icon, colour, reminder and order. If the
  /// schedule changed, a new schedule version effective today is recorded.
  Future<Habit> update(Habit habit) async {
    final name = Validate.requiredText(habit.name, field: 'name', max: TextLimits.name);
    final description = Validate.optionalText(habit.description, field: 'description', max: TextLimits.description);
    final icon = _validateIcon(habit.icon);
    final reminder = Validate.minutesOfDay(habit.reminderMinutes, field: 'reminder');
    _validateSchedule(habit.schedule);

    await _db.transaction(() async {
      final existing = await _requireLive(habit.id);
      await (_db.update(_db.habits)..where((h) => h.id.equals(habit.id))).write(HabitsCompanion(
            name: Value(name),
            description: Value(description),
            icon: Value(icon),
            color: Value(habit.color),
            reminderMinutes: Value(reminder),
            sortOrder: Value(habit.sortOrder),
            updatedAt: Value(_clock.nowMs()),
            dirty: const Value(true),
          ));
      await _sync.enqueue(_habitsTable, habit.id);
      final current = scheduleFromColumns(existing.scheduleType, existing.weekdayMask, existing.weeklyTarget);
      if (current != habit.schedule) {
        await updateSchedule(habit.id, habit.schedule);
      }
    });
    return (await getHabit(habit.id))!;
  }

  /// Records a schedule change effective from [effectiveFrom] (default today;
  /// may be in the past, never in the future). Days before keep their old
  /// schedule, so history and streaks stay truthful.
  Future<void> updateSchedule(String habitId, HabitSchedule schedule, {LocalDate? effectiveFrom}) async {
    _validateSchedule(schedule);
    final today = _today;
    var eff = effectiveFrom ?? today;
    if (eff > today) {
      throw const ValidationException('effectiveFrom', 'A schedule change can\'t start in the future.');
    }
    await _db.transaction(() async {
      await _requireLive(habitId);
      final now = _clock.nowMs();
      final versions = await _liveVersionRows(habitId);
      if (versions.isNotEmpty) {
        final first = LocalDate.parse(versions.first.effectiveFrom);
        if (eff < first) eff = first;
      }
      // Later versions are superseded.
      for (final v in versions.where((v) => LocalDate.parse(v.effectiveFrom) > eff)) {
        await _tombstoneVersion(v.id, now);
      }
      final remaining = versions.where((v) => LocalDate.parse(v.effectiveFrom) <= eff).toList();
      final sameDay = remaining.where((v) => v.effectiveFrom == eff.toIsoString()).firstOrNull;
      final previous = remaining.where((v) => LocalDate.parse(v.effectiveFrom) < eff).lastOrNull;
      final previousSchedule = previous == null
          ? null
          : scheduleFromColumns(previous.scheduleType, previous.weekdayMask, previous.weeklyTarget);

      if (sameDay != null) {
        if (previousSchedule == schedule) {
          // Change reverted on the same day: collapse into the previous version.
          await _tombstoneVersion(sameDay.id, now);
        } else {
          await (_db.update(_db.habitScheduleVersions)..where((v) => v.id.equals(sameDay.id))).write(
            HabitScheduleVersionsCompanion(
              scheduleType: Value(schedule.type.name),
              weekdayMask: Value(schedule.weekdayMask),
              weeklyTarget: Value(schedule.weeklyTarget),
              updatedAt: Value(now),
              dirty: const Value(true),
            ),
          );
          await _sync.enqueue(_versionsTable, sameDay.id);
        }
      } else if (previousSchedule != schedule) {
        final versionId = newId();
        await _db.into(_db.habitScheduleVersions).insert(HabitScheduleVersionsCompanion.insert(
              id: versionId,
              habitId: habitId,
              effectiveFrom: eff.toIsoString(),
              scheduleType: schedule.type.name,
              weekdayMask: schedule.weekdayMask,
              weeklyTarget: schedule.weeklyTarget,
              updatedAt: now,
            ));
        await _sync.enqueue(_versionsTable, versionId);
      }

      // The habit row mirrors the schedule in effect today.
      await (_db.update(_db.habits)..where((h) => h.id.equals(habitId))).write(HabitsCompanion(
            scheduleType: Value(schedule.type.name),
            weekdayMask: Value(schedule.weekdayMask),
            weeklyTarget: Value(schedule.weeklyTarget),
            updatedAt: Value(now),
            dirty: const Value(true),
          ));
      await _sync.enqueue(_habitsTable, habitId);
    });
  }

  Future<void> archive(String id) async {
    await _db.transaction(() async {
      final row = await _requireLive(id);
      if (row.archivedAt != null) return;
      final now = _clock.nowMs();
      await (_db.update(_db.habits)..where((h) => h.id.equals(id))).write(
        HabitsCompanion(archivedAt: Value(now), updatedAt: Value(now), dirty: const Value(true)),
      );
      await _sync.enqueue(_habitsTable, id);
    });
  }

  /// Restores an archived habit. Counts towards the active-habit limit.
  Future<void> unarchive(String id, {required bool isPremium}) async {
    await _db.transaction(() async {
      final row = await _requireLive(id);
      if (row.archivedAt == null) return;
      LimitPolicy.canAddActiveHabit(activeCount: await countActive(), isPremium: isPremium).throwIfBlocked();
      final now = _clock.nowMs();
      await (_db.update(_db.habits)..where((h) => h.id.equals(id))).write(
        HabitsCompanion(archivedAt: const Value(null), updatedAt: Value(now), dirty: const Value(true)),
      );
      await _sync.enqueue(_habitsTable, id);
    });
  }

  /// Soft-deletes the habit with its schedule versions and completions.
  Future<void> delete(String id) async {
    await _db.transaction(() async {
      final row = await _liveRow(id);
      if (row == null) return;
      final now = _clock.nowMs();
      await (_db.update(_db.habits)..where((h) => h.id.equals(id))).write(
        HabitsCompanion(deletedAt: Value(now), updatedAt: Value(now), dirty: const Value(true)),
      );
      await _sync.enqueue(_habitsTable, id);
      for (final v in await _liveVersionRows(id)) {
        await _tombstoneVersion(v.id, now);
      }
      final completions = await (_db.select(_db.habitCompletions)
            ..where((c) => c.habitId.equals(id) & c.deletedAt.isNull()))
          .get();
      for (final c in completions) {
        await (_db.update(_db.habitCompletions)..where((x) => x.id.equals(c.id))).write(
          HabitCompletionsCompanion(deletedAt: Value(now), updatedAt: Value(now), dirty: const Value(true)),
        );
        await _sync.enqueue(_completionsTable, c.id);
      }
    });
  }

  /// Persists the order of [ids] (index = sortOrder).
  Future<void> reorder(List<String> ids) async {
    await _db.transaction(() async {
      final now = _clock.nowMs();
      for (var i = 0; i < ids.length; i++) {
        final updated = await (_db.update(_db.habits)
              ..where((h) => h.id.equals(ids[i]) & h.deletedAt.isNull() & h.sortOrder.equals(i).not()))
            .write(HabitsCompanion(sortOrder: Value(i), updatedAt: Value(now), dirty: const Value(true)));
        if (updated > 0) await _sync.enqueue(_habitsTable, ids[i]);
      }
    });
  }

  // ------------------------------------------------------------ completions

  Stream<List<HabitCompletion>> watchCompletions({String? habitId, LocalDate? from, LocalDate? to}) {
    final query = _db.select(_db.habitCompletions)
      ..where((c) {
        Expression<bool> e = c.deletedAt.isNull();
        if (habitId != null) e = e & c.habitId.equals(habitId);
        if (from != null) e = e & c.localDate.isBiggerOrEqualValue(from.toIsoString());
        if (to != null) e = e & c.localDate.isSmallerOrEqualValue(to.toIsoString());
        return e;
      })
      ..orderBy([(c) => OrderingTerm.desc(c.localDate)]);
    return query.watch().map((rows) => rows.map(_toCompletion).toList());
  }

  /// Marks [habitId] done on [date] (the user's local date). Idempotent;
  /// re-completing after an undo revives the same row.
  Future<HabitCompletion> complete(String habitId, LocalDate date) async {
    if (date > _today) {
      throw const ValidationException('date', 'You can\'t complete a habit for a future day.');
    }
    late String completionId;
    await _db.transaction(() async {
      final habit = await _requireLive(habitId);
      if (habit.archivedAt != null) {
        throw const InvalidStateException('Unarchive this habit to track it again.');
      }
      final now = _clock.nowMs();
      final existing = await (_db.select(_db.habitCompletions)
            ..where((c) => c.habitId.equals(habitId) & c.localDate.equals(date.toIsoString())))
          .getSingleOrNull();
      if (existing != null) {
        completionId = existing.id;
        if (existing.deletedAt == null) return;
        await (_db.update(_db.habitCompletions)..where((c) => c.id.equals(existing.id))).write(
          HabitCompletionsCompanion(
            deletedAt: const Value(null),
            completedAt: Value(now),
            updatedAt: Value(now),
            dirty: const Value(true),
          ),
        );
      } else {
        completionId = newId();
        await _db.into(_db.habitCompletions).insert(HabitCompletionsCompanion.insert(
              id: completionId,
              habitId: habitId,
              userId: await currentOwnerId(_db),
              localDate: date.toIsoString(),
              completedAt: now,
              updatedAt: now,
            ));
      }
      await _sync.enqueue(_completionsTable, completionId);
    });
    final row = await (_db.select(_db.habitCompletions)..where((c) => c.id.equals(completionId))).getSingle();
    return _toCompletion(row);
  }

  /// Undoes a completion (tombstone so the undo syncs). No-op if not done.
  Future<void> uncomplete(String habitId, LocalDate date) async {
    await _db.transaction(() async {
      final existing = await (_db.select(_db.habitCompletions)
            ..where((c) =>
                c.habitId.equals(habitId) & c.localDate.equals(date.toIsoString()) & c.deletedAt.isNull()))
          .getSingleOrNull();
      if (existing == null) return;
      final now = _clock.nowMs();
      await (_db.update(_db.habitCompletions)..where((c) => c.id.equals(existing.id))).write(
        HabitCompletionsCompanion(deletedAt: Value(now), updatedAt: Value(now), dirty: const Value(true)),
      );
      await _sync.enqueue(_completionsTable, existing.id);
    });
  }

  /// Toggles completion for [date]; returns the new state (true = done).
  Future<bool> toggle(String habitId, LocalDate date) async {
    final existing = await (_db.select(_db.habitCompletions)
          ..where((c) => c.habitId.equals(habitId) & c.localDate.equals(date.toIsoString()) & c.deletedAt.isNull()))
        .getSingleOrNull();
    if (existing != null) {
      await uncomplete(habitId, date);
      return false;
    }
    await complete(habitId, date);
    return true;
  }

  Future<List<ScheduleVersion>> scheduleVersions(String habitId) async =>
      (await _liveVersionRows(habitId)).map(_toVersion).toList();

  // ------------------------------------------------------------- aggregates

  /// Active habits with due/done state and streak for [date].
  Stream<List<HabitDayStatus>> watchDayStatuses(LocalDate date) => watchTables(
        _db,
        {_db.habits, _db.habitScheduleVersions, _db.habitCompletions},
        () => loadDayStatuses(date),
      );

  Future<List<HabitDayStatus>> loadDayStatuses(LocalDate date) async {
    final habits = await (_db.select(_db.habits)
          ..where((h) => h.deletedAt.isNull() & h.archivedAt.isNull())
          ..orderBy([(h) => OrderingTerm.asc(h.sortOrder), (h) => OrderingTerm.asc(h.createdAt)]))
        .get();
    if (habits.isEmpty) return const [];
    final data = await _loadHistoryData(habits.map((h) => h.id).toList());
    final weekStart = date.startOfWeek();
    return [
      for (final row in habits)
        () {
          final habit = _toHabit(row);
          final history = data.historyFor(habit);
          final schedule = history.scheduleOn(date);
          final done = history.completions.contains(date);
          final weekCount = history.completions.where((d) => d >= weekStart && d <= date).length;
          return HabitDayStatus(
            habit: habit.copyWith(schedule: schedule),
            date: date,
            isDue: date >= history.createdOn &&
                DailyProgress.isHabitDue(
                  schedule: schedule,
                  date: date,
                  completionsThisWeekBeforeDate: weekCount - (done ? 1 : 0),
                  completedOnDate: done,
                ),
            isDone: done,
            streak: StreakCalculator.compute(
              versions: history.versions,
              createdOn: history.createdOn,
              completions: history.completions,
              today: date,
            ),
            completionsThisWeek: weekCount,
          );
        }(),
    ];
  }

  /// Histories of all non-deleted habits (archived included unless
  /// [includeArchived] is false) for insights and perfect-day streaks.
  Stream<List<HabitHistory>> watchHistories({bool includeArchived = true}) => watchTables(
        _db,
        {_db.habits, _db.habitScheduleVersions, _db.habitCompletions},
        () => loadHistories(includeArchived: includeArchived),
      );

  Future<List<HabitHistory>> loadHistories({bool includeArchived = true}) async {
    final habits = await (_db.select(_db.habits)
          ..where((h) => includeArchived ? h.deletedAt.isNull() : h.deletedAt.isNull() & h.archivedAt.isNull())
          ..orderBy([(h) => OrderingTerm.asc(h.sortOrder)]))
        .get();
    if (habits.isEmpty) return const [];
    final data = await _loadHistoryData(habits.map((h) => h.id).toList());
    return [for (final h in habits) data.historyFor(_toHabit(h))];
  }

  /// Streak, rates and history for one habit, relative to [today].
  Stream<HabitStats?> watchStats(String habitId, LocalDate today) => watchTables(
        _db,
        {_db.habits, _db.habitScheduleVersions, _db.habitCompletions},
        () async {
          final row = await _liveRow(habitId);
          if (row == null) return null;
          final habit = _toHabit(row);
          final history = (await _loadHistoryData([habitId])).historyFor(habit);
          return HabitStats(
            habit: habit,
            streak: StreakCalculator.compute(
              versions: history.versions,
              createdOn: history.createdOn,
              completions: history.completions,
              today: today,
              archivedOn: history.archivedOn,
            ),
            weeklyRate: CompletionRates.weekly(
              versions: history.versions,
              createdOn: history.createdOn,
              completions: history.completions,
              today: today,
              archivedOn: history.archivedOn,
            ),
            monthlyRate: CompletionRates.monthly(
              versions: history.versions,
              createdOn: history.createdOn,
              completions: history.completions,
              today: today,
              archivedOn: history.archivedOn,
            ),
            totalCompletions: history.completions.where((d) => d <= today).length,
            completedDates: history.completions,
            versions: history.versions,
            createdOn: history.createdOn,
          );
        },
      );

  // ---------------------------------------------------------------- helpers

  Future<_HistoryData> _loadHistoryData(List<String> habitIds) async {
    final versions = await (_db.select(_db.habitScheduleVersions)
          ..where((v) => v.habitId.isIn(habitIds) & v.deletedAt.isNull()))
        .get();
    final completions = await (_db.selectOnly(_db.habitCompletions)
          ..addColumns([_db.habitCompletions.habitId, _db.habitCompletions.localDate])
          ..where(_db.habitCompletions.habitId.isIn(habitIds) & _db.habitCompletions.deletedAt.isNull()))
        .get();
    final versionsByHabit = <String, List<ScheduleVersion>>{};
    for (final v in versions) {
      versionsByHabit.putIfAbsent(v.habitId, () => []).add(_toVersion(v));
    }
    final datesByHabit = <String, Set<LocalDate>>{};
    for (final c in completions) {
      final date = LocalDate.tryParse(c.read(_db.habitCompletions.localDate));
      if (date == null) continue;
      datesByHabit.putIfAbsent(c.read(_db.habitCompletions.habitId)!, () => {}).add(date);
    }
    return _HistoryData(versionsByHabit, datesByHabit);
  }

  Future<int> _nextSortOrder() async {
    final maxExpr = _db.habits.sortOrder.max();
    final row = await (_db.selectOnly(_db.habits)
          ..addColumns([maxExpr])
          ..where(_db.habits.deletedAt.isNull()))
        .getSingle();
    final max = row.read(maxExpr);
    return max == null ? 0 : max + 1;
  }

  Future<HabitRow?> _liveRow(String id) =>
      (_db.select(_db.habits)..where((h) => h.id.equals(id) & h.deletedAt.isNull())).getSingleOrNull();

  Future<HabitRow> _requireLive(String id) async {
    final row = await _liveRow(id);
    if (row == null) throw NotFoundException('habit', id);
    return row;
  }

  Future<List<HabitScheduleVersionRow>> _liveVersionRows(String habitId) async {
    final rows = await (_db.select(_db.habitScheduleVersions)
          ..where((v) => v.habitId.equals(habitId) & v.deletedAt.isNull()))
        .get();
    rows.sort((a, b) => a.effectiveFrom.compareTo(b.effectiveFrom));
    return rows;
  }

  Future<void> _tombstoneVersion(String id, int now) async {
    await (_db.update(_db.habitScheduleVersions)..where((v) => v.id.equals(id))).write(
      HabitScheduleVersionsCompanion(deletedAt: Value(now), updatedAt: Value(now), dirty: const Value(true)),
    );
    await _sync.enqueue(_versionsTable, id);
  }

  static String _validateIcon(String icon) =>
      Validate.requiredText(icon, field: 'icon', max: 40, label: 'Icon');

  static void _validateSchedule(HabitSchedule schedule) {
    if (schedule.isValid) return;
    throw ValidationException(
      'schedule',
      schedule.type == ScheduleType.weekly
          ? 'Choose between 1 and 7 times per week.'
          : 'Choose at least one day of the week.',
    );
  }

  static Habit _toHabit(HabitRow r) => Habit(
        id: r.id,
        userId: r.userId,
        name: r.name,
        description: r.description,
        icon: r.icon,
        color: r.color,
        schedule: scheduleFromColumns(r.scheduleType, r.weekdayMask, r.weeklyTarget),
        reminderMinutes: r.reminderMinutes,
        sortOrder: r.sortOrder,
        createdAt: instant(r.createdAt),
        archivedAt: instantOrNull(r.archivedAt),
        updatedAt: instant(r.updatedAt),
      );

  static HabitCompletion _toCompletion(HabitCompletionRow r) => HabitCompletion(
        id: r.id,
        habitId: r.habitId,
        userId: r.userId,
        localDate: LocalDate.parse(r.localDate),
        completedAt: instant(r.completedAt),
      );

  static ScheduleVersion _toVersion(HabitScheduleVersionRow v) => ScheduleVersion(
        effectiveFrom: LocalDate.parse(v.effectiveFrom),
        schedule: scheduleFromColumns(v.scheduleType, v.weekdayMask, v.weeklyTarget),
      );
}

class _HistoryData {
  _HistoryData(this.versions, this.dates);

  final Map<String, List<ScheduleVersion>> versions;
  final Map<String, Set<LocalDate>> dates;

  HabitHistory historyFor(Habit habit) {
    final v = versions[habit.id] ?? const <ScheduleVersion>[];
    // The first version is stamped with the local date at creation, which is
    // stable across later time-zone changes; fall back to createdAt.
    var createdOn = habit.createdOn;
    if (v.isNotEmpty) {
      final first = v.map((x) => x.effectiveFrom).reduce(LocalDate.min);
      createdOn = first;
    }
    return HabitHistory(
      habitId: habit.id,
      versions: v.isEmpty ? [ScheduleVersion(effectiveFrom: createdOn, schedule: habit.schedule)] : v,
      createdOn: createdOn,
      completions: dates[habit.id] ?? const {},
      archivedOn: habit.archivedOn,
    );
  }
}
