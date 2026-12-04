import 'package:daylight/core/domain/routine_templates.dart';
import 'package:daylight/core/domain/schedule.dart';
import 'package:daylight/core/errors/app_exception.dart';
import 'package:daylight/shared/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

void main() {
  late Harness h;
  setUp(() => h = Harness());
  tearDown(() => h.dispose());

  RoutineDraft draft(String name, [List<String> steps = const ['One', 'Two']]) => RoutineDraft(
        name: name,
        icon: 'sun',
        color: 0xFFF2A93B,
        steps: [for (final s in steps) RoutineStepDraft(title: s)],
      );

  group('creation', () {
    test('createFromTemplate copies the template steps in a transaction', () async {
      final r = await h.routines.createFromTemplate(kMorningTemplate);
      expect(r.templateKey, 'morning');
      expect(r.isCustom, isFalse);
      expect(r.timeOfDay, RoutineTimeOfDay.morning);
      final steps = await h.routines.getSteps(r.id);
      expect(steps.map((s) => s.title), kMorningTemplate.steps.map((s) => s.title));
      expect(steps.map((s) => s.position), [0, 1, 2, 3, 4, 5]);
      expect(await h.queued('routine_steps'), hasLength(6));
      expect(await h.routines.countCustom(), 0);
    });

    test('free plan: 2 custom routines; templates unlimited; premium unlimited', () async {
      await h.routines.create(draft('A'), isPremium: false);
      await h.routines.create(draft('B'), isPremium: false);
      await expectLater(h.routines.create(draft('C'), isPremium: false), throwsA(isA<LimitReachedException>()));
      for (final t in kRoutineTemplates) {
        await h.routines.createFromTemplate(t);
      }
      await h.routines.create(draft('C'), isPremium: true);
      expect(await h.routines.countCustom(), 3);
      expect(await h.routines.watchAll().first, hasLength(7));
    });

    test('validation rolls back the whole routine', () async {
      await expectLater(
        h.routines.create(draft('Ok', ['Good', '   ']), isPremium: false),
        throwsA(isA<ValidationException>()),
      );
      await expectLater(h.routines.create(draft(''), isPremium: false), throwsA(isA<ValidationException>()));
      await expectLater(
        h.routines.create(
          RoutineDraft(name: 'X', icon: 'sun', color: 1, schedule: HabitSchedule.weekdays({})),
          isPremium: false,
        ),
        throwsA(isA<ValidationException>()),
      );
      expect(await h.routines.watchAll().first, isEmpty);
      expect(await h.db.select(h.db.routineSteps).get(), isEmpty);
    });
  });

  group('steps', () {
    test('add, update, remove (positions compact) and reorder', () async {
      final r = await h.routines.create(draft('R', ['A', 'B', 'C']), isPremium: false);
      final d = await h.routines.addStep(r.id, const RoutineStepDraft(title: 'D', durationMinutes: 5));
      expect(d.position, 3);
      var steps = await h.routines.getSteps(r.id);
      final updated = await h.routines.updateStep(steps[1].copyWith(title: 'B2', description: 'desc'));
      expect(updated.title, 'B2');
      expect(updated.description, 'desc');

      await h.routines.removeStep(steps[0].id);
      steps = await h.routines.getSteps(r.id);
      expect(steps.map((s) => s.title), ['B2', 'C', 'D']);
      expect(steps.map((s) => s.position), [0, 1, 2]);

      await h.routines.reorderSteps(r.id, [steps[2].id, steps[0].id, steps[1].id]);
      expect((await h.routines.getSteps(r.id)).map((s) => s.title), ['D', 'B2', 'C']);

      await expectLater(h.routines.reorderSteps(r.id, [steps[0].id]), throwsA(isA<ValidationException>()));
      await expectLater(h.routines.addStep(r.id, const RoutineStepDraft(title: 'x', durationMinutes: 0)),
          throwsA(isA<ValidationException>()));
    });
  });

  group('run lifecycle', () {
    test('start, resume, toggle steps, complete', () async {
      final r = await h.routines.create(draft('R', ['A', 'B']), isPremium: false);
      final steps = await h.routines.getSteps(r.id);
      final run = await h.routines.startRun(r.id, h.today);
      expect(run.isInProgress, isTrue);
      expect(run.totalSteps, 2);

      final resumed = await h.routines.startRun(r.id, h.today);
      expect(resumed.id, run.id, reason: 'resumes the in-progress run for the same day');

      var updated = await h.routines.toggleStep(run.id, steps[0].id, true);
      expect(updated.completedStepIds, [steps[0].id]);
      expect(updated.progress, 0.5);
      updated = await h.routines.toggleStep(run.id, steps[0].id, true); // idempotent
      expect(updated.completedStepIds, hasLength(1));

      await expectLater(h.routines.completeRun(run.id), throwsA(isA<InvalidStateException>()));
      await h.routines.toggleStep(run.id, steps[1].id, true);
      final done = await h.routines.completeRun(run.id);
      expect(done.isCompleted, isTrue);
      expect(done.completedAt, isNotNull);
      expect(done.progress, 1.0);

      await expectLater(h.routines.toggleStep(run.id, steps[0].id, false), throwsA(isA<InvalidStateException>()));

      final status = (await h.routines.loadDayStatuses(h.today)).single;
      expect(status.isCompletedToday, isTrue);
      expect(status.isDue, isTrue);
      expect(status.activeRun, isNull);
    });

    test('untoggle and markRemainingDone', () async {
      final r = await h.routines.create(draft('R', ['A', 'B', 'C']), isPremium: false);
      final steps = await h.routines.getSteps(r.id);
      final run = await h.routines.startRun(r.id, h.today);
      await h.routines.toggleStep(run.id, steps[0].id, true);
      final undone = await h.routines.toggleStep(run.id, steps[0].id, false);
      expect(undone.completedStepIds, isEmpty);
      final done = await h.routines.completeRun(run.id, markRemainingDone: true);
      expect(done.completedStepIds, hasLength(3));
    });

    test('exit keeps history and a new start creates a new run', () async {
      final r = await h.routines.create(draft('R'), isPremium: false);
      final run = await h.routines.startRun(r.id, h.today);
      final exited = await h.routines.exitRun(run.id);
      expect(exited.status, RoutineRunStatus.exited);
      final next = await h.routines.startRun(r.id, h.today);
      expect(next.id, isNot(run.id));
      final runs = await h.routines.watchRuns(routineId: r.id).first;
      expect(runs, hasLength(2));
      final status = (await h.routines.loadDayStatuses(h.today)).single;
      expect(status.isCompletedToday, isFalse);
      expect(status.activeRun?.id, next.id);
    });

    test('cannot start a routine without steps, for a future day, or toggle a foreign step', () async {
      final empty = await h.routines.create(draft('Empty', const []), isPremium: false);
      await expectLater(h.routines.startRun(empty.id, h.today), throwsA(isA<ValidationException>()));
      final r = await h.routines.create(draft('R'), isPremium: false);
      await expectLater(h.routines.startRun(r.id, h.today.addDays(1)), throwsA(isA<ValidationException>()));
      final other = await h.routines.createFromTemplate(kStudyTemplate);
      final foreignStep = (await h.routines.getSteps(other.id)).first;
      final run = await h.routines.startRun(r.id, h.today);
      await expectLater(h.routines.toggleStep(run.id, foreignStep.id, true), throwsA(isA<NotFoundException>()));
    });

    test('weekday schedule controls due state', () async {
      // 2026-03-11 is a Wednesday.
      await h.routines.create(
        RoutineDraft(
          name: 'Mon',
          icon: 'sun',
          color: 1,
          schedule: HabitSchedule.weekdays({1}),
          steps: const [RoutineStepDraft(title: 'x')],
        ),
        isPremium: false,
      );
      expect((await h.routines.loadDayStatuses(h.today)).single.isDue, isFalse);
    });

    test('delete soft-deletes routine, steps and runs', () async {
      final r = await h.routines.create(draft('R'), isPremium: false);
      final run = await h.routines.startRun(r.id, h.today);
      await h.routines.delete(r.id);
      expect(await h.routines.watchAll().first, isEmpty);
      expect(await h.routines.getRun(run.id), isNull);
      expect((await h.db.select(h.db.routineSteps).get()).every((s) => s.deletedAt != null), isTrue);
      expect(await h.routines.countCustom(), 0);
    });

    test('watchDayStatuses re-emits immediately after writes', () async {
      final stream = h.routines.watchDayStatuses(h.today);
      final expectation = expectLater(
        stream.map((l) => l.length == 1 && l.single.isCompletedToday),
        emitsInOrder([false, emitsThrough(true)]),
      );
      final r = await h.routines.createFromTemplate(kWorkoutTemplate);
      final run = await h.routines.startRun(r.id, h.today);
      await h.routines.completeRun(run.id, markRemainingDone: true);
      await expectation;
    });

    test('histories expose completed days', () async {
      final r = await h.routines.create(draft('R', ['A']), isPremium: false);
      final run = await h.routines.startRun(r.id, h.today);
      await h.routines.completeRun(run.id, markRemainingDone: true);
      final histories = await h.routines.loadHistories();
      expect(histories.single.completedDates, {h.today});
    });
  });
}
