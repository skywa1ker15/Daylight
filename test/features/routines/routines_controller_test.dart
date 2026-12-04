import 'package:daylight/core/database/app_database.dart';
import 'package:daylight/core/domain/routine_templates.dart';
import 'package:daylight/core/domain/schedule.dart';
import 'package:daylight/core/errors/app_exception.dart';
import 'package:daylight/core/services/entitlement_providers.dart';
import 'package:daylight/features/routines/application/routine_editor_draft.dart';
import 'package:daylight/features/routines/application/routines_controller.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/database/test_database.dart';

void main() {
  late AppDatabase db;
  late FixedClock clock;

  ProviderContainer container({bool premium = false}) {
    final c = ProviderContainer(overrides: [
      databaseProvider.overrideWithValue(db),
      clockProvider.overrideWithValue(clock),
      premiumProvider.overrideWithValue(premium),
    ]);
    addTearDown(c.dispose);
    return c;
  }

  setUp(() {
    db = newTestDatabase();
    clock = FixedClock(DateTime(2026, 3, 11, 8)); // Wednesday
  });

  tearDown(() => db.close());

  RoutineEditorDraft draft(String name, List<String> steps) => RoutineEditorDraft(
        name: name,
        steps: [
          for (var i = 0; i < steps.length; i++) EditableStep(localKey: 'k$i', title: steps[i]),
        ],
      );

  group('saving routines', () {
    test('creates a custom routine with its steps', () async {
      final c = container();
      final ctrl = c.read(routinesControllerProvider);
      final d = draft('Focus', ['Clear desk', 'Deep work'])
        ..description = 'Get into the zone'
        ..icon = 'focus'
        ..scheduleType = ScheduleType.weekdays
        ..weekdays = {1, 3, 5}
        ..reminderMinutes = 9 * 60
        ..steps.first = EditableStep(localKey: 'k0', title: 'Clear desk', durationMinutes: 3);
      final r = await ctrl.save(d);

      expect(r.name, 'Focus');
      expect(r.isCustom, isTrue);
      expect(r.schedule.weekdays, {1, 3, 5});
      expect(r.reminderMinutes, 540);
      final steps = await c.read(routineRepositoryProvider).getSteps(r.id);
      expect(steps.map((s) => s.title), ['Clear desk', 'Deep work']);
      expect(steps.first.durationMinutes, 3);
    });

    test('rejects missing name and missing steps with friendly messages', () async {
      final ctrl = container().read(routinesControllerProvider);
      await expectLater(
        ctrl.save(draft('  ', ['a'])),
        throwsA(isA<ValidationException>().having((e) => e.userMessage, 'msg', 'Give your routine a name.')),
      );
      await expectLater(
        ctrl.save(draft('Name', [])),
        throwsA(isA<ValidationException>().having((e) => e.field, 'field', 'steps')),
      );
      final noDays = draft('Name', ['a'])
        ..scheduleType = ScheduleType.weekdays
        ..weekdays = {};
      await expectLater(ctrl.save(noDays), throwsA(isA<ValidationException>()));
    });

    test('editing reorders, updates, removes and adds steps', () async {
      final c = container();
      final ctrl = c.read(routinesControllerProvider);
      final repo = c.read(routineRepositoryProvider);
      final r = await ctrl.save(draft('Evening', ['A', 'B', 'C']));
      final saved = await repo.getSteps(r.id);

      final edit = RoutineEditorDraft.fromRoutine((await repo.getRoutine(r.id))!, saved)..name = 'Evening wind-down';
      // C first, B renamed, A removed, D added.
      edit.steps = [
        edit.steps[2],
        edit.steps[1].copyWith(title: 'B2', description: 'note', durationMinutes: 4),
        EditableStep(localKey: 'new', title: 'D'),
      ];
      await ctrl.save(edit);

      final after = await repo.getSteps(r.id);
      expect(after.map((s) => s.title), ['C', 'B2', 'D']);
      expect(after.map((s) => s.position), [0, 1, 2]);
      expect(after[1].description, 'note');
      expect(after[1].durationMinutes, 4);
      expect(after[0].id, saved[2].id, reason: 'existing steps keep their identity');
      expect((await repo.getRoutine(r.id))!.name, 'Evening wind-down');
    });

    test('delete removes the routine', () async {
      final c = container();
      final ctrl = c.read(routinesControllerProvider);
      final r = await ctrl.save(draft('Temp', ['x']));
      await ctrl.delete(r.id);
      expect(await c.read(routineRepositoryProvider).getRoutine(r.id), isNull);
    });
  });

  group('limits and templates', () {
    test('free users can create two custom routines; templates never count', () async {
      final c = container();
      final ctrl = c.read(routinesControllerProvider);
      await ctrl.addFromTemplate(kMorningTemplate);
      await ctrl.addFromTemplate(kWorkoutTemplate);
      expect((await ctrl.checkNewRoutine()).allowed, isTrue);
      await ctrl.save(draft('One', ['a']));
      await ctrl.save(draft('Two', ['a']));

      final decision = await ctrl.checkNewRoutine();
      expect(decision.blocked, isTrue);
      expect(decision.message, contains('2 custom routines'));
      await expectLater(ctrl.save(draft('Three', ['a'])), throwsA(isA<LimitReachedException>()));

      // Templates are still free.
      final study = await ctrl.addFromTemplate(kStudyTemplate);
      expect(study.templateKey, 'study');
      final steps = await c.read(routineRepositoryProvider).getSteps(study.id);
      expect(steps.map((s) => s.title), kStudyTemplate.steps.map((s) => s.title));
    });

    test('premium users have no custom routine limit', () async {
      final ctrl = container(premium: true).read(routinesControllerProvider);
      for (var i = 0; i < 4; i++) {
        await ctrl.save(draft('R$i', ['a']));
      }
      expect((await ctrl.checkNewRoutine()).allowed, isTrue);
    });

    test('template copies are editable', () async {
      final c = container();
      final ctrl = c.read(routinesControllerProvider);
      final r = await ctrl.addFromTemplate(kEveningTemplate);
      final repo = c.read(routineRepositoryProvider);
      final edit = RoutineEditorDraft.fromRoutine(r, await repo.getSteps(r.id))..name = 'My evening';
      edit.steps = edit.steps.reversed.toList();
      await ctrl.save(edit);
      final after = await repo.getSteps(r.id);
      expect(after.first.title, kEveningTemplate.steps.last.title);
      expect((await repo.getRoutine(r.id))!.templateKey, 'evening');
    });
  });

  group('run lifecycle', () {
    test('start, toggle, pause/resume, complete', () async {
      final c = container();
      final ctrl = c.read(routinesControllerProvider);
      final repo = c.read(routineRepositoryProvider);
      final r = await ctrl.save(draft('Morning', ['Water', 'Stretch']));
      final steps = await repo.getSteps(r.id);

      final run = await ctrl.startRun(r.id);
      expect(run.isInProgress, isTrue);
      var updated = await ctrl.toggleStep(run.id, steps[0].id, true);
      expect(updated.completedStepIds, [steps[0].id]);
      updated = await ctrl.toggleStep(run.id, steps[0].id, false);
      expect(updated.completedStepIds, isEmpty);
      await ctrl.toggleStep(run.id, steps[0].id, true);

      // "Pause" = leave; starting again resumes the same run.
      final resumed = await ctrl.startRun(r.id);
      expect(resumed.id, run.id);
      expect(resumed.completedStepIds, [steps[0].id]);

      await expectLater(ctrl.completeRun(run.id), throwsA(isA<InvalidStateException>()));
      await ctrl.toggleStep(run.id, steps[1].id, true);
      final done = await ctrl.completeRun(run.id);
      expect(done.isCompleted, isTrue);

      final status = await c.read(routineRepositoryProvider).loadDayStatuses(LocalDate.today(clock));
      expect(status.single.isCompletedToday, isTrue);
    });

    test('exit keeps the run as exited in history', () async {
      final c = container();
      final ctrl = c.read(routinesControllerProvider);
      final r = await ctrl.save(draft('Study', ['Goal']));
      final run = await ctrl.startRun(r.id);
      final exited = await ctrl.exitRun(run.id);
      expect(exited.status, RoutineRunStatus.exited);
      final runs = await c.read(routineRepositoryProvider).watchRuns(routineId: r.id).first;
      expect(runs.single.status, RoutineRunStatus.exited);
      // A new start creates a fresh run.
      final again = await ctrl.startRun(r.id);
      expect(again.id, isNot(run.id));
    });
  });
}
