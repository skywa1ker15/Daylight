import 'package:daylight/app/routes.dart';
import 'package:daylight/core/errors/app_exception.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../application/dashboard_controller.dart';
import '../../application/dashboard_logic.dart';
import '../dashboard_actions.dart';
import 'dashboard_common.dart';

/// Habits due today with one-tap completion.
class HabitsSection extends ConsumerWidget {
  const HabitsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statuses = ref.watch(todayHabitStatusProvider);
    final due = statuses.value?.where((s) => s.isDue).toList();
    final done = due?.where((s) => s.isDone).length ?? 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: 'Today\'s habits',
          subtitle: due == null || due.isEmpty ? null : '$done of ${due.length} done',
          actionLabel: 'See all',
          onAction: () => context.go(Routes.habits),
        ),
        statuses.when(
          skipLoadingOnReload: true,
          loading: () => const SectionLoading(),
          error: (_, _) => SectionError(
            message: 'We couldn\'t load your habits.',
            onRetry: () => ref.invalidate(todayHabitStatusProvider),
          ),
          data: (all) {
            if (all.isEmpty) {
              return InlinePrompt(
                icon: Icons.task_alt_rounded,
                title: 'Add your first habit',
                message: 'Small, repeatable actions build your day.',
                onTap: () => openNewHabit(context, ref),
              );
            }
            final dueToday = all.where((s) => s.isDue).toList();
            final resting = all.length - dueToday.length;
            if (dueToday.isEmpty) {
              return const QuietNote(
                icon: Icons.spa_rounded,
                text: 'No habits scheduled today. Enjoy the breathing room.',
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final s in dueToday)
                  Padding(
                    padding: const EdgeInsets.only(bottom: Space.sm),
                    child: HabitTodayRow(key: ValueKey('habit-${s.habit.id}'), status: s),
                  ),
                if (resting > 0)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(Space.xs, Space.xs, Space.xs, 0),
                    child: Text(
                      resting == 1 ? '1 more habit is resting today' : '$resting more habits are resting today',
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

/// One habit: icon, name, weekly/streak detail and the completion check.
class HabitTodayRow extends ConsumerStatefulWidget {
  const HabitTodayRow({super.key, required this.status});

  final HabitDayStatus status;

  @override
  ConsumerState<HabitTodayRow> createState() => _HabitTodayRowState();
}

class _HabitTodayRowState extends ConsumerState<HabitTodayRow> {
  /// Optimistic value while the write is in flight, so the check animates
  /// immediately even before the database stream catches up.
  bool? _pending;

  @override
  void didUpdateWidget(HabitTodayRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_pending != null && widget.status.isDone == _pending) _pending = null;
  }

  Future<void> _set(bool done) async {
    setState(() => _pending = done);
    try {
      await ref.read(dashboardControllerProvider).setHabitDone(widget.status.habit.id, done);
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() => _pending = null);
      AppSnack.error(context, e.userMessage);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final s = widget.status;
    final habit = s.habit;
    final color = Color(habit.color);
    final checked = _pending ?? s.isDone;
    final motion = Motion.of(context);

    return GlassCard(
      onTap: () => context.push(Routes.habitDetail(habit.id)),
      tint: checked ? color : null,
      padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm + 2, Space.sm, Space.sm + 2),
      child: Row(
        children: [
          TileIcon(icon: iconFor(habit.icon), color: color, size: 40),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AnimatedDefaultTextStyle(
                  duration: motion.medium,
                  style: AppText.bodyStrong.copyWith(
                    color: checked ? dl.textSecondary : dl.textPrimary,
                  ),
                  child: Text(habit.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
                const SizedBox(height: Space.xxs),
                Text(
                  DashboardText.habitSubtitle(s),
                  style: AppText.caption.copyWith(color: dl.textSecondary),
                ),
              ],
            ),
          ),
          AnimatedCheck(
            key: ValueKey('habit-check-${habit.id}'),
            checked: checked,
            color: color,
            semanticLabel: checked ? '${habit.name}, done. Tap to undo' : 'Complete ${habit.name}',
            onChanged: _set,
          ),
        ],
      ),
    );
  }
}
