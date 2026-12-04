import 'package:daylight/core/domain/schedule.dart';
import 'package:daylight/features/routines/application/routine_editor_draft.dart';
import 'package:daylight/features/routines/application/routine_stats.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_test/flutter_test.dart';

Routine _routine({HabitSchedule schedule = const HabitSchedule.daily(), DateTime? created}) => Routine(
      id: 'r',
      userId: 'local',
      name: 'Morning',
      icon: 'sun',
      color: 0xFFE8912D,
      timeOfDay: RoutineTimeOfDay.morning,
      schedule: schedule,
      createdAt: created ?? DateTime(2026, 3, 1, 8),
      updatedAt: DateTime(2026, 3, 1, 8),
    );

RoutineRun _run(String date, RoutineRunStatus status, {int minutes = 10}) {
  final d = LocalDate.parse(date);
  final start = DateTime(d.year, d.month, d.day, 7);
  return RoutineRun(
    id: 'run-$date-${status.name}',
    routineId: 'r',
    userId: 'local',
    localDate: d,
    startedAt: start,
    completedAt: status == RoutineRunStatus.completed ? start.add(Duration(minutes: minutes)) : null,
    completedStepIds: const ['a'],
    totalSteps: 1,
    status: status,
  );
}

void main() {
  final today = LocalDate(2026, 3, 11);

  test('stats come only from real runs', () {
    final s = RoutineStats.compute(routine: _routine(), runs: const [], today: today);
    expect(s.completedRuns, 0);
    expect(s.lastCompleted, isNull);
    expect(s.averageDuration, isNull);
  });

  test('completion rate counts scheduled days since creation', () {
    final runs = [
      _run('2026-03-10', RoutineRunStatus.completed, minutes: 10),
      _run('2026-03-09', RoutineRunStatus.completed, minutes: 20),
      _run('2026-03-08', RoutineRunStatus.exited),
    ];
    final s = RoutineStats.compute(routine: _routine(created: DateTime(2026, 3, 7, 8)), runs: runs, today: today);
    // 7th..10th scheduled (today pending, not counted): 2 of 4.
    expect(s.rate30.completed, 2);
    expect(s.rate30.scheduled, 4);
    expect(s.completedRuns, 2);
    expect(s.lastCompleted, LocalDate(2026, 3, 10));
    expect(s.averageDuration, const Duration(minutes: 15));
  });

  test('today state mapping', () {
    final r = _routine();
    RoutineDayStatus st({bool due = true, bool done = false, RoutineRun? run}) =>
        RoutineDayStatus(routine: r, date: today, stepCount: 3, isDue: due, isCompletedToday: done, activeRun: run);
    expect(todayStateOf(st(done: true)), RoutineTodayState.done);
    expect(todayStateOf(st(run: _run('2026-03-11', RoutineRunStatus.inProgress))), RoutineTodayState.inProgress);
    expect(todayStateOf(st()), RoutineTodayState.notStarted);
    expect(todayStateOf(st(due: false)), RoutineTodayState.notToday);
  });

  test('labels and formatting', () {
    expect(scheduleLabel(const HabitSchedule.daily()), 'Daily');
    expect(scheduleLabel(HabitSchedule.weekdays({1, 2, 3, 4, 5})), 'Weekdays');
    expect(scheduleLabel(HabitSchedule.weekdays({6, 7})), 'Weekends');
    expect(scheduleLabel(HabitSchedule.weekdays({1, 3})), 'Mon, Wed');
    expect(formatTimeTaken(const Duration(seconds: 30)), 'Under a minute');
    expect(formatTimeTaken(const Duration(minutes: 75)), '1 h 15 min');
    expect(formatCountdown(65), '1:05');
    expect(relativeDayLabel(today, today), 'Today');
    expect(relativeDayLabel(today.addDays(-1), today), 'Yesterday');
    expect(relativeDayLabel(LocalDate(2026, 3, 2), today), 'Mon 2 Mar');
  });

  test('nextUndoneIndex wraps and returns null when all done', () {
    const steps = [
      RoutineStep(id: 'a', routineId: 'r', title: 'A', position: 0),
      RoutineStep(id: 'b', routineId: 'r', title: 'B', position: 1),
      RoutineStep(id: 'c', routineId: 'r', title: 'C', position: 2),
    ];
    expect(nextUndoneIndex(steps, {}), 0);
    expect(nextUndoneIndex(steps, {'a'}, from: 1), 1);
    expect(nextUndoneIndex(steps, {'b', 'c'}, from: 2), 0);
    expect(nextUndoneIndex(steps, {'a', 'b', 'c'}), isNull);
    expect(totalMinutes(steps), isNull);
  });

  test('editor draft validation and step parsing', () {
    expect(RoutineEditorDraft().validate().name, isNotNull);
    expect(RoutineEditorDraft(name: 'x').validate().steps, 'Add at least one step.');
    expect(validateStepTitle(' '), 'Give this step a title.');
    expect(parseStepDuration(''), (null, null));
    expect(parseStepDuration('5'), (5, null));
    expect(parseStepDuration('0').$2, isNotNull);
    expect(parseStepDuration('601').$2, isNotNull);
  });
}
