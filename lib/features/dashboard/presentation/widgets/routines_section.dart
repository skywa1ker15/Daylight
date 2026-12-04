import 'package:daylight/app/routes.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../application/dashboard_controller.dart';
import '../../application/dashboard_logic.dart';
import 'dashboard_common.dart';

/// Today's routines in "up next" order with start / resume actions.
class RoutinesSection extends ConsumerWidget {
  const RoutinesSection({super.key});

  static const int maxRows = 4;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(todayRoutineStatusProvider);
    final ordered = ref.watch(dashboardRoutinesProvider);
    final due = ordered.value;
    final done = due?.where((s) => s.isCompletedToday).length ?? 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: 'Up next',
          subtitle: due == null || due.isEmpty ? null : '$done of ${due.length} done',
          actionLabel: 'See all',
          onAction: () => context.go(Routes.routines),
        ),
        ordered.when(
          skipLoadingOnReload: true,
          loading: () => const SectionLoading(rows: 1),
          error: (_, _) => SectionError(
            message: 'We couldn\'t load your routines.',
            onRetry: () => ref.invalidate(todayRoutineStatusProvider),
          ),
          data: (list) {
            if ((all.value ?? const []).isEmpty) {
              return InlinePrompt(
                icon: Icons.event_repeat_rounded,
                title: 'Add a routine',
                message: 'Start from a calm morning or evening template.',
                onTap: () => context.go(Routes.routines),
              );
            }
            if (list.isEmpty) {
              return const QuietNote(
                icon: Icons.event_available_rounded,
                text: 'No routines scheduled today.',
              );
            }
            final shown = list.take(maxRows).toList();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final s in shown)
                  Padding(
                    padding: const EdgeInsets.only(bottom: Space.sm),
                    child: RoutineTodayRow(key: ValueKey('routine-${s.routine.id}'), status: s),
                  ),
                if (list.length > shown.length)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(Space.xs, Space.xs, Space.xs, 0),
                    child: Text(
                      '+${list.length - shown.length} more today',
                      style: AppText.caption.copyWith(color: context.dl.textTertiary),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class RoutineTodayRow extends StatelessWidget {
  const RoutineTodayRow({super.key, required this.status});

  final RoutineDayStatus status;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final routine = status.routine;
    final color = Color(routine.color);
    final run = status.activeRun;

    final Widget trailing;
    if (status.isCompletedToday) {
      trailing = StatusPill(label: 'Done', color: dl.success, icon: Icons.check_rounded);
    } else if (status.stepCount == 0) {
      trailing = DaylightButton.secondary(
        key: ValueKey('routine-edit-${routine.id}'),
        label: 'Add steps',
        expand: false,
        size: DaylightButtonSize.compact,
        onPressed: () => context.push(Routes.routineEdit(routine.id)),
      );
    } else {
      trailing = DaylightButton(
        key: ValueKey('routine-start-${routine.id}'),
        label: run != null ? 'Resume' : 'Start',
        icon: Icons.play_arrow_rounded,
        expand: false,
        size: DaylightButtonSize.compact,
        onPressed: () => context.push(Routes.routineRun(routine.id)),
      );
    }

    return GlassCard(
      onTap: () => context.push(Routes.routineDetail(routine.id)),
      padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.md, Space.md),
      child: Row(
        children: [
          TileIcon(icon: iconFor(routine.icon), color: color, size: 40),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  routine.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.bodyStrong.copyWith(
                    color: status.isCompletedToday ? dl.textSecondary : dl.textPrimary,
                  ),
                ),
                const SizedBox(height: Space.xxs),
                Text(
                  DashboardText.routineSubtitle(status),
                  style: AppText.caption.copyWith(color: dl.textSecondary),
                ),
                if (run != null && !status.isCompletedToday) ...[
                  const SizedBox(height: Space.sm),
                  _MiniProgress(value: run.progress, color: color),
                ],
              ],
            ),
          ),
          const SizedBox(width: Space.sm),
          trailing,
        ],
      ),
    );
  }
}

class _MiniProgress extends StatelessWidget {
  const _MiniProgress({required this.value, required this.color});

  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(Radii.pill),
      child: SizedBox(
        height: 4,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: color.withValues(alpha: 0.16)),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: value.clamp(0.0, 1.0)),
              duration: Motion.of(context).slow,
              curve: Motion.standard,
              builder: (context, v, _) => FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: v,
                child: ColoredBox(color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
