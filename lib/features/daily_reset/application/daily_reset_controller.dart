/// State and actions for the Daily Reset flow (spec §9).
///
/// The summary is derived from the real habit, routine and task streams for
/// today; nothing here ever completes a habit, routine or task.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/domain/daily_progress.dart';
import '../../../core/domain/perfect_day_streak.dart';
import '../../../core/domain/streak_calculator.dart';
import '../../../core/utilities/validation.dart';
import '../../../shared/providers.dart';

/// The three reflection questions, in flow order.
enum ReflectionQuestion {
  wentWell('What went well today?', 'A small win counts. What felt good?'),
  improve('What could I improve?', 'Be kind to yourself — what would make tomorrow easier?'),
  priorityTomorrow('What is my main priority tomorrow?', 'One thing that would make tomorrow a good day.');

  const ReflectionQuestion(this.prompt, this.hint);

  final String prompt;
  final String hint;

  String? answerIn(ReflectionAnswers a) => switch (this) {
        ReflectionQuestion.wentWell => a.wentWell,
        ReflectionQuestion.improve => a.improve,
        ReflectionQuestion.priorityTomorrow => a.priorityTomorrow,
      };
}

/// Maximum answer length (matches the repository's validation).
const int kReflectionMaxLength = TextLimits.reflection;

/// A habit streak worth highlighting in the day summary.
class StreakHighlight {
  const StreakHighlight({required this.habit, required this.streak});

  final Habit habit;
  final HabitStreak streak;

  String get unitLabel => streak.unit == StreakUnit.weeks ? 'week' : 'day';
}

/// Real numbers for the day under review.
class DaySummary {
  const DaySummary({
    required this.date,
    required this.progress,
    required this.remainingTasks,
    required this.completedTasks,
    required this.streaks,
    required this.perfectDays,
  });

  final LocalDate date;
  final DailyProgress progress;

  /// Today's tasks that are still open (candidates to move to tomorrow).
  final List<DayTask> remainingTasks;
  final List<DayTask> completedTasks;

  /// Habits with a live streak, longest first.
  final List<StreakHighlight> streaks;
  final PerfectDayStats perfectDays;

  int get habitsDue => progress.habitsDue;
  int get habitsCompleted => progress.habitsCompleted;
  int get routinesDue => progress.routinesDue;
  int get routinesCompleted => progress.routinesCompleted;
  int get tasksTotal => progress.tasksTotal;
  int get tasksCompleted => progress.tasksCompleted;
  int get tasksMissed => remainingTasks.length;

  /// 0..100. Meaningless when [isEmpty].
  int get percent => progress.percent;
  bool get isEmpty => progress.isEmpty;

  /// Snapshot persisted with the reflection.
  DailyReset toReset(ReflectionAnswers answers) => DailyReset.draft(
        date: date,
        answers: answers,
        habitsCompleted: habitsCompleted,
        habitsScheduled: habitsDue,
        routinesCompleted: routinesCompleted,
        routinesScheduled: routinesDue,
        tasksCompleted: tasksCompleted,
        tasksTotal: tasksTotal,
        completionPercent: percent,
      );

  static DaySummary build({
    required LocalDate date,
    required List<HabitDayStatus> habits,
    required List<DayTask> tasks,
    required List<RoutineDayStatus> routines,
    PerfectDayStats perfectDays = PerfectDayStats.none,
  }) {
    final progress = DailyProgress.compute(
      habitsDueToday: habits.where((x) => x.isDue).map((x) => x.habit.id),
      completedHabitIdsToday: habits.where((x) => x.isDone).map((x) => x.habit.id),
      tasksTotal: tasks.length,
      tasksCompleted: tasks.where((x) => x.isDone).length,
      routinesDueToday: routines.where((x) => x.isDue).map((x) => x.routine.id),
      completedRoutineIdsToday: routines.where((x) => x.isCompletedToday).map((x) => x.routine.id),
    );
    final streaks = [
      for (final h in habits)
        if (h.streak.current > 0) StreakHighlight(habit: h.habit, streak: h.streak),
    ]..sort((a, b) => b.streak.current.compareTo(a.streak.current));
    return DaySummary(
      date: date,
      progress: progress,
      remainingTasks: tasks.where((t) => !t.isDone).toList(),
      completedTasks: tasks.where((t) => t.isDone).toList(),
      streaks: streaks,
      perfectDays: perfectDays,
    );
  }
}

/// Today's summary from live data. Loading until habits, tasks and routines
/// have loaded; surfaces the first error. Perfect-day stats are optional
/// garnish and never block the summary.
final daySummaryProvider = Provider<AsyncValue<DaySummary>>((ref) {
  final date = ref.watch(todayProvider);
  final habits = ref.watch(todayHabitStatusProvider);
  final tasks = ref.watch(todayTasksProvider);
  final routines = ref.watch(todayRoutineStatusProvider);
  final perfect = ref.watch(perfectDayStreakProvider);
  for (final v in <AsyncValue<Object?>>[habits, tasks, routines]) {
    if (v.hasError) return AsyncError<DaySummary>(v.error!, v.stackTrace ?? StackTrace.empty);
  }
  if (!habits.hasValue || !tasks.hasValue || !routines.hasValue) return const AsyncLoading<DaySummary>();
  return AsyncData(DaySummary.build(
    date: date,
    habits: habits.requireValue,
    tasks: tasks.requireValue,
    routines: routines.requireValue,
    perfectDays: perfect.value ?? PerfectDayStats.none,
  ));
});

/// A stored reflection for a given ISO date (`yyyy-MM-dd`). Emits null when
/// there is none (or the date is invalid).
final reflectionForDateProvider = StreamProvider.family<DailyReset?, String>((ref, iso) {
  final date = LocalDate.tryParse(iso);
  if (date == null) return Stream.value(null);
  return ref.watch(dailyResetRepositoryProvider).watchForDate(date);
});

/// In-progress answers for today's reset.
class DailyResetDraft {
  const DailyResetDraft({
    this.answers = ReflectionAnswers.empty,
    this.addPriorityAsTask = false,
    this.prefilled = false,
    this.editingExisting = false,
  });

  final ReflectionAnswers answers;

  /// Explicit opt-in: add the priority answer as a task for tomorrow on save.
  final bool addPriorityAsTask;

  /// Whether an existing reset has already been loaded into the draft.
  final bool prefilled;

  /// Today was already reviewed; saving updates that review.
  final bool editingExisting;

  DailyResetDraft copyWith({
    ReflectionAnswers? answers,
    bool? addPriorityAsTask,
    bool? prefilled,
    bool? editingExisting,
  }) =>
      DailyResetDraft(
        answers: answers ?? this.answers,
        addPriorityAsTask: addPriorityAsTask ?? this.addPriorityAsTask,
        prefilled: prefilled ?? this.prefilled,
        editingExisting: editingExisting ?? this.editingExisting,
      );
}

/// Result of saving a reset.
class DailyResetSaveResult {
  const DailyResetSaveResult({required this.reset, required this.priorityTask});

  final DailyReset reset;

  /// The task created for tomorrow, if the user opted in (null when not
  /// requested, no priority was given, or an identical task already existed).
  final DayTask? priorityTask;
}

final dailyResetControllerProvider =
    NotifierProvider.autoDispose<DailyResetController, DailyResetDraft>(DailyResetController.new);

class DailyResetController extends Notifier<DailyResetDraft> {
  @override
  DailyResetDraft build() => const DailyResetDraft();

  /// Loads an existing reset for today once (editing pre-fills answers).
  /// Returns true when the draft changed.
  bool prefill(DailyReset? existing) {
    if (state.prefilled) return false;
    if (existing == null) {
      state = state.copyWith(prefilled: true);
      return false;
    }
    state = state.copyWith(answers: existing.answers, prefilled: true, editingExisting: true);
    return true;
  }

  void setAnswer(ReflectionQuestion q, String text) {
    final value = text.trim().isEmpty ? null : text;
    state = state.copyWith(
      answers: switch (q) {
        ReflectionQuestion.wentWell => state.answers.copyWith(wentWell: value),
        ReflectionQuestion.improve => state.answers.copyWith(improve: value),
        ReflectionQuestion.priorityTomorrow => state.answers.copyWith(priorityTomorrow: value),
      },
    );
  }

  /// Marks [q] as skipped (clears its answer).
  void skip(ReflectionQuestion q) => setAnswer(q, '');

  void setAddPriorityAsTask(bool value) => state = state.copyWith(addPriorityAsTask: value);

  /// Moves an unfinished task to tomorrow. Never completes it.
  Future<DayTask> moveToTomorrow(String taskId) {
    final tomorrow = ref.read(todayProvider).addDays(1);
    return ref.read(taskRepositoryProvider).moveToDate(taskId, tomorrow);
  }

  /// Saves the reflection with a snapshot of [summary]. Only creates the
  /// optional priority task; habit/routine/task completion is untouched.
  /// Throws `ValidationException` for invalid input.
  Future<DailyResetSaveResult> save(DaySummary summary) async {
    final reset = await ref.read(dailyResetRepositoryProvider).save(summary.toReset(state.answers));
    DayTask? task;
    final priority = reset.answers.priorityTomorrow?.trim();
    if (state.addPriorityAsTask && priority != null && priority.isNotEmpty) {
      final tasks = ref.read(taskRepositoryProvider);
      final tomorrow = summary.date.addDays(1);
      final existing = await tasks.watchForDate(tomorrow).first;
      final duplicate = existing.any((t) => t.title.trim().toLowerCase() == priority.toLowerCase());
      if (!duplicate) task = await tasks.add(_taskTitle(priority), tomorrow);
    }
    state = state.copyWith(editingExisting: true, addPriorityAsTask: false);
    return DailyResetSaveResult(reset: reset, priorityTask: task);
  }

  /// Task titles are shorter than reflections; keep the first line and trim
  /// to the task limit so a long priority never fails validation.
  static String _taskTitle(String priority) {
    final firstLine = priority.split('\n').first.trim();
    if (firstLine.length <= TextLimits.taskTitle) return firstLine;
    return '${firstLine.substring(0, TextLimits.taskTitle - 1).trimRight()}…';
  }
}

// ------------------------------------------------------------- formatting

const _weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const _months = [
  'January', 'February', 'March', 'April', 'May', 'June', //
  'July', 'August', 'September', 'October', 'November', 'December',
];

/// `Wednesday, March 11` (adds the year when it differs from [relativeTo]).
String formatLongDate(LocalDate d, {LocalDate? relativeTo}) {
  final base = '${_weekdays[d.weekday - 1]}, ${_months[d.month - 1]} ${d.day}';
  if (relativeTo != null && relativeTo.year != d.year) return '$base, ${d.year}';
  return base;
}

/// `Today`, `Yesterday` or the long date.
String formatRelativeDate(LocalDate d, LocalDate today) {
  final diff = d.daysUntil(today);
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  return formatLongDate(d, relativeTo: today);
}
