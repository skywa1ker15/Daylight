import 'package:daylight/core/errors/app_exception.dart';
import 'package:daylight/shared/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

void main() {
  late Harness h;
  setUp(() => h = Harness());
  tearDown(() => h.dispose());

  group('TaskRepository', () {
    test('add, toggle, rename, move, delete', () async {
      final a = await h.tasks.add('  Buy milk ', h.today);
      final b = await h.tasks.add('Call mum', h.today);
      expect(a.title, 'Buy milk');
      expect((await h.tasks.watchForDate(h.today).first).map((t) => t.title), ['Buy milk', 'Call mum']);

      final toggled = await h.tasks.toggle(a.id);
      expect(toggled.isDone, isTrue);
      expect((await h.tasks.toggle(a.id)).isDone, isFalse);

      expect((await h.tasks.rename(b.id, 'Call dad')).title, 'Call dad');

      final tomorrow = h.today.addDays(1);
      await h.tasks.moveToDate(b.id, tomorrow);
      expect((await h.tasks.watchForDate(tomorrow).first).single.id, b.id);
      expect(await h.tasks.watchForDate(h.today).first, hasLength(1));

      await h.tasks.delete(a.id);
      expect(await h.tasks.watchForDate(h.today).first, isEmpty);
      expect(await h.queued('day_tasks'), {a.id, b.id});
    });

    test('validation', () async {
      await expectLater(h.tasks.add('   ', h.today), throwsA(isA<ValidationException>()));
      await expectLater(h.tasks.add('x' * 121, h.today), throwsA(isA<ValidationException>()));
      await expectLater(h.tasks.toggle('missing'), throwsA(isA<NotFoundException>()));
    });
  });

  group('DailyResetRepository', () {
    DailyReset draft({ReflectionAnswers answers = ReflectionAnswers.empty, int percent = 60}) => DailyReset.draft(
          date: h.today,
          answers: answers,
          habitsCompleted: 3,
          habitsScheduled: 5,
          routinesCompleted: 1,
          routinesScheduled: 1,
          tasksCompleted: 2,
          tasksTotal: 4,
          completionPercent: percent,
        );

    test('saves reflections with skipped questions and exposes history', () async {
      final saved = await h.resets.save(draft(
        answers: const ReflectionAnswers(wentWell: ' Finished the report ', improve: '  ', priorityTomorrow: 'Gym'),
      ));
      expect(saved.id, isNotEmpty);
      expect(saved.answers.wentWell, 'Finished the report');
      expect(saved.answers.improve, isNull, reason: 'blank answer = skipped');
      expect(saved.answers.answeredCount, 2);
      expect(saved.tasksMissed, 2);
      expect((await h.resets.watchForDate(h.today).first)!.completionPercent, 60);

      h.advanceDays(1);
      await h.resets.save(DailyReset.draft(
            date: h.today,
            answers: ReflectionAnswers.empty,
            habitsCompleted: 0,
            habitsScheduled: 0,
            routinesCompleted: 0,
            routinesScheduled: 0,
            tasksCompleted: 0,
            tasksTotal: 0,
            completionPercent: 0,
          ));
      final history = await h.resets.watchHistory().first;
      expect(history, hasLength(2));
      expect(history.first.localDate, h.today, reason: 'newest first');
    });

    test('saving again for the same date updates the same row', () async {
      final first = await h.resets.save(draft(answers: const ReflectionAnswers(wentWell: 'A')));
      final second = await h.resets.save(draft(answers: const ReflectionAnswers(wentWell: 'B'), percent: 150));
      expect(second.id, first.id);
      expect(second.answers.wentWell, 'B');
      expect(second.completionPercent, 100, reason: 'clamped');
      expect(await h.db.select(h.db.dailyResets).get(), hasLength(1));
    });

    test('rejects overly long reflections and future dates', () async {
      await expectLater(
        h.resets.save(draft(answers: ReflectionAnswers(wentWell: 'x' * 2001))),
        throwsA(isA<ValidationException>()),
      );
      await h.resets.save(draft(answers: ReflectionAnswers(wentWell: 'x' * 2000)));
      final future = DailyReset.draft(
        date: h.today.addDays(1),
        answers: ReflectionAnswers.empty,
        habitsCompleted: 0,
        habitsScheduled: 0,
        routinesCompleted: 0,
        routinesScheduled: 0,
        tasksCompleted: 0,
        tasksTotal: 0,
        completionPercent: 0,
      );
      await expectLater(h.resets.save(future), throwsA(isA<ValidationException>()));
    });

    test('saving a reset never marks habits complete', () async {
      final habit = await h.habits.create(const HabitDraft(name: 'Read', icon: 'book', color: 1), isPremium: false);
      await h.resets.save(draft());
      final status = (await h.habits.loadDayStatuses(h.today)).single;
      expect(status.habit.id, habit.id);
      expect(status.isDone, isFalse);
    });

    test('delete and re-save revives the row', () async {
      final first = await h.resets.save(draft());
      await h.resets.delete(h.today);
      expect(await h.resets.getForDate(h.today), isNull);
      final again = await h.resets.save(draft());
      expect(again.id, first.id);
    });
  });
}
