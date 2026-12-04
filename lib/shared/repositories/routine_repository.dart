import 'package:drift/drift.dart';

import '../../core/database/app_database.dart';
import '../../core/domain/daily_progress.dart';
import '../../core/domain/dates.dart';
import '../../core/domain/habit_history.dart';
import '../../core/domain/limit_policy.dart';
import '../../core/domain/routine_templates.dart';
import '../../core/domain/schedule.dart';
import '../../core/errors/app_exception.dart';
import '../../core/sync/sync_engine.dart';
import '../../core/utilities/ids.dart';
import '../../core/utilities/json_lists.dart';
import '../../core/utilities/validation.dart';
import '../models/routine.dart';
import 'repository_support.dart';

class RoutineRepository {
  RoutineRepository(this._db, this._clock, this._sync);

  final AppDatabase _db;
  final Clock _clock;
  final SyncEngine _sync;

  static const String _routinesTable = 'routines';
  static const String _stepsTable = 'routine_steps';
  static const String _runsTable = 'routine_completions';

  LocalDate get _today => LocalDate.today(_clock);

  // ---------------------------------------------------------------- queries

  /// All live, non-archived routines in display order.
  Stream<List<Routine>> watchAll() => (_db.select(_db.routines)
        ..where((r) => r.deletedAt.isNull() & r.archivedAt.isNull())
        ..orderBy([(r) => OrderingTerm.asc(r.sortOrder), (r) => OrderingTerm.asc(r.createdAt)]))
      .watch()
      .map((rows) => rows.map(_toRoutine).toList());

  Stream<Routine?> watchRoutine(String id) =>
      (_db.select(_db.routines)..where((r) => r.id.equals(id) & r.deletedAt.isNull()))
          .watchSingleOrNull()
          .map((r) => r == null ? null : _toRoutine(r));

  Future<Routine?> getRoutine(String id) async {
    final row = await _liveRoutine(id);
    return row == null ? null : _toRoutine(row);
  }

  Stream<List<RoutineStep>> watchSteps(String routineId) => _stepsQuery(routineId).watch().map(
        (rows) => rows.map(_toStep).toList(),
      );

  Future<List<RoutineStep>> getSteps(String routineId) async =>
      (await _stepsQuery(routineId).get()).map(_toStep).toList();

  /// Custom (non-template) routines that count towards the free limit.
  Future<int> countCustom() async {
    final count = _db.routines.id.count();
    final row = await (_db.selectOnly(_db.routines)
          ..addColumns([count])
          ..where(_db.routines.deletedAt.isNull() &
              _db.routines.archivedAt.isNull() &
              _db.routines.templateKey.isNull()))
        .getSingle();
    return row.read(count) ?? 0;
  }

  // -------------------------------------------------------------- mutations

  /// Creates a custom routine with its steps. Free users may have at most
  /// [LimitPolicy.freeCustomRoutines] custom routines.
  Future<Routine> create(RoutineDraft draft, {required bool isPremium}) async {
    final validated = _validateDraft(draft);
    final id = newId();
    await _db.transaction(() async {
      LimitPolicy.canAddCustomRoutine(customCount: await countCustom(), isPremium: isPremium).throwIfBlocked();
      await _insertRoutine(id, validated, templateKey: null);
    });
    return (await getRoutine(id))!;
  }

  /// Creates an editable routine (with steps) from a built-in template.
  /// Templates are free and never count towards the custom-routine limit.
  Future<Routine> createFromTemplate(RoutineTemplate template) async {
    final draft = RoutineDraft(
      name: template.name,
      description: template.description,
      icon: template.icon,
      color: template.color,
      timeOfDay: template.timeOfDay,
      schedule: template.schedule,
      steps: [
        for (final s in template.steps)
          RoutineStepDraft(title: s.title, description: s.description, durationMinutes: s.durationMinutes),
      ],
    );
    final validated = _validateDraft(draft);
    final id = newId();
    await _db.transaction(() => _insertRoutine(id, validated, templateKey: template.key));
    return (await getRoutine(id))!;
  }

  Future<Routine> update(Routine routine) async {
    final name = Validate.requiredText(routine.name, field: 'name', max: TextLimits.name);
    final description =
        Validate.optionalText(routine.description, field: 'description', max: TextLimits.description);
    final icon = Validate.requiredText(routine.icon, field: 'icon', max: 40, label: 'Icon');
    final reminder = Validate.minutesOfDay(routine.reminderMinutes, field: 'reminder');
    _validateSchedule(routine.schedule);
    await _db.transaction(() async {
      await _requireRoutine(routine.id);
      await (_db.update(_db.routines)..where((r) => r.id.equals(routine.id))).write(RoutinesCompanion(
            name: Value(name),
            description: Value(description),
            icon: Value(icon),
            color: Value(routine.color),
            timeOfDay: Value(routine.timeOfDay.name),
            scheduleType: Value(routine.schedule.type.name),
            weekdayMask: Value(routine.schedule.weekdayMask),
            reminderMinutes: Value(reminder),
            sortOrder: Value(routine.sortOrder),
            updatedAt: Value(_clock.nowMs()),
            dirty: const Value(true),
          ));
      await _sync.enqueue(_routinesTable, routine.id);
    });
    return (await getRoutine(routine.id))!;
  }

  /// Soft-deletes the routine, its steps and its run history.
  Future<void> delete(String id) async {
    await _db.transaction(() async {
      if (await _liveRoutine(id) == null) return;
      final now = _clock.nowMs();
      await (_db.update(_db.routines)..where((r) => r.id.equals(id))).write(
        RoutinesCompanion(deletedAt: Value(now), updatedAt: Value(now), dirty: const Value(true)),
      );
      await _sync.enqueue(_routinesTable, id);
      for (final s in await _stepsQuery(id).get()) {
        await _tombstoneStep(s.id, now);
      }
      final runs = await (_db.select(_db.routineCompletions)
            ..where((c) => c.routineId.equals(id) & c.deletedAt.isNull()))
          .get();
      for (final run in runs) {
        await (_db.update(_db.routineCompletions)..where((c) => c.id.equals(run.id))).write(
          RoutineCompletionsCompanion(deletedAt: Value(now), updatedAt: Value(now), dirty: const Value(true)),
        );
        await _sync.enqueue(_runsTable, run.id);
      }
    });
  }

  Future<void> reorder(List<String> routineIds) async {
    await _db.transaction(() async {
      final now = _clock.nowMs();
      for (var i = 0; i < routineIds.length; i++) {
        final n = await (_db.update(_db.routines)
              ..where((r) => r.id.equals(routineIds[i]) & r.deletedAt.isNull() & r.sortOrder.equals(i).not()))
            .write(RoutinesCompanion(sortOrder: Value(i), updatedAt: Value(now), dirty: const Value(true)));
        if (n > 0) await _sync.enqueue(_routinesTable, routineIds[i]);
      }
    });
  }

  // ------------------------------------------------------------------ steps

  Future<RoutineStep> addStep(String routineId, RoutineStepDraft draft) async {
    final step = _validateStep(draft);
    final id = newId();
    await _db.transaction(() async {
      await _requireRoutine(routineId);
      final steps = await _stepsQuery(routineId).get();
      final now = _clock.nowMs();
      await _db.into(_db.routineSteps).insert(RoutineStepsCompanion.insert(
            id: id,
            routineId: routineId,
            title: step.title,
            description: Value(step.description),
            position: steps.isEmpty ? 0 : steps.last.position + 1,
            durationMinutes: Value(step.durationMinutes),
            updatedAt: now,
          ));
      await _sync.enqueue(_stepsTable, id);
      await _touchRoutine(routineId, now);
    });
    return _toStep(await (_db.select(_db.routineSteps)..where((s) => s.id.equals(id))).getSingle());
  }

  Future<RoutineStep> updateStep(RoutineStep step) async {
    final v = _validateStep(
      RoutineStepDraft(title: step.title, description: step.description, durationMinutes: step.durationMinutes),
    );
    await _db.transaction(() async {
      final existing = await (_db.select(_db.routineSteps)
            ..where((s) => s.id.equals(step.id) & s.deletedAt.isNull()))
          .getSingleOrNull();
      if (existing == null) throw NotFoundException('routine_step', step.id);
      final now = _clock.nowMs();
      await (_db.update(_db.routineSteps)..where((s) => s.id.equals(step.id))).write(RoutineStepsCompanion(
            title: Value(v.title),
            description: Value(v.description),
            durationMinutes: Value(v.durationMinutes),
            updatedAt: Value(now),
            dirty: const Value(true),
          ));
      await _sync.enqueue(_stepsTable, step.id);
      await _touchRoutine(existing.routineId, now);
    });
    return _toStep(await (_db.select(_db.routineSteps)..where((s) => s.id.equals(step.id))).getSingle());
  }

  /// Removes a step and closes the gap in positions.
  Future<void> removeStep(String stepId) async {
    await _db.transaction(() async {
      final existing = await (_db.select(_db.routineSteps)
            ..where((s) => s.id.equals(stepId) & s.deletedAt.isNull()))
          .getSingleOrNull();
      if (existing == null) return;
      final now = _clock.nowMs();
      await _tombstoneStep(stepId, now);
      final remaining = await _stepsQuery(existing.routineId).get();
      await _renumber(remaining.map((s) => s.id).toList(), remaining, now);
      await _touchRoutine(existing.routineId, now);
    });
  }

  /// Sets the step order. [stepIds] must contain exactly the routine's steps.
  Future<void> reorderSteps(String routineId, List<String> stepIds) async {
    await _db.transaction(() async {
      final steps = await _stepsQuery(routineId).get();
      final current = steps.map((s) => s.id).toSet();
      if (current.length != stepIds.length || !current.containsAll(stepIds)) {
        throw const ValidationException('steps', 'The step list changed. Please try again.');
      }
      final now = _clock.nowMs();
      await _renumber(stepIds, steps, now);
      await _touchRoutine(routineId, now);
    });
  }

  // ------------------------------------------------------------------- runs

  /// Starts a run for [date], or resumes today's in-progress run.
  Future<RoutineRun> startRun(String routineId, LocalDate date) async {
    if (date > _today) {
      throw const ValidationException('date', 'You can\'t start a routine for a future day.');
    }
    late String runId;
    await _db.transaction(() async {
      await _requireRoutine(routineId);
      final open = await (_db.select(_db.routineCompletions)
            ..where((c) =>
                c.routineId.equals(routineId) &
                c.localDate.equals(date.toIsoString()) &
                c.status.equals(RoutineRunStatus.inProgress.name) &
                c.deletedAt.isNull())
            ..orderBy([(c) => OrderingTerm.desc(c.startedAt)])
            ..limit(1))
          .getSingleOrNull();
      if (open != null) {
        runId = open.id;
        return;
      }
      final steps = await _stepsQuery(routineId).get();
      if (steps.isEmpty) {
        throw const ValidationException('steps', 'Add at least one step before starting this routine.');
      }
      final now = _clock.nowMs();
      runId = newId();
      await _db.into(_db.routineCompletions).insert(RoutineCompletionsCompanion.insert(
            id: runId,
            routineId: routineId,
            userId: await currentOwnerId(_db),
            localDate: date.toIsoString(),
            startedAt: now,
            totalSteps: steps.length,
            status: RoutineRunStatus.inProgress.name,
            updatedAt: now,
          ));
      await _sync.enqueue(_runsTable, runId);
    });
    return (await getRun(runId))!;
  }

  Future<RoutineRun?> getRun(String runId) async {
    final row = await (_db.select(_db.routineCompletions)
          ..where((c) => c.id.equals(runId) & c.deletedAt.isNull()))
        .getSingleOrNull();
    return row == null ? null : _toRun(row);
  }

  Stream<RoutineRun?> watchRun(String runId) => (_db.select(_db.routineCompletions)
        ..where((c) => c.id.equals(runId) & c.deletedAt.isNull()))
      .watchSingleOrNull()
      .map((r) => r == null ? null : _toRun(r));

  /// Marks [stepId] done/undone in an in-progress run.
  Future<RoutineRun> toggleStep(String runId, String stepId, bool done) async {
    await _db.transaction(() async {
      final run = await _requireOpenRun(runId);
      final step = await (_db.select(_db.routineSteps)
            ..where((s) => s.id.equals(stepId) & s.routineId.equals(run.routineId) & s.deletedAt.isNull()))
          .getSingleOrNull();
      if (step == null) throw NotFoundException('routine_step', stepId);
      final ids = JsonColumns.decodeStringList(run.completedStepIds).toList();
      final has = ids.contains(stepId);
      if (done == has) return;
      done ? ids.add(stepId) : ids.remove(stepId);
      final total = (await _stepsQuery(run.routineId).get()).length;
      final now = _clock.nowMs();
      await (_db.update(_db.routineCompletions)..where((c) => c.id.equals(runId))).write(
        RoutineCompletionsCompanion(
          completedStepIds: Value(JsonColumns.encodeStringList(ids)),
          totalSteps: Value(total),
          updatedAt: Value(now),
          dirty: const Value(true),
        ),
      );
      await _sync.enqueue(_runsTable, runId);
    });
    return (await getRun(runId))!;
  }

  /// Finishes a run. Every current step must be done unless
  /// [markRemainingDone] is true (then the remaining steps are ticked off).
  Future<RoutineRun> completeRun(String runId, {bool markRemainingDone = false}) async {
    await _db.transaction(() async {
      final run = await _requireOpenRun(runId);
      final steps = await _stepsQuery(run.routineId).get();
      final stepIds = steps.map((s) => s.id).toList();
      final done = JsonColumns.decodeStringList(run.completedStepIds).toSet();
      final allDone = stepIds.every(done.contains);
      if (!allDone && !markRemainingDone) {
        throw const InvalidStateException('Complete every step first, or exit the routine.');
      }
      final now = _clock.nowMs();
      await (_db.update(_db.routineCompletions)..where((c) => c.id.equals(runId))).write(
        RoutineCompletionsCompanion(
          completedStepIds: Value(JsonColumns.encodeStringList(stepIds)),
          totalSteps: Value(stepIds.length),
          status: Value(RoutineRunStatus.completed.name),
          completedAt: Value(now),
          updatedAt: Value(now),
          dirty: const Value(true),
        ),
      );
      await _sync.enqueue(_runsTable, runId);
    });
    return (await getRun(runId))!;
  }

  /// Leaves a run without completing it (kept in history as exited).
  Future<RoutineRun> exitRun(String runId) async {
    await _db.transaction(() async {
      await _requireOpenRun(runId);
      final now = _clock.nowMs();
      await (_db.update(_db.routineCompletions)..where((c) => c.id.equals(runId))).write(
        RoutineCompletionsCompanion(
          status: Value(RoutineRunStatus.exited.name),
          updatedAt: Value(now),
          dirty: const Value(true),
        ),
      );
      await _sync.enqueue(_runsTable, runId);
    });
    return (await getRun(runId))!;
  }

  Stream<List<RoutineRun>> watchRuns({String? routineId, LocalDate? from, LocalDate? to}) {
    final query = _db.select(_db.routineCompletions)
      ..where((c) {
        Expression<bool> e = c.deletedAt.isNull();
        if (routineId != null) e = e & c.routineId.equals(routineId);
        if (from != null) e = e & c.localDate.isBiggerOrEqualValue(from.toIsoString());
        if (to != null) e = e & c.localDate.isSmallerOrEqualValue(to.toIsoString());
        return e;
      })
      ..orderBy([(c) => OrderingTerm.desc(c.localDate), (c) => OrderingTerm.desc(c.startedAt)]);
    return query.watch().map((rows) => rows.map(_toRun).toList());
  }

  // ------------------------------------------------------------- aggregates

  /// Routines with due/completed/in-progress state for [date].
  Stream<List<RoutineDayStatus>> watchDayStatuses(LocalDate date) => watchTables(
        _db,
        {_db.routines, _db.routineSteps, _db.routineCompletions},
        () => loadDayStatuses(date),
      );

  Future<List<RoutineDayStatus>> loadDayStatuses(LocalDate date) async {
    final routines = await (_db.select(_db.routines)
          ..where((r) => r.deletedAt.isNull() & r.archivedAt.isNull())
          ..orderBy([(r) => OrderingTerm.asc(r.sortOrder), (r) => OrderingTerm.asc(r.createdAt)]))
        .get();
    if (routines.isEmpty) return const [];
    final ids = routines.map((r) => r.id).toList();
    final stepCount = _db.routineSteps.id.count();
    final counts = await (_db.selectOnly(_db.routineSteps)
          ..addColumns([_db.routineSteps.routineId, stepCount])
          ..where(_db.routineSteps.routineId.isIn(ids) & _db.routineSteps.deletedAt.isNull())
          ..groupBy([_db.routineSteps.routineId]))
        .get();
    final stepsByRoutine = {for (final c in counts) c.read(_db.routineSteps.routineId)!: c.read(stepCount) ?? 0};
    final weekStart = date.startOfWeek();
    final runs = await (_db.select(_db.routineCompletions)
          ..where((c) =>
              c.routineId.isIn(ids) &
              c.deletedAt.isNull() &
              c.localDate.isBiggerOrEqualValue(weekStart.toIsoString()) &
              c.localDate.isSmallerOrEqualValue(date.toIsoString())))
        .get();
    return [
      for (final row in routines)
        () {
          final routine = _toRoutine(row);
          final mine = runs.where((r) => r.routineId == row.id).toList();
          final completedDays = mine
              .where((r) => r.status == RoutineRunStatus.completed.name)
              .map((r) => r.localDate)
              .toSet();
          final completedToday = completedDays.contains(date.toIsoString());
          final open = mine
              .where((r) => r.localDate == date.toIsoString() && r.status == RoutineRunStatus.inProgress.name)
              .toList()
            ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
          final earlierThisWeek = completedDays.where((d) => d != date.toIsoString()).length;
          return RoutineDayStatus(
            routine: routine,
            date: date,
            stepCount: stepsByRoutine[row.id] ?? 0,
            isDue: date >= routine.createdOn &&
                DailyProgress.isHabitDue(
                  schedule: routine.schedule,
                  date: date,
                  completionsThisWeekBeforeDate: earlierThisWeek,
                  completedOnDate: completedToday,
                ),
            isCompletedToday: completedToday,
            activeRun: open.isEmpty ? null : _toRun(open.first),
          );
        }(),
    ];
  }

  /// Routine histories (days with a completed run) for insights.
  Stream<List<RoutineHistory>> watchHistories() => watchTables(
        _db,
        {_db.routines, _db.routineCompletions},
        loadHistories,
      );

  Future<List<RoutineHistory>> loadHistories() async {
    final routines = await (_db.select(_db.routines)..where((r) => r.deletedAt.isNull())).get();
    if (routines.isEmpty) return const [];
    final runs = await (_db.select(_db.routineCompletions)
          ..where((c) => c.deletedAt.isNull() & c.status.equals(RoutineRunStatus.completed.name)))
        .get();
    final byRoutine = <String, Set<LocalDate>>{};
    for (final r in runs) {
      final d = LocalDate.tryParse(r.localDate);
      if (d != null) byRoutine.putIfAbsent(r.routineId, () => {}).add(d);
    }
    return [
      for (final r in routines)
        () {
          final routine = _toRoutine(r);
          return RoutineHistory(
            routineId: r.id,
            schedule: routine.schedule,
            createdOn: routine.createdOn,
            completedDates: byRoutine[r.id] ?? const {},
            archivedOn: routine.archivedAt == null ? null : LocalDate.fromDateTime(routine.archivedAt!.toLocal()),
          );
        }(),
    ];
  }

  // ---------------------------------------------------------------- helpers

  Future<void> _insertRoutine(String id, _ValidDraft d, {required String? templateKey}) async {
    final now = _clock.nowMs();
    final maxExpr = _db.routines.sortOrder.max();
    final maxRow = await (_db.selectOnly(_db.routines)
          ..addColumns([maxExpr])
          ..where(_db.routines.deletedAt.isNull()))
        .getSingle();
    final sortOrder = (maxRow.read(maxExpr) ?? -1) + 1;
    await _db.into(_db.routines).insert(RoutinesCompanion.insert(
          id: id,
          userId: await currentOwnerId(_db),
          name: d.name,
          description: Value(d.description),
          icon: d.icon,
          color: d.color,
          templateKey: Value(templateKey),
          timeOfDay: Value(d.timeOfDay.name),
          scheduleType: d.schedule.type.name,
          weekdayMask: d.schedule.weekdayMask,
          reminderMinutes: Value(d.reminderMinutes),
          sortOrder: Value(sortOrder),
          createdAt: now,
          updatedAt: now,
        ));
    await _sync.enqueue(_routinesTable, id);
    for (var i = 0; i < d.steps.length; i++) {
      final stepId = newId();
      final s = d.steps[i];
      await _db.into(_db.routineSteps).insert(RoutineStepsCompanion.insert(
            id: stepId,
            routineId: id,
            title: s.title,
            description: Value(s.description),
            position: i,
            durationMinutes: Value(s.durationMinutes),
            updatedAt: now,
          ));
      await _sync.enqueue(_stepsTable, stepId);
    }
  }

  _ValidDraft _validateDraft(RoutineDraft d) {
    _validateSchedule(d.schedule);
    return _ValidDraft(
      name: Validate.requiredText(d.name, field: 'name', max: TextLimits.name),
      description: Validate.optionalText(d.description, field: 'description', max: TextLimits.description),
      icon: Validate.requiredText(d.icon, field: 'icon', max: 40, label: 'Icon'),
      color: d.color,
      timeOfDay: d.timeOfDay,
      schedule: d.schedule,
      reminderMinutes: Validate.minutesOfDay(d.reminderMinutes, field: 'reminder'),
      steps: d.steps.map(_validateStep).toList(),
    );
  }

  static RoutineStepDraft _validateStep(RoutineStepDraft s) {
    final minutes = s.durationMinutes;
    if (minutes != null && (minutes < 1 || minutes > 600)) {
      throw const ValidationException('durationMinutes', 'Duration must be between 1 and 600 minutes.');
    }
    return RoutineStepDraft(
      title: Validate.requiredText(s.title, field: 'title', max: TextLimits.stepTitle, label: 'Step title'),
      description: Validate.optionalText(s.description, field: 'description', max: TextLimits.description),
      durationMinutes: minutes,
    );
  }

  static void _validateSchedule(HabitSchedule s) {
    if (!s.isValid) {
      throw const ValidationException('schedule', 'Choose at least one day of the week.');
    }
  }

  SimpleSelectStatement<$RoutineStepsTable, RoutineStepRow> _stepsQuery(String routineId) =>
      _db.select(_db.routineSteps)
        ..where((s) => s.routineId.equals(routineId) & s.deletedAt.isNull())
        ..orderBy([(s) => OrderingTerm.asc(s.position), (s) => OrderingTerm.asc(s.id)]);

  Future<void> _renumber(List<String> orderedIds, List<RoutineStepRow> rows, int now) async {
    final positions = {for (final r in rows) r.id: r.position};
    for (var i = 0; i < orderedIds.length; i++) {
      if (positions[orderedIds[i]] == i) continue;
      await (_db.update(_db.routineSteps)..where((s) => s.id.equals(orderedIds[i]))).write(
        RoutineStepsCompanion(position: Value(i), updatedAt: Value(now), dirty: const Value(true)),
      );
      await _sync.enqueue(_stepsTable, orderedIds[i]);
    }
  }

  Future<void> _tombstoneStep(String id, int now) async {
    await (_db.update(_db.routineSteps)..where((s) => s.id.equals(id))).write(
      RoutineStepsCompanion(deletedAt: Value(now), updatedAt: Value(now), dirty: const Value(true)),
    );
    await _sync.enqueue(_stepsTable, id);
  }

  Future<void> _touchRoutine(String id, int now) async {
    await (_db.update(_db.routines)..where((r) => r.id.equals(id))).write(
      RoutinesCompanion(updatedAt: Value(now), dirty: const Value(true)),
    );
    await _sync.enqueue(_routinesTable, id);
  }

  Future<RoutineRow?> _liveRoutine(String id) =>
      (_db.select(_db.routines)..where((r) => r.id.equals(id) & r.deletedAt.isNull())).getSingleOrNull();

  Future<RoutineRow> _requireRoutine(String id) async {
    final row = await _liveRoutine(id);
    if (row == null) throw NotFoundException('routine', id);
    return row;
  }

  Future<RoutineCompletionRow> _requireOpenRun(String runId) async {
    final run = await (_db.select(_db.routineCompletions)
          ..where((c) => c.id.equals(runId) & c.deletedAt.isNull()))
        .getSingleOrNull();
    if (run == null) throw NotFoundException('routine_run', runId);
    if (run.status != RoutineRunStatus.inProgress.name) {
      throw const InvalidStateException('This routine run has already finished.');
    }
    return run;
  }

  static Routine _toRoutine(RoutineRow r) => Routine(
        id: r.id,
        userId: r.userId,
        name: r.name,
        description: r.description,
        icon: r.icon,
        color: r.color,
        templateKey: r.templateKey,
        timeOfDay: RoutineTimeOfDay.fromName(r.timeOfDay),
        schedule: scheduleFromColumns(r.scheduleType, r.weekdayMask, 1),
        reminderMinutes: r.reminderMinutes,
        sortOrder: r.sortOrder,
        createdAt: instant(r.createdAt),
        archivedAt: instantOrNull(r.archivedAt),
        updatedAt: instant(r.updatedAt),
      );

  static RoutineStep _toStep(RoutineStepRow s) => RoutineStep(
        id: s.id,
        routineId: s.routineId,
        title: s.title,
        description: s.description,
        position: s.position,
        durationMinutes: s.durationMinutes,
      );

  static RoutineRun _toRun(RoutineCompletionRow c) => RoutineRun(
        id: c.id,
        routineId: c.routineId,
        userId: c.userId,
        localDate: LocalDate.parse(c.localDate),
        startedAt: instant(c.startedAt),
        completedAt: instantOrNull(c.completedAt),
        completedStepIds: JsonColumns.decodeStringList(c.completedStepIds),
        totalSteps: c.totalSteps,
        status: RoutineRunStatus.fromName(c.status),
      );
}

class _ValidDraft {
  const _ValidDraft({
    required this.name,
    required this.description,
    required this.icon,
    required this.color,
    required this.timeOfDay,
    required this.schedule,
    required this.reminderMinutes,
    required this.steps,
  });

  final String name;
  final String? description;
  final String icon;
  final int color;
  final RoutineTimeOfDay timeOfDay;
  final HabitSchedule schedule;
  final int? reminderMinutes;
  final List<RoutineStepDraft> steps;
}
