import 'package:drift/drift.dart';

import '../../core/database/app_database.dart';
import '../../core/domain/dates.dart';
import '../../core/errors/app_exception.dart';
import '../../core/sync/sync_engine.dart';
import '../../core/utilities/ids.dart';
import '../../core/utilities/json_lists.dart';
import '../../core/utilities/validation.dart';
import '../models/daily_reset.dart';
import 'repository_support.dart';

/// Daily Reset reflections, one per local date. Saving a reset never changes
/// habit, routine or task completion state.
class DailyResetRepository {
  DailyResetRepository(this._db, this._clock, this._sync);

  final AppDatabase _db;
  final Clock _clock;
  final SyncEngine _sync;

  static const String _table = 'daily_resets';

  Stream<DailyReset?> watchForDate(LocalDate date) => (_db.select(_db.dailyResets)
        ..where((r) => r.localDate.equals(date.toIsoString()) & r.deletedAt.isNull()))
      .watchSingleOrNull()
      .map((r) => r == null ? null : _toReset(r));

  Future<DailyReset?> getForDate(LocalDate date) async {
    final row = await (_db.select(_db.dailyResets)
          ..where((r) => r.localDate.equals(date.toIsoString()) & r.deletedAt.isNull()))
        .getSingleOrNull();
    return row == null ? null : _toReset(row);
  }

  /// All reviewed days, newest first.
  Stream<List<DailyReset>> watchHistory() => (_db.select(_db.dailyResets)
        ..where((r) => r.deletedAt.isNull())
        ..orderBy([(r) => OrderingTerm.desc(r.localDate)]))
      .watch()
      .map((rows) => rows.map(_toReset).toList());

  /// Creates or replaces the reset for `reset.localDate`. Answers are trimmed;
  /// empty answers are stored as skipped.
  Future<DailyReset> save(DailyReset reset) async {
    if (reset.localDate > LocalDate.today(_clock)) {
      throw const ValidationException('date', 'You can only review today or past days.');
    }
    final answers = ReflectionAnswers(
      wentWell: Validate.optionalText(reset.answers.wentWell,
          field: 'wentWell', max: TextLimits.reflection, label: 'Your answer'),
      improve: Validate.optionalText(reset.answers.improve,
          field: 'improve', max: TextLimits.reflection, label: 'Your answer'),
      priorityTomorrow: Validate.optionalText(reset.answers.priorityTomorrow,
          field: 'priorityTomorrow', max: TextLimits.reflection, label: 'Your answer'),
    );
    for (final n in [
      reset.habitsCompleted,
      reset.habitsScheduled,
      reset.routinesCompleted,
      reset.routinesScheduled,
      reset.tasksCompleted,
      reset.tasksTotal,
    ]) {
      if (n < 0) throw const ValidationException('summary', 'Invalid day summary.');
    }
    final percent = reset.completionPercent.clamp(0, 100);
    final iso = reset.localDate.toIsoString();
    late String id;
    await _db.transaction(() async {
      final now = _clock.nowMs();
      final existing =
          await (_db.select(_db.dailyResets)..where((r) => r.localDate.equals(iso))).getSingleOrNull();
      final companion = DailyResetsCompanion(
        reflectionAnswers: Value(JsonColumns.encodeStringMap(answers.toJson())),
        habitsCompleted: Value(reset.habitsCompleted),
        habitsScheduled: Value(reset.habitsScheduled),
        routinesCompleted: Value(reset.routinesCompleted),
        routinesScheduled: Value(reset.routinesScheduled),
        tasksCompleted: Value(reset.tasksCompleted),
        tasksTotal: Value(reset.tasksTotal),
        completionPercent: Value(percent),
        completedAt: Value(now),
        updatedAt: Value(now),
        deletedAt: const Value(null),
        dirty: const Value(true),
      );
      if (existing != null) {
        id = existing.id;
        await (_db.update(_db.dailyResets)..where((r) => r.id.equals(id))).write(companion);
      } else {
        id = newId();
        await _db.into(_db.dailyResets).insert(companion.copyWith(
              id: Value(id),
              userId: Value(await currentOwnerId(_db)),
              localDate: Value(iso),
            ));
      }
      await _sync.enqueue(_table, id);
    });
    return (await getForDate(reset.localDate))!;
  }

  Future<void> delete(LocalDate date) async {
    await _db.transaction(() async {
      final row = await (_db.select(_db.dailyResets)
            ..where((r) => r.localDate.equals(date.toIsoString()) & r.deletedAt.isNull()))
          .getSingleOrNull();
      if (row == null) return;
      final now = _clock.nowMs();
      await (_db.update(_db.dailyResets)..where((r) => r.id.equals(row.id))).write(
        DailyResetsCompanion(deletedAt: Value(now), updatedAt: Value(now), dirty: const Value(true)),
      );
      await _sync.enqueue(_table, row.id);
    });
  }

  static DailyReset _toReset(DailyResetRow r) => DailyReset(
        id: r.id,
        userId: r.userId,
        localDate: LocalDate.parse(r.localDate),
        answers: ReflectionAnswers.fromJson(JsonColumns.decodeStringMap(r.reflectionAnswers)),
        habitsCompleted: r.habitsCompleted,
        habitsScheduled: r.habitsScheduled,
        routinesCompleted: r.routinesCompleted,
        routinesScheduled: r.routinesScheduled,
        tasksCompleted: r.tasksCompleted,
        tasksTotal: r.tasksTotal,
        completionPercent: r.completionPercent,
        completedAt: instant(r.completedAt),
      );
}
