import 'package:daylight/core/errors/app_exception.dart';
import 'package:daylight/features/daily_reset/application/daily_reset_controller.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../shared/harness.dart';
import 'daily_reset_test_app.dart';

void main() {
  late Harness h;
  late ProviderContainer c;

  setUp(() {
    h = Harness(now: DateTime(2026, 3, 11, 21));
    c = ProviderContainer(overrides: [
      databaseProvider.overrideWithValue(h.db),
      clockProvider.overrideWithValue(h.clock),
    ]);
    c.listen(daySummaryProvider, (_, _) {});
    c.listen(dailyResetControllerProvider, (_, _) {});
  });

  tearDown(() async {
    c.dispose();
    await h.dispose();
  });

  Future<DaySummary> summary({bool Function(DaySummary s)? until}) async {
    for (var i = 0; i < 100; i++) {
      final v = c.read(daySummaryProvider);
      if (v.hasValue && (until == null || until(v.requireValue))) return v.requireValue;
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    fail('summary never loaded');
  }

  DailyResetController ctrl() => c.read(dailyResetControllerProvider.notifier);

  test('summary numbers come from real habit, routine and task data', () async {
    final seeded = await SeededDay.seed(h);
    final s = await summary(until: (s) => s.tasksTotal == 3 && s.routinesCompleted == 1 && s.habitsCompleted == 2);
    expect(s.habitsDue, 3);
    expect(s.habitsCompleted, 2);
    expect(s.routinesDue, 1);
    expect(s.routinesCompleted, 1);
    expect(s.tasksTotal, 3);
    expect(s.tasksCompleted, 1);
    expect(s.tasksMissed, 2);
    expect(s.remainingTasks.map((t) => t.title), ['Call the dentist', 'Buy groceries']);
    expect(s.percent, 57); // 4 of 7
    expect(s.streaks.map((x) => x.habit.id).toSet(), {seeded.habits[0].id, seeded.habits[1].id});
    expect(s.isEmpty, isFalse);
  });

  test('empty day reports nothing planned rather than a fake number', () async {
    final s = await summary();
    expect(s.isEmpty, isTrue);
    expect(s.percent, 0);
    expect(s.streaks, isEmpty);
  });

  test('skipped questions are saved as skipped; snapshot matches; habits untouched', () async {
    await SeededDay.seed(h);
    final s = await summary(until: (s) => s.tasksTotal == 3 && s.routinesCompleted == 1 && s.habitsCompleted == 2);
    ctrl().setAnswer(ReflectionQuestion.wentWell, 'Finished the report');
    ctrl().setAnswer(ReflectionQuestion.improve, 'Sleep earlier');
    ctrl().skip(ReflectionQuestion.improve);
    final result = await ctrl().save(s);

    final stored = (await h.resets.getForDate(h.today))!;
    expect(stored.answers.wentWell, 'Finished the report');
    expect(stored.answers.improve, isNull);
    expect(stored.answers.priorityTomorrow, isNull);
    expect(stored.habitsCompleted, 2);
    expect(stored.habitsScheduled, 3);
    expect(stored.routinesCompleted, 1);
    expect(stored.tasksCompleted, 1);
    expect(stored.tasksTotal, 3);
    expect(stored.completionPercent, 57);
    expect(result.priorityTask, isNull);

    // Never auto-completes anything.
    final completions = await h.habits.watchCompletions(from: h.today, to: h.today).first;
    expect(completions, hasLength(2));
    final tasks = await h.tasks.watchForDate(h.today).first;
    expect(tasks.where((t) => t.isDone), hasLength(1));
  });

  test('editing an existing reset pre-fills and updates in place', () async {
    final s = await summary();
    ctrl().setAnswer(ReflectionQuestion.wentWell, 'First');
    await ctrl().save(s);

    final c2 = ProviderContainer(overrides: [
      databaseProvider.overrideWithValue(h.db),
      clockProvider.overrideWithValue(h.clock),
    ]);
    addTearDown(c2.dispose);
    c2.listen(dailyResetControllerProvider, (_, _) {});
    final existing = await h.resets.getForDate(h.today);
    final n = c2.read(dailyResetControllerProvider.notifier);
    expect(n.prefill(existing), isTrue);
    expect(n.prefill(null), isFalse, reason: 'prefill happens only once');
    final draft = c2.read(dailyResetControllerProvider);
    expect(draft.editingExisting, isTrue);
    expect(draft.answers.wentWell, 'First');

    n.setAnswer(ReflectionQuestion.wentWell, 'Second');
    await n.save(s);
    final history = await h.resets.watchHistory().first;
    expect(history, hasLength(1));
    expect(history.single.answers.wentWell, 'Second');
  });

  test('priority becomes a task for tomorrow only when opted in, without duplicates', () async {
    final s = await summary();
    ctrl().setAnswer(ReflectionQuestion.priorityTomorrow, 'Ship the release');
    await ctrl().save(s);
    expect(await h.tasks.watchForDate(h.today.addDays(1)).first, isEmpty);

    ctrl().setAddPriorityAsTask(true);
    final r1 = await ctrl().save(s);
    expect(r1.priorityTask?.title, 'Ship the release');
    expect(r1.priorityTask?.isDone, isFalse);

    ctrl().setAddPriorityAsTask(true);
    final r2 = await ctrl().save(s);
    expect(r2.priorityTask, isNull);
    final tomorrow = await h.tasks.watchForDate(h.today.addDays(1)).first;
    expect(tomorrow.map((t) => t.title), ['Ship the release']);
  });

  test('moving a missed task to tomorrow keeps it unfinished', () async {
    final seeded = await SeededDay.seed(h);
    final moved = await ctrl().moveToTomorrow(seeded.tasks[0].id);
    expect(moved.localDate, h.today.addDays(1));
    expect(moved.isDone, isFalse);
    final s = await summary(until: (s) => s.tasksTotal == 2);
    expect(s.remainingTasks.map((t) => t.title), ['Buy groceries']);
  });

  test('over-long answers are rejected with a validation error', () async {
    final s = await summary();
    ctrl().setAnswer(ReflectionQuestion.wentWell, 'x' * (kReflectionMaxLength + 1));
    await expectLater(ctrl().save(s), throwsA(isA<ValidationException>()));
    expect(await h.resets.getForDate(h.today), isNull);
  });

  test('date formatting', () {
    final d = LocalDate(2026, 3, 11);
    expect(formatLongDate(d), 'Wednesday, March 11');
    expect(formatRelativeDate(d, d), 'Today');
    expect(formatRelativeDate(d, d.addDays(1)), 'Yesterday');
    expect(formatRelativeDate(d, LocalDate(2027, 1, 2)), 'Wednesday, March 11, 2026');
  });
}
