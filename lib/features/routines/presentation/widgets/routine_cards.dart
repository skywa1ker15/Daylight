import 'package:daylight/core/domain/routine_templates.dart';
import 'package:daylight/core/utilities/formatting.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:daylight/shared/providers.dart';
import 'package:material_ui/material_ui.dart';

import '../../application/routine_stats.dart';

/// Coloured rounded icon tile used across routine screens.
class RoutineIconTile extends StatelessWidget {
  const RoutineIconTile({super.key, required this.icon, required this.color, this.size = 46});

  final String icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.32),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [color.withValues(alpha: 0.30), color.withValues(alpha: 0.14)],
        ),
        border: Border.all(color: color.withValues(alpha: 0.28), width: Strokes.fine),
      ),
      alignment: Alignment.center,
      child: Icon(iconFor(icon), color: color, size: size * 0.5),
    );
  }
}

/// Small rounded status label (done / in progress / not started).
class RoutineStatusChip extends StatelessWidget {
  const RoutineStatusChip({super.key, required this.state, this.progressLabel});

  final RoutineTodayState state;

  /// e.g. "2/6" for in-progress runs.
  final String? progressLabel;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final (String label, Color color, IconData icon) = switch (state) {
      RoutineTodayState.done => ('Done today', dl.success, Icons.check_circle_rounded),
      RoutineTodayState.inProgress =>
        (progressLabel == null ? 'In progress' : 'In progress · $progressLabel', dl.accent, Icons.timelapse_rounded),
      RoutineTodayState.notStarted => ('Not started', dl.textSecondary, Icons.radio_button_unchecked_rounded),
      RoutineTodayState.notToday => ('Rest day', dl.textTertiary, Icons.bedtime_rounded),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: Space.xs),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(Radii.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: Space.xs),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.caption.copyWith(color: color, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

/// A user routine with its today status and a start/resume action.
class RoutineCard extends StatelessWidget {
  const RoutineCard({super.key, required this.status, required this.onTap, required this.onStart});

  final RoutineDayStatus status;
  final VoidCallback onTap;
  final VoidCallback? onStart;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final r = status.routine;
    final color = Color(r.color);
    final state = todayStateOf(status);
    final run = status.activeRun;
    final meta = [
      Formatting.plural(status.stepCount, 'step'),
      r.timeOfDay.label,
      scheduleLabel(r.schedule),
    ].join(' · ');
    return GlassCard(
      key: ValueKey('routine-card-${r.id}'),
      onTap: onTap,
      tint: color,
      semanticLabel: '${r.name}, $meta',
      padding: const EdgeInsets.all(Space.lg),
      child: Row(
        children: [
          RoutineIconTile(icon: r.icon, color: color),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(r.name,
                    style: AppText.headline.copyWith(color: dl.textPrimary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(meta, style: AppText.caption.copyWith(color: dl.textSecondary), maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: Space.sm),
                RoutineStatusChip(
                  state: state,
                  progressLabel: run == null
                      ? null
                      : '${run.completedStepIds.length.clamp(0, status.stepCount)}/${status.stepCount}',
                ),
              ],
            ),
          ),
          if (onStart != null) ...[
            const SizedBox(width: Space.sm),
            DaylightIconButton(
              key: ValueKey('routine-start-${r.id}'),
              icon: Icons.play_arrow_rounded,
              filled: true,
              size: 44,
              tooltip: state == RoutineTodayState.inProgress ? 'Resume ${r.name}' : 'Start ${r.name}',
              onPressed: onStart,
            ),
          ],
        ],
      ),
    );
  }
}

/// A built-in template tile.
class TemplateCard extends StatelessWidget {
  const TemplateCard({super.key, required this.template, required this.onTap, this.added = false});

  final RoutineTemplate template;
  final VoidCallback onTap;
  final bool added;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final color = Color(template.color);
    return GlassCard(
      key: ValueKey('template-${template.key}'),
      onTap: onTap,
      semanticLabel: '${template.name} template, ${template.steps.length} steps',
      padding: const EdgeInsets.all(Space.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              RoutineIconTile(icon: template.icon, color: color, size: 40),
              const Spacer(),
              if (added) Icon(Icons.check_circle_rounded, size: 18, color: dl.success),
            ],
          ),
          const SizedBox(height: Space.md),
          Text(template.name, style: AppText.headline.copyWith(color: dl.textPrimary)),
          const SizedBox(height: 2),
          Text(
            '${Formatting.plural(template.steps.length, 'step')} · ${Formatting.durationMinutes(template.totalMinutes)}',
            style: AppText.caption.copyWith(color: dl.textSecondary),
          ),
        ],
      ),
    );
  }
}
