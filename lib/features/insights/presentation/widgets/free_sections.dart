import 'package:daylight/app/routes.dart';
import 'package:daylight/core/domain/completion_rates.dart';
import 'package:daylight/core/utilities/formatting.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../application/insights_logic.dart';
import 'insight_card.dart';
import 'insight_charts.dart';

/// Seven-day activity chart with the week's completion rate.
class WeekOverviewCard extends StatelessWidget {
  const WeekOverviewCard({super.key, required this.view});

  final InsightsView view;

  @override
  Widget build(BuildContext context) {
    final week = view.week;
    final anythingDue = week.activity.any((d) => d.scheduled > 0);
    return InsightCard(
      key: const ValueKey('insights-week'),
      title: 'Weekly activity',
      subtitle: 'Last 7 days',
      info: MetricInfo.weeklyActivity,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: StatFigure(
                  value: week.isSufficient ? InsightsLogic.percent(week.overall) : null,
                  suffix: '%',
                  label: 'Completion rate',
                ),
              ),
              Expanded(
                child: StatFigure(
                  value: week.totalCompletions,
                  label: week.totalCompletions == 1 ? 'Check-in' : 'Check-ins',
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.lg),
          if (anythingDue)
            WeeklyActivityChart(days: week.activity, today: view.today)
          else
            const NotEnoughData(
              icon: Icons.bar_chart_rounded,
              message: 'Nothing was scheduled in the last 7 days, so there\'s no activity to chart yet.',
            ),
          if (anythingDue && !week.isSufficient) ...[
            const SizedBox(height: Space.md),
            const NotEnoughData(
              message: 'Your completion rate appears after at least three scheduled check-ins.',
            ),
          ],
        ],
      ),
    );
  }
}

/// Current and longest streak across habits.
class StreaksCard extends StatelessWidget {
  const StreaksCard({super.key, required this.view});

  final InsightsView view;

  String? _owner(StreakHighlight? s) => s == null ? null : view.habitMeta[s.habitId]?.name;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final current = view.currentStreak;
    final longest = view.longestStreak;
    Widget figure(StreakHighlight? s, String label) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            StatFigure(
              value: s?.count,
              suffix: s == null ? null : ' ${s.unitLabel}',
              label: label,
            ),
            const SizedBox(height: 2),
            Text(
              _owner(s) ?? 'No streak yet',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.caption.copyWith(color: dl.textTertiary),
            ),
          ],
        );
    return InsightCard(
      key: const ValueKey('insights-streaks'),
      title: 'Streaks',
      subtitle: 'Your best running and all-time streaks',
      info: MetricInfo.streaks,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: figure(current, 'Current streak')),
          const SizedBox(width: Space.md),
          Expanded(child: figure(longest, 'Longest streak')),
        ],
      ),
    );
  }
}

/// One habit or routine with its rate bar.
class RateRow extends StatelessWidget {
  const RateRow({super.key, required this.meta, required this.rate, this.detail});

  final ItemMeta meta;
  final CompletionRate rate;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final color = Color(meta.color);
    final pct = InsightsLogic.percent(rate);
    final label = rate.value == null
        ? '${meta.name}: nothing scheduled'
        : '${meta.name}: ${Formatting.percent(rate.value)}, ${rate.completed} of ${rate.scheduled}';
    return Semantics(
      label: detail == null ? label : '$label. $detail',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.sm),
        child: Row(
          children: [
            TileIcon(icon: HabitIcons.iconFor(meta.icon), color: color, size: 30),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          meta.archived ? '${meta.name} (archived)' : meta.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.bodyStrong,
                        ),
                      ),
                      Text(
                        pct == null ? '–' : '$pct%',
                        style: AppText.numeric.copyWith(color: pct == null ? dl.textTertiary : dl.textPrimary),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  RateBar(value: rate.value, color: color),
                  const SizedBox(height: 4),
                  Text(
                    detail ??
                        (rate.scheduled == 0
                            ? 'Nothing scheduled'
                            : '${rate.completed} of ${rate.scheduled} scheduled'),
                    style: AppText.caption.copyWith(color: dl.textTertiary),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Seven-day consistency per habit.
class HabitConsistencyCard extends StatelessWidget {
  const HabitConsistencyCard({super.key, required this.view});

  final InsightsView view;

  @override
  Widget build(BuildContext context) {
    final rows = view.week.habits.where((c) {
      final m = view.habitMeta[c.habitId];
      return m != null && (!m.archived || c.rate.scheduled > 0);
    }).toList();
    return InsightCard(
      key: const ValueKey('insights-consistency'),
      title: 'Habit consistency',
      subtitle: 'Last 7 days',
      info: MetricInfo.consistency,
      child: !view.week.isSufficient
          ? const NotEnoughData(
              message: 'Complete a few scheduled habits and your consistency will show up here.',
            )
          : Column(
              children: [
                for (final c in rows) RateRow(meta: view.habitMeta[c.habitId]!, rate: c.rate),
              ],
            ),
    );
  }
}

/// Seven-day routine completion.
class RoutineCompletionCard extends StatelessWidget {
  const RoutineCompletionCard({super.key, required this.view});

  final InsightsView view;

  @override
  Widget build(BuildContext context) {
    final overall = view.weekRoutineRate;
    final Widget body;
    if (view.routineCount == 0) {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const NotEnoughData(
            icon: Icons.wb_twilight_rounded,
            message: 'Add a routine to see how often you finish it.',
          ),
          const SizedBox(height: Space.sm),
          DaylightButton.ghost(
            label: 'Browse routines',
            onPressed: () => context.go(Routes.routines),
          ),
        ],
      );
    } else if (overall.scheduled == 0) {
      body = const NotEnoughData(message: 'None of your routines were due in the last 7 days.');
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StatFigure(value: InsightsLogic.percent(overall), suffix: '%', label: 'Routines completed'),
          const SizedBox(height: Space.sm),
          for (final r in view.week.routines)
            if (view.routineMeta[r.routineId] case final meta?) RateRow(meta: meta, rate: r.rate),
        ],
      );
    }
    return InsightCard(
      key: const ValueKey('insights-routines'),
      title: 'Routine completion',
      subtitle: 'Last 7 days',
      info: MetricInfo.routines,
      child: body,
    );
  }
}

/// Most consistent weekday (once there's a full week of data).
class BestWeekdayCard extends StatelessWidget {
  const BestWeekdayCard({super.key, required this.view});

  final InsightsView view;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final best = view.historyDays >= 7 ? view.week.mostConsistentWeekday : null;
    return InsightCard(
      key: const ValueKey('insights-weekday'),
      title: 'Most consistent weekday',
      subtitle: 'Last 7 days',
      info: MetricInfo.weekday,
      child: best == null
          ? NotEnoughData(
              icon: Icons.calendar_today_rounded,
              message: view.historyDays < 7
                  ? 'We\'ll name your strongest day after a full week of history.'
                  : 'Not enough scheduled habits per day yet to pick a standout day.',
            )
          : Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(gradient: dl.accentGradient, shape: BoxShape.circle),
                  child: Text(
                    kWeekdayShort[best.weekday - 1],
                    style: AppText.bodyStrong.copyWith(color: dl.onAccent),
                  ),
                ),
                const SizedBox(width: Space.lg),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(kWeekdayLong[best.weekday - 1], style: AppText.title),
                      Text(
                        '${Formatting.percent(best.rate.value)} · '
                        '${best.rate.completed} of ${best.rate.scheduled} habits done',
                        style: AppText.caption.copyWith(color: dl.textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

/// Daily Reset summary with a link to the reflection history.
class DailyResetSummaryCard extends StatelessWidget {
  const DailyResetSummaryCard({super.key, required this.view});

  final InsightsView view;

  @override
  Widget build(BuildContext context) {
    final r = view.resets;
    return InsightCard(
      key: const ValueKey('insights-resets'),
      title: 'Daily Reset',
      subtitle: 'This week (since Monday)',
      info: MetricInfo.dailyReset,
      child: r.total == 0
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const NotEnoughData(
                  icon: Icons.nights_stay_rounded,
                  message: 'Close your day with a Daily Reset and your reflections will be summarised here.',
                ),
                const SizedBox(height: Space.md),
                DaylightButton.secondary(
                  label: 'Start today\'s reset',
                  onPressed: () {
                    Haptics.light();
                    context.push(Routes.dailyReset);
                  },
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: StatFigure(
                        value: r.thisWeek,
                        label: r.thisWeek == 1 ? 'Reset this week' : 'Resets this week',
                      ),
                    ),
                    Expanded(
                      child: StatFigure(
                        value: r.averagePercentThisWeek,
                        suffix: '%',
                        label: 'Average day completion',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Space.sm),
                Text(
                  '${Formatting.plural(r.total, 'reflection')} saved in total'
                  '${r.lastDate == null ? '' : ' · last on ${shortDate(r.lastDate!)}'}',
                  style: AppText.caption.copyWith(color: context.dl.textTertiary),
                ),
                const SizedBox(height: Space.md),
                DaylightButton.secondary(
                  key: const ValueKey('insights-reset-history'),
                  label: 'View reflection history',
                  icon: Icons.history_rounded,
                  onPressed: () {
                    Haptics.light();
                    context.push(Routes.reflectionHistory);
                  },
                ),
              ],
            ),
    );
  }
}
