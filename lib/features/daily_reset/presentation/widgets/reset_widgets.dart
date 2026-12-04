import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/widgets/widgets.dart';
import '../../../../shared/providers.dart';
import '../../application/daily_reset_controller.dart';

/// Completion ring with the percentage in the middle. When nothing was
/// planned ([empty]) it shows a calm dash instead of a misleading 0%.
class ResetRing extends StatelessWidget {
  const ResetRing({super.key, required this.percent, this.empty = false, this.size = 128});

  final int percent;
  final bool empty;
  final double size;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final large = size >= 110;
    return ProgressRing(
      value: empty ? 0 : percent / 100,
      size: size,
      strokeWidth: large ? 11 : 6,
      semanticLabel: empty ? 'Nothing was planned' : '$percent percent of the day completed',
      child: ExcludeSemantics(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (empty)
              Text('–', style: (large ? AppText.display : AppText.bodyStrong).copyWith(color: dl.textSecondary))
            else
              AnimatedCount(
                value: percent,
                format: (v) => '$v%',
                style: (large ? AppText.display : AppText.label).copyWith(color: dl.textPrimary),
              ),
            if (large)
              Text(empty ? 'nothing planned' : 'of your day', style: AppText.caption.copyWith(color: dl.textSecondary)),
          ],
        ),
      ),
    );
  }
}

/// One "x / y" stat tile.
class ResetStatTile extends StatelessWidget {
  const ResetStatTile({
    super.key,
    required this.icon,
    required this.label,
    required this.done,
    required this.total,
  });

  final IconData icon;
  final String label;
  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final complete = total > 0 && done >= total;
    return Semantics(
      container: true,
      label: total == 0 ? '$label: none scheduled' : '$label: $done of $total',
      child: ExcludeSemantics(
        child: GlassCard(
          padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 20, color: complete ? dl.success : dl.accent),
              const SizedBox(height: Space.sm),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: '$done', style: AppText.title.copyWith(color: dl.textPrimary)),
                    TextSpan(text: ' / $total', style: AppText.body.copyWith(color: dl.textTertiary)),
                  ],
                ),
                maxLines: 1,
              ),
              const SizedBox(height: Space.xs),
              Text(label, style: AppText.caption.copyWith(color: dl.textSecondary), maxLines: 1),
            ],
          ),
        ),
      ),
    );
  }
}

/// Habits / routines / tasks tiles in a row.
class ResetStatsRow extends StatelessWidget {
  const ResetStatsRow({
    super.key,
    required this.habitsDone,
    required this.habitsTotal,
    required this.routinesDone,
    required this.routinesTotal,
    required this.tasksDone,
    required this.tasksTotal,
  });

  factory ResetStatsRow.fromReset(DailyReset r) => ResetStatsRow(
        habitsDone: r.habitsCompleted,
        habitsTotal: r.habitsScheduled,
        routinesDone: r.routinesCompleted,
        routinesTotal: r.routinesScheduled,
        tasksDone: r.tasksCompleted,
        tasksTotal: r.tasksTotal,
      );

  factory ResetStatsRow.fromSummary(DaySummary s) => ResetStatsRow(
        habitsDone: s.habitsCompleted,
        habitsTotal: s.habitsDue,
        routinesDone: s.routinesCompleted,
        routinesTotal: s.routinesDue,
        tasksDone: s.tasksCompleted,
        tasksTotal: s.tasksTotal,
      );

  final int habitsDone;
  final int habitsTotal;
  final int routinesDone;
  final int routinesTotal;
  final int tasksDone;
  final int tasksTotal;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: ResetStatTile(
            icon: Icons.task_alt_rounded,
            label: 'Habits',
            done: habitsDone,
            total: habitsTotal,
          ),
        ),
        const SizedBox(width: Space.sm),
        Expanded(
          child: ResetStatTile(
            icon: Icons.event_repeat_rounded,
            label: 'Routines',
            done: routinesDone,
            total: routinesTotal,
          ),
        ),
        const SizedBox(width: Space.sm),
        Expanded(
          child: ResetStatTile(
            icon: Icons.checklist_rounded,
            label: 'Tasks',
            done: tasksDone,
            total: tasksTotal,
          ),
        ),
      ],
    );
  }
}

/// A question with its answer (or a soft "Skipped").
class ReflectionAnswerCard extends StatelessWidget {
  const ReflectionAnswerCard({super.key, required this.question, required this.answer, this.onTap});

  final ReflectionQuestion question;
  final String? answer;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final skipped = answer == null || answer!.trim().isEmpty;
    return GlassCard(
      onTap: onTap,
      semanticLabel: onTap == null ? null : 'Edit answer: ${question.prompt}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(question.prompt, style: AppText.label.copyWith(color: dl.textSecondary)),
              ),
              if (onTap != null) Icon(Icons.edit_rounded, size: 16, color: dl.textTertiary),
            ],
          ),
          const SizedBox(height: Space.sm),
          Text(
            skipped ? 'Skipped' : answer!.trim(),
            style: skipped
                ? AppText.body.copyWith(color: dl.textTertiary, fontStyle: FontStyle.italic)
                : AppText.body.copyWith(color: dl.textPrimary, height: 1.45),
          ),
        ],
      ),
    );
  }
}

/// Reassurance that reflections are private. Reflects the real sync state:
/// cloud sync is only active for Daylight Plus.
class PrivacyNote extends ConsumerWidget {
  const PrivacyNote({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dl = context.dl;
    final syncing = ref.watch(remoteSyncGatewayProvider) != null;
    final text = syncing
        ? 'Your reflections are private. They live on this device and are backed up to your '
            'account through Daylight Plus cloud sync.'
        : 'Your reflections are private and stored only on this device. They sync only if you '
            'turn on Daylight Plus cloud sync.';
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.lock_rounded, size: 16, color: dl.textTertiary),
        const SizedBox(width: Space.sm),
        Expanded(child: Text(text, style: AppText.caption.copyWith(color: dl.textTertiary))),
      ],
    );
  }
}

/// Small rounded step indicator ("Step 2 of 5").
class StepDots extends StatelessWidget {
  const StepDots({super.key, required this.count, required this.index});

  final int count;
  final int index;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final m = Motion.of(context);
    return Semantics(
      label: 'Step ${index + 1} of $count',
      child: ExcludeSemantics(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < count; i++)
              AnimatedContainer(
                duration: m.medium,
                curve: Motion.standard,
                margin: const EdgeInsets.symmetric(horizontal: 3),
                height: 6,
                width: i == index ? 22 : 6,
                decoration: BoxDecoration(
                  color: i <= index ? dl.accent : dl.divider,
                  borderRadius: BorderRadius.circular(Radii.pill),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
