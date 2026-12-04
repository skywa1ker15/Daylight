import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:daylight/app/routes.dart';
import 'package:daylight/core/domain/limit_policy.dart';
import 'package:daylight/core/errors/app_exception.dart';
import 'package:daylight/core/services/entitlement_providers.dart';
import 'package:daylight/core/utilities/formatting.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../application/habit_calendar.dart';
import '../application/habits_controller.dart';
import 'habit_actions.dart';
import 'widgets/habit_common.dart';

/// Habits tab: active habits (reorderable), today's check, archived habits.
class HabitsScreen extends ConsumerStatefulWidget {
  const HabitsScreen({super.key});

  @override
  ConsumerState<HabitsScreen> createState() => _HabitsScreenState();
}

class _HabitsScreenState extends ConsumerState<HabitsScreen> {
  /// Optimistic order while a reorder is being written.
  List<String>? _order;

  List<HabitDayStatus> _ordered(List<HabitDayStatus> all) {
    final order = _order;
    if (order == null) return all;
    final ids = all.map((s) => s.habit.id).toSet();
    if (ids.length != order.length || !order.every(ids.contains)) {
      _order = null;
      return all;
    }
    final byId = {for (final s in all) s.habit.id: s};
    return [for (final id in order) byId[id]!];
  }

  /// [newIndex] is already adjusted for the removed item (onReorderItem).
  Future<void> _reorder(List<HabitDayStatus> current, int oldIndex, int newIndex) async {
    if (oldIndex == newIndex) return;
    final ids = current.map((s) => s.habit.id).toList();
    final moved = ids.removeAt(oldIndex);
    ids.insert(newIndex, moved);
    setState(() => _order = ids);
    Haptics.selection();
    try {
      await ref.read(habitsControllerProvider).reorder(ids);
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() => _order = null);
      AppSnack.error(context, e.userMessage);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final statuses = ref.watch(todayHabitStatusProvider);
    final archived = ref.watch(archivedHabitsProvider);
    final premium = ref.watch(premiumProvider);
    final showArchived = ref.watch(showArchivedHabitsProvider);
    final navSpace = math.max(MediaQuery.paddingOf(context).bottom, GlassNavBar.occupiedHeight(context));
    final active = statuses.value;
    final archivedList = archived.value ?? const <Habit>[];

    final slivers = <Widget>[
      SliverToBoxAdapter(child: _Header(activeCount: active?.length, premium: premium)),
    ];

    if (statuses.hasError && active == null) {
      slivers.add(SliverToBoxAdapter(
        child: HabitErrorCard(
          message: 'We couldn\'t load your habits.',
          onRetry: () => ref.invalidate(todayHabitStatusProvider),
        ),
      ));
    } else if (active == null) {
      slivers.add(const SliverToBoxAdapter(child: HabitListSkeleton()));
    } else if (active.isEmpty) {
      slivers.add(SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.only(top: Space.xxl),
          child: EmptyState(
            icon: Icons.spa_rounded,
            title: archivedList.isEmpty ? 'Build your first habit' : 'No active habits',
            message: archivedList.isEmpty
                ? 'Pick one small thing you\'d like to do regularly. '
                    'Daylight keeps the streak, you keep the momentum.'
                : 'Restore an archived habit below, or start something new.',
            actionLabel: 'Create a habit',
            onAction: () => openNewHabit(context, ref),
          ),
        ),
      ));
    } else {
      final ordered = _ordered(active);
      if (!premium && ordered.length > LimitPolicy.freeActiveHabits) {
        slivers.add(SliverToBoxAdapter(child: _OverLimitNote(count: ordered.length)));
      }
      slivers.add(SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.xs, 0, Space.xs, Space.sm),
          child: Text(
            ordered.length > 1 ? 'Touch and hold a habit to reorder it.' : 'Tap a habit to see its history.',
            style: AppText.caption.copyWith(color: dl.textTertiary),
          ),
        ),
      ));
      slivers.add(SliverReorderableList(
        itemCount: ordered.length,
        onReorderStart: (_) => Haptics.medium(),
        onReorderItem: (a, b) => _reorder(ordered, a, b),
        proxyDecorator: (child, index, animation) => AnimatedBuilder(
          animation: animation,
          builder: (context, child) {
            final t = Curves.easeOut.transform(animation.value);
            return Transform.scale(scale: lerpDouble(1, 1.03, t), child: child);
          },
          child: child,
        ),
        itemBuilder: (context, index) {
          final s = ordered[index];
          return ReorderableDelayedDragStartListener(
            key: ValueKey('habit-row-${s.habit.id}'),
            index: index,
            child: Padding(
              padding: const EdgeInsets.only(bottom: Space.sm),
              child: HabitListRow(status: s),
            ),
          );
        },
      ));
    }

    if (archivedList.isNotEmpty) {
      slivers.add(SliverToBoxAdapter(
        child: SectionHeader(
          title: 'Archived',
          subtitle: Formatting.plural(archivedList.length, 'habit'),
          actionLabel: showArchived ? 'Hide' : 'Show',
          onAction: () {
            Haptics.selection();
            ref.read(showArchivedHabitsProvider.notifier).toggle();
          },
        ),
      ));
      if (showArchived) {
        slivers.add(SliverList.list(children: [
          for (final h in archivedList)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.sm),
              child: ArchivedHabitRow(key: ValueKey('archived-${h.id}'), habit: h),
            ),
        ]));
      }
    }

    return Scaffold(
      backgroundColor: const Color(0x00000000),
      body: CustomScrollView(
        slivers: [
          SliverSafeArea(
            bottom: false,
            sliver: SliverPadding(
              padding: EdgeInsets.fromLTRB(Space.screen, Space.lg, Space.screen, navSpace + Space.xxl),
              sliver: SliverMainAxisGroup(slivers: slivers),
            ),
          ),
        ],
      ),
    );
  }
}

class _Header extends ConsumerWidget {
  const _Header({required this.activeCount, required this.premium});

  final int? activeCount;
  final bool premium;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dl = context.dl;
    final count = activeCount;
    final String? subtitle;
    if (count == null) {
      subtitle = null;
    } else if (premium) {
      subtitle = Formatting.plural(count, 'active habit');
    } else {
      subtitle = '$count of ${LimitPolicy.freeActiveHabits} active habits on the free plan';
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.lg),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text('Habits', style: AppText.display.copyWith(color: dl.textPrimary)),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: Space.xs),
                  Text(
                    subtitle,
                    key: const ValueKey('habits-usage'),
                    style: AppText.body.copyWith(color: dl.textSecondary),
                  ),
                ],
              ],
            ),
          ),
          DaylightIconButton(
            key: const ValueKey('habits-add'),
            icon: Icons.add_rounded,
            tooltip: 'New habit',
            filled: true,
            size: 44,
            onPressed: () => openNewHabit(context, ref),
          ),
        ],
      ),
    );
  }
}

/// Shown when a lapsed subscription leaves more active habits than the free
/// plan allows: nothing is removed, new habits just wait.
class _OverLimitNote extends StatelessWidget {
  const _OverLimitNote({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.md),
      child: GlassCard(
        key: const ValueKey('habits-over-limit'),
        tint: dl.accent,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const PremiumBadge(compact: true),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: Text(
                    'All $count habits are still here',
                    style: AppText.bodyStrong.copyWith(color: dl.textPrimary),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Space.sm),
            Text(
              'The free plan includes ${LimitPolicy.freeActiveHabits} active habits. You can keep tracking and '
              'editing every habit you have; new habits are paused until you archive some or upgrade.',
              style: AppText.caption.copyWith(color: dl.textSecondary),
            ),
            const SizedBox(height: Space.md),
            DaylightButton.secondary(
              label: 'See Daylight Plus',
              expand: false,
              size: DaylightButtonSize.compact,
              onPressed: () => context.push(Routes.premium),
            ),
          ],
        ),
      ),
    );
  }
}

/// Active habit row: icon, name, schedule, streak and today's check.
class HabitListRow extends ConsumerStatefulWidget {
  const HabitListRow({super.key, required this.status});

  final HabitDayStatus status;

  @override
  ConsumerState<HabitListRow> createState() => _HabitListRowState();
}

class _HabitListRowState extends ConsumerState<HabitListRow> {
  bool? _pending;

  @override
  void didUpdateWidget(HabitListRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_pending != null && widget.status.isDone == _pending) _pending = null;
  }

  Future<void> _set(bool done) async {
    setState(() => _pending = done);
    if (done) Haptics.success();
    try {
      await ref.read(habitsControllerProvider).setDoneToday(widget.status.habit.id, done);
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() => _pending = null);
      AppSnack.error(context, e.userMessage);
    }
  }

  String _subtitle(HabitDayStatus s) {
    final schedule = s.habit.schedule;
    if (schedule.isWeekly) {
      return '${schedule.label} · ${s.completionsThisWeek} of ${schedule.weeklyTarget} this week';
    }
    if (!s.isDue && !s.isDone) return '${schedule.label} · Rest day today';
    return schedule.label;
  }

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final s = widget.status;
    final habit = s.habit;
    final color = Color(habit.color);
    final checked = _pending ?? s.isDone;
    final motion = Motion.of(context);
    final streak = s.streak;

    return GlassCard(
      onTap: () => context.push(Routes.habitDetail(habit.id)),
      tint: checked ? color : null,
      semanticLabel: '${habit.name}, ${habit.schedule.label}. Open details',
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
                  style: AppText.bodyStrong.copyWith(color: checked ? dl.textSecondary : dl.textPrimary),
                  child: Text(habit.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
                const SizedBox(height: Space.xxs),
                Text(
                  _subtitle(s),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.caption.copyWith(color: dl.textSecondary),
                ),
              ],
            ),
          ),
          if (streak.current > 0) ...[
            Semantics(
              label: 'Streak ${HabitText.streakCount(streak.current, streak.unit)}',
              excludeSemantics: true,
              child: StreakBadge(count: streak.current, unit: HabitText.unitWord(streak.unit), compact: true),
            ),
            const SizedBox(width: Space.sm),
          ],
          AnimatedCheck(
            key: ValueKey('habit-check-${habit.id}'),
            checked: checked,
            color: color,
            semanticLabel: checked ? '${habit.name}, done today. Tap to undo' : 'Complete ${habit.name} for today',
            onChanged: _set,
          ),
        ],
      ),
    );
  }
}

/// Archived habit row with a restore action.
class ArchivedHabitRow extends ConsumerWidget {
  const ArchivedHabitRow({super.key, required this.habit});

  final Habit habit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dl = context.dl;
    return GlassCard(
      onTap: () => context.push(Routes.habitDetail(habit.id)),
      semanticLabel: '${habit.name}, archived. Open details',
      padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.sm, Space.sm),
      child: Row(
        children: [
          Opacity(opacity: 0.55, child: TileIcon(icon: iconFor(habit.icon), color: Color(habit.color), size: 36)),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  habit.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.bodyStrong.copyWith(color: dl.textSecondary),
                ),
                const SizedBox(height: Space.xxs),
                Text(
                  'Archived · ${habit.schedule.label}',
                  style: AppText.caption.copyWith(color: dl.textTertiary),
                ),
              ],
            ),
          ),
          DaylightButton.ghost(
            key: ValueKey('restore-${habit.id}'),
            label: 'Restore',
            icon: Icons.unarchive_rounded,
            size: DaylightButtonSize.compact,
            onPressed: () => unarchiveHabit(context, ref, habit),
          ),
        ],
      ),
    );
  }
}
