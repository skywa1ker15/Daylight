import 'package:daylight/app/routes.dart';
import 'package:daylight/core/errors/app_exception.dart';
import 'package:daylight/core/utilities/formatting.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../application/routine_stats.dart';
import '../application/routines_controller.dart';
import 'widgets/routine_cards.dart';

/// A routine's steps, today's status, completion rate and run history.
class RoutineDetailScreen extends ConsumerWidget {
  const RoutineDetailScreen({super.key, required this.routineId});

  final String routineId;

  static const int _historyLimit = 14;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final routineAsync = ref.watch(routineProvider(routineId));
    final stepsAsync = ref.watch(routineStepsProvider(routineId));
    final runsAsync = ref.watch(routineRunsProvider(routineId));
    final status = ref.watch(routineTodayStatusProvider(routineId)).value;
    final today = ref.watch(todayProvider);

    final error = routineAsync.error ?? stepsAsync.error ?? runsAsync.error;
    if (error != null) {
      return DaylightPage(
        title: 'Routine',
        body: Center(
          child: EmptyState(
            icon: Icons.error_outline_rounded,
            title: 'Couldn\'t load this routine',
            message: error is AppException ? error.userMessage : 'Something went wrong. Please try again.',
            actionLabel: 'Try again',
            onAction: () {
              ref.invalidate(routineProvider(routineId));
              ref.invalidate(routineStepsProvider(routineId));
              ref.invalidate(routineRunsProvider(routineId));
            },
          ),
        ),
      );
    }
    if (!routineAsync.hasValue || !stepsAsync.hasValue || !runsAsync.hasValue) {
      return const DaylightPage(title: '', body: Center(child: CircularProgressIndicator.adaptive()));
    }
    final routine = routineAsync.requireValue;
    if (routine == null) {
      return const DaylightPage(
        title: 'Routine',
        body: Center(
          child: EmptyState(
            icon: Icons.search_off_rounded,
            title: 'Routine not found',
            message: 'It may have been deleted.',
          ),
        ),
      );
    }
    final steps = stepsAsync.requireValue;
    final runs = runsAsync.requireValue;
    final stats = RoutineStats.compute(routine: routine, runs: runs, today: today);
    final dl = context.dl;
    final color = Color(routine.color);
    final state = status == null ? null : todayStateOf(status);
    final active = status?.activeRun;
    final minutes = totalMinutes(steps);

    final String startLabel;
    if (active != null) {
      startLabel = 'Resume routine';
    } else if (state == RoutineTodayState.done) {
      startLabel = 'Run again';
    } else {
      startLabel = 'Start routine';
    }

    return DaylightPage(
      title: routine.name,
      subtitle: routine.description,
      actions: [
        DaylightIconButton(
          key: const ValueKey('edit-routine'),
          icon: Icons.edit_rounded,
          tooltip: 'Edit routine',
          onPressed: () => context.push(Routes.routineEdit(routine.id)),
        ),
      ],
      bottom: steps.isEmpty
          ? DaylightButton.secondary(
              label: 'Add steps to start',
              icon: Icons.add_rounded,
              onPressed: () => context.push(Routes.routineEdit(routine.id)),
            )
          : DaylightButton(
              key: const ValueKey('start-routine'),
              label: startLabel,
              icon: Icons.play_arrow_rounded,
              onPressed: () {
                Haptics.medium();
                context.push(Routes.routineRun(routine.id));
              },
            ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Space.screen, Space.sm, Space.screen, Space.xxxl),
        children: [
          GlassCard(
            blur: true,
            tint: color,
            padding: const EdgeInsets.all(Space.xl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    RoutineIconTile(icon: routine.icon, color: color, size: 52),
                    const SizedBox(width: Space.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${routine.timeOfDay.label} · ${scheduleLabel(routine.schedule)}',
                            style: AppText.bodyStrong.copyWith(color: dl.textPrimary),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            [
                              Formatting.plural(steps.length, 'step'),
                              if (minutes != null) 'about ${Formatting.durationMinutes(minutes)}',
                              if (routine.reminderMinutes != null)
                                'reminder ${Formatting.minutesTo12h(routine.reminderMinutes!)}',
                            ].join(' · '),
                            style: AppText.caption.copyWith(color: dl.textSecondary),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (state != null) ...[
                  const SizedBox(height: Space.md),
                  RoutineStatusChip(
                    state: state,
                    progressLabel: active == null
                        ? null
                        : '${steps.where((st) => active.isStepDone(st.id)).length}/${steps.length}',
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: Space.md),
          _StatsRow(stats: stats, color: color),
          SectionHeader(title: 'Steps', subtitle: steps.isEmpty ? 'This routine has no steps yet.' : null),
          if (steps.isNotEmpty)
            GlassCard(
              padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.sm),
              child: Column(
                children: [
                  for (var i = 0; i < steps.length; i++)
                    _StepPreview(
                      index: i,
                      step: steps[i],
                      color: color,
                      done: active?.isStepDone(steps[i].id) ?? false,
                      last: i == steps.length - 1,
                    ),
                ],
              ),
            ),
          SectionHeader(
            title: 'History',
            subtitle: runs.isEmpty ? null : 'Your most recent runs',
          ),
          if (runs.isEmpty)
            const GlassCard(
              child: EmptyState(
                icon: Icons.history_rounded,
                title: 'No runs yet',
                message: 'Start the routine and your completions will appear here.',
                compact: true,
              ),
            )
          else
            GlassCard(
              key: const ValueKey('routine-history'),
              padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.sm),
              child: Column(
                children: [
                  for (final run in runs.take(_historyLimit)) _HistoryRow(run: run, today: today),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _StatsRow extends StatelessWidget {
  const _StatsRow({required this.stats, required this.color});

  final RoutineStats stats;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final rate = stats.rate30.value;
    return Row(
      children: [
        Expanded(
          child: GlassCard(
            key: const ValueKey('stat-rate'),
            padding: const EdgeInsets.all(Space.lg),
            child: Row(
              children: [
                ProgressRing(
                  value: rate ?? 0,
                  size: 52,
                  strokeWidth: 6,
                  color: color,
                  semanticLabel: rate == null ? 'No completion rate yet' : 'Completion rate ${Formatting.percent(rate)}',
                  child: Text(
                    rate == null ? '–' : Formatting.percent(rate),
                    style: AppText.caption.copyWith(color: dl.textPrimary, fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Completion', style: AppText.bodyStrong.copyWith(color: dl.textPrimary)),
                      Text(
                        rate == null
                            ? 'Builds as you go'
                            : '${stats.rate30.completed} of ${stats.rate30.scheduled} days · 30 d',
                        style: AppText.caption.copyWith(color: dl.textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: Space.md),
        Expanded(
          child: GlassCard(
            key: const ValueKey('stat-completed'),
            padding: const EdgeInsets.all(Space.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${stats.completedRuns}', style: AppText.numeric.copyWith(color: dl.textPrimary)),
                Text(
                  stats.averageDuration == null
                      ? (stats.completedRuns == 1 ? 'completion' : 'completions')
                      : '${stats.completedRuns == 1 ? 'completion' : 'completions'} · avg ${formatTimeTaken(stats.averageDuration!).toLowerCase()}',
                  style: AppText.caption.copyWith(color: dl.textSecondary),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _StepPreview extends StatelessWidget {
  const _StepPreview({
    required this.index,
    required this.step,
    required this.color,
    required this.done,
    required this.last,
  });

  final int index;
  final RoutineStep step;
  final Color color;
  final bool done;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: Space.md),
      decoration: BoxDecoration(
        border: last ? null : Border(bottom: BorderSide(color: dl.divider, width: Strokes.hairline)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: done ? color : color.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: done
                ? const Icon(Icons.check_rounded, size: 16, color: Color(0xFFFFFFFF))
                : Text('${index + 1}', style: AppText.caption.copyWith(color: color, fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(step.title, style: AppText.bodyStrong.copyWith(color: dl.textPrimary)),
                if (step.description != null)
                  Text(step.description!, style: AppText.caption.copyWith(color: dl.textSecondary)),
              ],
            ),
          ),
          if (step.durationMinutes != null)
            Padding(
              padding: const EdgeInsets.only(left: Space.sm),
              child: Text(
                Formatting.durationMinutes(step.durationMinutes!),
                style: AppText.caption.copyWith(color: dl.textTertiary),
              ),
            ),
        ],
      ),
    );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({required this.run, required this.today});

  final RoutineRun run;
  final LocalDate today;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final (String label, Color color, IconData icon) = switch (run.status) {
      RoutineRunStatus.completed => ('Completed', dl.success, Icons.check_circle_rounded),
      // A run left open on an earlier day can't be resumed any more.
      RoutineRunStatus.inProgress when run.localDate < today =>
        ('Not finished', dl.textTertiary, Icons.timelapse_rounded),
      RoutineRunStatus.inProgress => ('In progress', dl.accent, Icons.timelapse_rounded),
      RoutineRunStatus.exited => ('Stopped early', dl.textTertiary, Icons.remove_circle_rounded),
    };
    final completedAt = run.completedAt;
    final detail = [
      '${run.completedStepIds.length}/${run.totalSteps} steps',
      if (run.isCompleted && completedAt != null) formatTimeTaken(completedAt.difference(run.startedAt)),
    ].join(' · ');
    return Padding(
      key: ValueKey('history-${run.id}'),
      padding: const EdgeInsets.symmetric(vertical: Space.sm + 2),
      child: Row(
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(relativeDayLabel(run.localDate, today), style: AppText.bodyStrong.copyWith(color: dl.textPrimary)),
                Text(detail, style: AppText.caption.copyWith(color: dl.textSecondary)),
              ],
            ),
          ),
          Text(label, style: AppText.caption.copyWith(color: color, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}
