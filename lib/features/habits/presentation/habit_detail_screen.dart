import 'package:daylight/app/routes.dart';
import 'package:daylight/core/errors/app_exception.dart';
import 'package:daylight/core/utilities/formatting.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../application/habit_calendar.dart';
import '../application/habits_controller.dart';
import 'habit_actions.dart';
import 'widgets/habit_calendar_view.dart';
import 'widgets/habit_common.dart';

/// One habit: today's check, streaks, completion rates, calendar, history.
class HabitDetailScreen extends ConsumerWidget {
  const HabitDetailScreen({super.key, required this.habitId});

  final String habitId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statsAsync = ref.watch(habitStatsProvider(habitId));
    final today = ref.watch(todayProvider);
    final stats = statsAsync.value;

    if (stats == null) {
      final Widget body;
      if (statsAsync.hasError) {
        body = Padding(
          padding: const EdgeInsets.all(Space.screen),
          child: HabitErrorCard(
            message: 'We couldn\'t load this habit.',
            onRetry: () => ref.invalidate(habitStatsProvider(habitId)),
          ),
        );
      } else if (statsAsync.isLoading) {
        body = const Padding(
          padding: EdgeInsets.all(Space.screen),
          child: HabitListSkeleton(count: 4, height: 96),
        );
      } else {
        body = EmptyState(
          icon: Icons.search_off_rounded,
          title: 'Habit not found',
          message: 'It may have been deleted.',
          actionLabel: 'Back to habits',
          onAction: () => context.go(Routes.habits),
        );
      }
      return DaylightPage(title: 'Habit', body: body);
    }

    final habit = stats.habit;
    final navSpace = MediaQuery.paddingOf(context).bottom + Space.xxxl;

    return DaylightPage(
      title: habit.name,
      subtitle: [
        habit.schedule.label,
        if (habit.reminderMinutes != null) 'Reminder ${Formatting.minutesTo12h(habit.reminderMinutes!)}',
      ].join(' · '),
      actions: [
        DaylightIconButton(
          key: const ValueKey('detail-edit'),
          icon: Icons.edit_rounded,
          tooltip: 'Edit habit',
          onPressed: () => context.push(Routes.habitEdit(habit.id)),
        ),
      ],
      body: ListView(
        padding: EdgeInsets.fromLTRB(Space.screen, Space.sm, Space.screen, navSpace),
        children: [
          if (habit.isArchived) ...[
            _ArchivedBanner(habit: habit),
            const SizedBox(height: Space.md),
          ],
          _HeroCard(stats: stats, today: today),
          const SizedBox(height: Space.md),
          _StreakRow(stats: stats),
          const SizedBox(height: Space.md),
          _RatesRow(stats: stats),
          const SectionHeader(title: 'Calendar'),
          HabitCalendarView(
            stats: stats,
            today: today,
            onDayTap: (date) => _onDayTap(context, ref, stats, date, today),
          ),
          _HistorySection(stats: stats, today: today),
          const SizedBox(height: Space.xl),
          DaylightListGroup(
            header: 'Manage',
            children: [
              DaylightListTile(
                title: 'Edit habit',
                icon: Icons.edit_rounded,
                onTap: () => context.push(Routes.habitEdit(habit.id)),
              ),
              if (habit.isArchived)
                DaylightListTile(
                  key: const ValueKey('detail-unarchive'),
                  title: 'Restore habit',
                  icon: Icons.unarchive_rounded,
                  onTap: () => unarchiveHabit(context, ref, habit),
                )
              else
                DaylightListTile(
                  key: const ValueKey('detail-archive'),
                  title: 'Archive habit',
                  icon: Icons.archive_rounded,
                  onTap: () => archiveHabit(context, ref, habit),
                ),
              DaylightListTile(
                key: const ValueKey('detail-delete'),
                title: 'Delete habit',
                icon: Icons.delete_rounded,
                destructive: true,
                onTap: () async {
                  final deleted = await deleteHabit(context, ref, habit);
                  if (!deleted || !context.mounted) return;
                  final router = GoRouter.of(context);
                  if (router.canPop()) {
                    router.pop();
                  } else {
                    router.go(Routes.habits);
                  }
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  static Future<void> _onDayTap(
    BuildContext context,
    WidgetRef ref,
    HabitStats stats,
    LocalDate date,
    LocalDate today,
  ) async {
    if (!HabitCalendar.canEdit(stats, date, today)) {
      final String message;
      if (date > today) {
        message = 'That day hasn\'t happened yet.';
      } else if (stats.habit.isArchived) {
        message = 'Restore this habit to update its history.';
      } else if (date < stats.createdOn) {
        message = 'This habit didn\'t exist yet on that day.';
      } else {
        message = 'Only the last $kHabitEditableDays days can be changed, so your history stays honest.';
      }
      Haptics.light();
      AppSnack.show(context, message);
      return;
    }
    final done = !stats.completedDates.contains(date);
    if (done) {
      Haptics.success();
    } else {
      Haptics.light();
    }
    try {
      await ref.read(habitsControllerProvider).setDone(stats.habit.id, date, done);
    } on AppException catch (e) {
      if (context.mounted) AppSnack.error(context, e.userMessage);
    }
  }
}

class _ArchivedBanner extends ConsumerWidget {
  const _ArchivedBanner({required this.habit});

  final Habit habit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dl = context.dl;
    return GlassCard(
      key: const ValueKey('detail-archived-banner'),
      padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.sm, Space.md),
      child: Row(
        children: [
          Icon(Icons.archive_rounded, color: dl.textSecondary, size: 20),
          const SizedBox(width: Space.md),
          Expanded(
            child: Text(
              'Archived. Its history is kept safe.',
              style: AppText.caption.copyWith(color: dl.textSecondary),
            ),
          ),
          DaylightButton.ghost(
            label: 'Restore',
            size: DaylightButtonSize.compact,
            onPressed: () => unarchiveHabit(context, ref, habit),
          ),
        ],
      ),
    );
  }
}

/// Icon, description and today's completion with celebratory feedback.
class _HeroCard extends ConsumerStatefulWidget {
  const _HeroCard({required this.stats, required this.today});

  final HabitStats stats;
  final LocalDate today;

  @override
  ConsumerState<_HeroCard> createState() => _HeroCardState();
}

class _HeroCardState extends ConsumerState<_HeroCard> with SingleTickerProviderStateMixin {
  late final AnimationController _burst = AnimationController(vsync: this, duration: Motion.emphasizedBase);
  bool? _pending;

  bool get _doneToday => widget.stats.completedDates.contains(widget.today);

  @override
  void didUpdateWidget(_HeroCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_pending != null && _doneToday == _pending) _pending = null;
  }

  @override
  void dispose() {
    _burst.dispose();
    super.dispose();
  }

  Future<void> _set(bool done) async {
    setState(() => _pending = done);
    if (done) {
      Haptics.success();
      if (!Motion.isReduced(context)) _burst.forward(from: 0);
    }
    try {
      await ref.read(habitsControllerProvider).setDoneToday(widget.stats.habit.id, done);
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() => _pending = null);
      AppSnack.error(context, e.userMessage);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final motion = Motion.of(context);
    final habit = widget.stats.habit;
    final color = Color(habit.color);
    final done = _pending ?? _doneToday;
    final scheduledToday = widget.stats.isScheduledOn(widget.today) && widget.today >= widget.stats.createdOn;

    final String status;
    if (habit.isArchived) {
      status = 'Restore this habit to keep tracking it.';
    } else if (done) {
      status = 'Done for today. Nice work.';
    } else if (habit.schedule.isWeekly) {
      status = 'Any day counts toward your weekly goal.';
    } else if (!scheduledToday) {
      status = 'Rest day. Completing it anyway is a bonus.';
    } else {
      status = 'Tap the circle when you\'re done.';
    }

    return GlassCard(
      blur: true,
      tint: color,
      padding: const EdgeInsets.all(Space.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              TileIcon(icon: iconFor(habit.icon), color: color, size: 52),
              const SizedBox(width: Space.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Today', style: AppText.overline.copyWith(color: dl.textTertiary)),
                    const SizedBox(height: Space.xxs),
                    AnimatedSwitcher(
                      duration: motion.medium,
                      child: Text(
                        status,
                        key: ValueKey(status),
                        style: AppText.bodyStrong.copyWith(color: dl.textPrimary),
                      ),
                    ),
                  ],
                ),
              ),
              if (!habit.isArchived)
                SizedBox(
                  width: 64,
                  height: 64,
                  child: Stack(
                    alignment: Alignment.center,
                    clipBehavior: Clip.none,
                    children: [
                      AnimatedBuilder(
                        animation: _burst,
                        builder: (context, _) {
                          final t = Motion.standard.transform(_burst.value);
                          if (_burst.value == 0 || _burst.value == 1) return const SizedBox.shrink();
                          return IgnorePointer(
                            child: Container(
                              width: 44 + 40 * t,
                              height: 44 + 40 * t,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(color: color.withValues(alpha: (1 - t) * 0.6), width: 3),
                              ),
                            ),
                          );
                        },
                      ),
                      AnimatedCheck(
                        key: const ValueKey('detail-today-check'),
                        size: 44,
                        checked: done,
                        color: color,
                        semanticLabel: done ? '${habit.name}, done today. Tap to undo' : 'Complete ${habit.name} today',
                        onChanged: _set,
                      ),
                    ],
                  ),
                ),
            ],
          ),
          if (habit.description != null) ...[
            const SizedBox(height: Space.lg),
            Text(habit.description!, style: AppText.body.copyWith(color: dl.textSecondary)),
          ],
        ],
      ),
    );
  }
}

class _StreakRow extends StatelessWidget {
  const _StreakRow({required this.stats});

  final HabitStats stats;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final streak = stats.streak;
    final unit = HabitText.unitWord(streak.unit);
    final weekly = stats.habit.schedule.isWeekly;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: GlassCard(
              key: const ValueKey('detail-current-streak'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Current streak', style: AppText.caption.copyWith(color: dl.textSecondary)),
                  const SizedBox(height: Space.sm),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: StreakBadge(count: streak.current, unit: unit, large: true),
                  ),
                  const SizedBox(height: Space.sm),
                  Text(
                    weekly ? 'Weeks in a row you met your goal.' : 'Scheduled days in a row.',
                    style: AppText.caption.copyWith(color: dl.textTertiary),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: GlassCard(
              key: const ValueKey('detail-longest-streak'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Longest streak', style: AppText.caption.copyWith(color: dl.textSecondary)),
                  const SizedBox(height: Space.sm),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      AnimatedCount(
                        value: streak.longest,
                        style: AppText.numeric.copyWith(fontSize: 30, color: dl.textPrimary),
                      ),
                      const SizedBox(width: Space.xs),
                      Text(
                        streak.longest == 1 ? unit : '${unit}s',
                        style: AppText.body.copyWith(color: dl.textSecondary),
                      ),
                    ],
                  ),
                  const SizedBox(height: Space.sm),
                  Text(
                    '${Formatting.plural(stats.totalCompletions, 'completion')} in total.',
                    style: AppText.caption.copyWith(color: dl.textTertiary),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RatesRow extends StatelessWidget {
  const _RatesRow({required this.stats});

  final HabitStats stats;

  @override
  Widget build(BuildContext context) {
    final schedule = stats.habit.schedule;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _RateCard(
              key: const ValueKey('detail-weekly-rate'),
              title: 'This week',
              rate: stats.weeklyRate,
              color: Color(stats.habit.color),
              explanation: HabitText.rateExplanation(schedule, days: 7),
            ),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: _RateCard(
              key: const ValueKey('detail-monthly-rate'),
              title: 'This month',
              rate: stats.monthlyRate,
              color: Color(stats.habit.color),
              explanation: HabitText.rateExplanation(schedule, days: 30),
            ),
          ),
        ],
      ),
    );
  }
}

class _RateCard extends StatelessWidget {
  const _RateCard({super.key, required this.title, required this.rate, required this.color, required this.explanation});

  final String title;
  final double? rate;
  final Color color;
  final String explanation;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final value = rate;
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ProgressRing(
                value: value ?? 0,
                size: 52,
                strokeWidth: 6,
                color: color,
                semanticLabel: '$title completion ${Formatting.percent(value)}',
                child: Text(
                  Formatting.percent(value),
                  style: AppText.label.copyWith(color: dl.textPrimary, fontSize: 12),
                ),
              ),
              const SizedBox(width: Space.md),
              Expanded(child: Text(title, style: AppText.bodyStrong.copyWith(color: dl.textPrimary))),
            ],
          ),
          const SizedBox(height: Space.sm),
          Text(
            value == null ? 'Nothing was scheduled yet in this period.' : explanation,
            style: AppText.caption.copyWith(color: dl.textTertiary),
          ),
        ],
      ),
    );
  }
}

class _HistorySection extends StatefulWidget {
  const _HistorySection({required this.stats, required this.today});

  final HabitStats stats;
  final LocalDate today;

  @override
  State<_HistorySection> createState() => _HistorySectionState();
}

class _HistorySectionState extends State<_HistorySection> {
  static const int _collapsed = 7;
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final dates = widget.stats.completedDates.where((d) => d <= widget.today).toList()
      ..sort((a, b) => b.compareTo(a));
    final shown = _expanded ? dates : dates.take(_collapsed).toList();
    final color = Color(widget.stats.habit.color);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: 'History',
          subtitle: dates.isEmpty ? null : Formatting.plural(dates.length, 'completion'),
          actionLabel: dates.length > _collapsed ? (_expanded ? 'Show less' : 'Show all') : null,
          onAction: dates.length > _collapsed
              ? () {
                  Haptics.selection();
                  setState(() => _expanded = !_expanded);
                }
              : null,
        ),
        if (dates.isEmpty)
          GlassCard(
            key: const ValueKey('history-empty'),
            child: Row(
              children: [
                Icon(Icons.history_rounded, color: dl.textTertiary),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Text(
                    'No completions yet. Your first check-in will show up here.',
                    style: AppText.caption.copyWith(color: dl.textSecondary),
                  ),
                ),
              ],
            ),
          )
        else
          GlassCard(
            key: const ValueKey('history-list'),
            padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.xs),
            child: Column(
              children: [
                for (var i = 0; i < shown.length; i++) ...[
                  if (i > 0) Divider(height: 1, thickness: 0.5, color: dl.divider),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: Space.md),
                    child: Row(
                      children: [
                        Icon(Icons.check_circle_rounded, color: color, size: 20),
                        const SizedBox(width: Space.md),
                        Expanded(
                          child: Text(
                            HabitText.relativeDate(shown[i], widget.today),
                            style: AppText.body.copyWith(color: dl.textPrimary),
                          ),
                        ),
                        if (!widget.stats.isScheduledOn(shown[i]))
                          Text('Bonus', style: AppText.caption.copyWith(color: dl.textTertiary)),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}
