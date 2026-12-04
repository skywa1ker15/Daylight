import 'package:drift/drift.dart';

import '../../core/database/app_database.dart';
import '../../core/domain/dates.dart';
import '../../core/errors/app_exception.dart';
import '../../core/sync/sync_engine.dart';
import '../../core/utilities/ids.dart';
import '../../core/utilities/validation.dart';
import '../models/day_task.dart';
import 'repository_support.dart';

/// One-off tasks planned for a specific local date.
class TaskRepository {
  TaskRepository(this._db, this._clock, this._sync);

  final AppDatabase _db;
  final Clock _clock;
  final SyncEngine _sync;

  static const String _table = 'day_tasks';

  Stream<List<DayTask>> watchForDate(LocalDate date) => (_db.select(_db.dayTasks)
        ..where((t) => t.localDate.equals(date.toIsoString()) & t.deletedAt.isNull())
        ..orderBy([(t) => OrderingTerm.asc(t.sortOrder), (t) => OrderingTerm.asc(t.createdAt)]))
      .watch()
      .map((rows) => rows.map(_toTask).toList());

  Stream<List<DayTask>> watchRange(LocalDate from, LocalDate to) => (_db.select(_db.dayTasks)
        ..where((t) =>
            t.localDate.isBiggerOrEqualValue(from.toIsoString()) &
            t.localDate.isSmallerOrEqualValue(to.toIsoString()) &
            t.deletedAt.isNull())
        ..orderBy([(t) => OrderingTerm.asc(t.localDate), (t) => OrderingTerm.asc(t.sortOrder)]))
      .watch()
      .map((rows) => rows.map(_toTask).toList());

  Future<DayTask> add(String title, LocalDate date) async {
    final clean = Validate.requiredText(title, field: 'title', max: TextLimits.taskTitle, label: 'Task');
    final id = newId();
    await _db.transaction(() async {
      final now = _clock.nowMs();
      await _db.into(_db.dayTasks).insert(DayTasksCompanion.insert(
            id: id,
            userId: await currentOwnerId(_db),
            title: clean,
            localDate: date.toIsoString(),
            sortOrder: Value(await _nextSortOrder(date)),
            createdAt: now,
            updatedAt: now,
          ));
      await _sync.enqueue(_table, id);
    });
    return (await _get(id))!;
  }

  /// Flips done/undone; returns the updated task.
  Future<DayTask> toggle(String id) async {
    await _db.transaction(() async {
      final row = await _require(id);
      final now = _clock.nowMs();
      await (_db.update(_db.dayTasks)..where((t) => t.id.equals(id))).write(DayTasksCompanion(
            completedAt: Value(row.completedAt == null ? now : null),
            updatedAt: Value(now),
            dirty: const Value(true),
          ));
      await _sync.enqueue(_table, id);
    });
    return (await _get(id))!;
  }

  Future<DayTask> rename(String id, String title) async {
    final clean = Validate.requiredText(title, field: 'title', max: TextLimits.taskTitle, label: 'Task');
    await _db.transaction(() async {
      await _require(id);
      await (_db.update(_db.dayTasks)..where((t) => t.id.equals(id))).write(
        DayTasksCompanion(title: Value(clean), updatedAt: Value(_clock.nowMs()), dirty: const Value(true)),
      );
      await _sync.enqueue(_table, id);
    });
    return (await _get(id))!;
  }

  Future<void> delete(String id) async {
    await _db.transaction(() async {
      if (await _get(id) == null) return;
      final now = _clock.nowMs();
      await (_db.update(_db.dayTasks)..where((t) => t.id.equals(id))).write(
        DayTasksCompanion(deletedAt: Value(now), updatedAt: Value(now), dirty: const Value(true)),
      );
      await _sync.enqueue(_table, id);
    });
  }

  /// Moves a task to another day (appended at the end of that day's list).
  Future<DayTask> moveToDate(String id, LocalDate date) async {
    await _db.transaction(() async {
      final row = await _require(id);
      if (row.localDate == date.toIsoString()) return;
      await (_db.update(_db.dayTasks)..where((t) => t.id.equals(id))).write(DayTasksCompanion(
            localDate: Value(date.toIsoString()),
            sortOrder: Value(await _nextSortOrder(date)),
            updatedAt: Value(_clock.nowMs()),
            dirty: const Value(true),
          ));
      await _sync.enqueue(_table, id);
    });
    return (await _get(id))!;
  }

  Future<void> reorder(LocalDate date, List<String> ids) async {
    await _db.transaction(() async {
      final now = _clock.nowMs();
      for (var i = 0; i < ids.length; i++) {
        final n = await (_db.update(_db.dayTasks)
              ..where((t) =>
                  t.id.equals(ids[i]) &
                  t.localDate.equals(date.toIsoString()) &
                  t.deletedAt.isNull() &
                  t.sortOrder.equals(i).not()))
            .write(DayTasksCompanion(sortOrder: Value(i), updatedAt: Value(now), dirty: const Value(true)));
        if (n > 0) await _sync.enqueue(_table, ids[i]);
      }
    });
  }

  Future<int> _nextSortOrder(LocalDate date) async {
    final maxExpr = _db.dayTasks.sortOrder.max();
    final row = await (_db.selectOnly(_db.dayTasks)
          ..addColumns([maxExpr])
          ..where(_db.dayTasks.localDate.equals(date.toIsoString()) & _db.dayTasks.deletedAt.isNull()))
        .getSingle();
    final max = row.read(maxExpr);
    return max == null ? 0 : max + 1;
  }

  Future<DayTask?> _get(String id) async {
    final row = await (_db.select(_db.dayTasks)..where((t) => t.id.equals(id) & t.deletedAt.isNull()))
        .getSingleOrNull();
    return row == null ? null : _toTask(row);
  }

  Future<DayTaskRow> _require(String id) async {
    final row = await (_db.select(_db.dayTasks)..where((t) => t.id.equals(id) & t.deletedAt.isNull()))
        .getSingleOrNull();
    if (row == null) throw NotFoundException('task', id);
    return row;
  }

  static DayTask _toTask(DayTaskRow r) => DayTask(
        id: r.id,
        userId: r.userId,
        title: r.title,
        localDate: LocalDate.parse(r.localDate),
        completedAt: instantOrNull(r.completedAt),
        sortOrder: r.sortOrder,
        createdAt: instant(r.createdAt),
      );
}
