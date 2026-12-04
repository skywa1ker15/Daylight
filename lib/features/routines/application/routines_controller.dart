import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/domain/limit_policy.dart';
import '../../../core/domain/routine_templates.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/services/entitlement_providers.dart';
import '../../../shared/providers.dart';
import 'routine_editor_draft.dart';

/// Mutations for the routines feature. Every write goes through the
/// repository, which enforces validation and free-plan limits.
final routinesControllerProvider = Provider<RoutinesController>((ref) => RoutinesController(ref));

/// All runs of one routine, newest first.
final routineRunsProvider = StreamProvider.family<List<RoutineRun>, String>(
  (ref, routineId) => ref.watch(routineRepositoryProvider).watchRuns(routineId: routineId),
);

/// Today's status for one routine (null when it doesn't exist any more).
final routineTodayStatusProvider = Provider.family<AsyncValue<RoutineDayStatus?>, String>((ref, routineId) {
  return ref.watch(todayRoutineStatusProvider).whenData((list) {
    for (final s in list) {
      if (s.routine.id == routineId) return s;
    }
    return null;
  });
});

/// Number of custom (non-template) routines, for the free-plan hint.
final customRoutineCountProvider = Provider<AsyncValue<int>>(
  (ref) => ref.watch(routinesProvider).whenData((list) => list.where((r) => r.isCustom).length),
);

class RoutinesController {
  RoutinesController(this._ref);

  final Ref _ref;

  RoutineRepository get _repo => _ref.read(routineRepositoryProvider);
  bool get _premium => _ref.read(premiumProvider);

  /// Whether a new custom routine may be created right now.
  Future<LimitDecision> checkNewRoutine() async =>
      LimitPolicy.canAddCustomRoutine(customCount: await _repo.countCustom(), isPremium: _premium);

  /// Creates an editable copy of a built-in template (always free).
  Future<Routine> addFromTemplate(RoutineTemplate template) => _repo.createFromTemplate(template);

  /// Creates or updates a routine with its steps.
  ///
  /// Throws [ValidationException] / [LimitReachedException] from the
  /// repository; callers show friendly messages.
  Future<Routine> save(RoutineEditorDraft draft) async {
    final errors = draft.validate();
    if (errors.name != null) throw ValidationException('name', errors.name!);
    if (errors.schedule != null) throw ValidationException('schedule', errors.schedule!);
    if (errors.steps != null) throw ValidationException('steps', errors.steps!);

    final id = draft.routineId;
    if (id == null) return _repo.create(draft.toRoutineDraft(), isPremium: _premium);

    final existing = await _repo.getRoutine(id);
    if (existing == null) throw NotFoundException('routine', id);
    final updated = await _repo.update(existing.copyWith(
      name: draft.name,
      description: draft.description.trim().isEmpty ? null : draft.description,
      icon: draft.icon,
      color: draft.color,
      timeOfDay: draft.timeOfDay,
      schedule: draft.schedule,
      reminderMinutes: draft.reminderMinutes,
    ));

    // Sync steps: remove deleted, update changed, add new, then order.
    final saved = await _repo.getSteps(id);
    final keptIds = draft.steps.map((s) => s.id).whereType<String>().toSet();
    for (final s in saved) {
      if (!keptIds.contains(s.id)) await _repo.removeStep(s.id);
    }
    final byId = {for (final s in saved) s.id: s};
    final orderedIds = <String>[];
    for (final e in draft.steps) {
      final existingStep = e.id == null ? null : byId[e.id];
      if (existingStep == null) {
        final created = await _repo.addStep(id, e.toDraft());
        orderedIds.add(created.id);
      } else {
        if (e.differsFrom(existingStep)) {
          await _repo.updateStep(existingStep.copyWith(
            title: e.title,
            description: (e.description?.trim().isEmpty ?? true) ? null : e.description,
            durationMinutes: e.durationMinutes,
          ));
        }
        orderedIds.add(existingStep.id);
      }
    }
    await _repo.reorderSteps(id, orderedIds);
    return updated;
  }

  /// Soft-deletes a routine with its steps and history.
  Future<void> delete(String routineId) => _repo.delete(routineId);

  // ------------------------------------------------------------------ runs

  /// Starts today's run or resumes the one in progress.
  Future<RoutineRun> startRun(String routineId) => _repo.startRun(routineId, _ref.read(todayProvider));

  Future<RoutineRun> toggleStep(String runId, String stepId, bool done) => _repo.toggleStep(runId, stepId, done);

  Future<RoutineRun> completeRun(String runId) => _repo.completeRun(runId);

  Future<RoutineRun> exitRun(String runId) => _repo.exitRun(runId);
}
