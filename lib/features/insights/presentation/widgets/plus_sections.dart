import 'package:daylight/core/errors/app_exception.dart';
import 'package:daylight/core/services/service_providers.dart';
import 'package:daylight/core/utilities/formatting.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../application/insights_controller.dart';
import 'free_sections.dart';
import 'insight_card.dart';
import 'insight_charts.dart';
import 'locked_preview.dart';

/// Range pills (30 / 90 / 365 days). Locked for free users: tapping explains
/// the limit and offers the paywall.
class RangeSelector extends ConsumerWidget {
  const RangeSelector({super.key, required this.premium});

  final bool premium;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(insightsRangeProvider);
    return SegmentedPills<InsightsRange?>(
      key: const ValueKey('insights-range'),
      selected: premium ? selected : null,
      segments: [
        for (final r in InsightsRange.values) PillSegment(value: r, label: r.shortLabel, locked: !premium),
      ],
      onChanged: (r) {
        if (r == null || !premium) return;
        Haptics.selection();
        ref.read(insightsRangeProvider.notifier).select(r);
      },
      onLockedTap: (_) => showRangeLockedSheet(context),
    );
  }
}

/// Explains why longer ranges are locked and offers the upgrade.
Future<void> showRangeLockedSheet(BuildContext context) {
  Haptics.warning();
  return showGlassSheet<void>(
    context,
    title: 'Longer history is part of Plus',
    builder: (sheetContext) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'The free plan includes insights for the last 7 days. Daylight Plus adds 30, 90 and 365-day '
          'history, habit comparisons, trends and exportable progress reports.',
          style: AppText.body.copyWith(color: sheetContext.dl.textSecondary),
        ),
        const SizedBox(height: Space.xl),
        DaylightButton(
          label: 'Unlock with Daylight Plus',
          icon: Icons.auto_awesome_rounded,
          onPressed: () {
            Navigator.of(sheetContext).pop();
            openPremium(context);
          },
        ),
        const SizedBox(height: Space.sm),
        DaylightButton.ghost(
          label: 'Not now',
          expand: true,
          onPressed: () => Navigator.of(sheetContext).pop(),
        ),
      ],
    ),
  );
}

/// All Daylight Plus sections, either real (premium) or locked previews.
class PlusSections extends StatelessWidget {
  const PlusSections({super.key, required this.view, required this.premium});

  final InsightsView view;
  final bool premium;

  @override
  Widget build(BuildContext context) {
    final ext = view.extended;
    final children = <Widget>[
      SectionHeader(
        title: 'Deeper insights',
        subtitle: premium ? view.range.longLabel : 'Extended history with Daylight Plus',
        trailing: premium ? null : const PremiumBadge(),
      ),
      RangeSelector(premium: premium),
      const SizedBox(height: Space.md),
    ];
    if (premium && ext != null) {
      children.addAll([
        TrendChartCard(view: view),
        TrendsCard(view: view),
        BestHabitsCard(view: view),
        const HabitComparisonCard(),
        WeekdayChartCard(view: view),
        const ExportReportCard(),
      ]);
    } else {
      children.addAll(const [
        LockedPreview(
          title: 'Completion trend',
          description: 'See how your completion rate moves across 30 days, 90 days or a whole year.',
          shape: SkeletonShape.line,
        ),
        LockedPreview(
          title: 'Habit comparison',
          description: 'Compare every habit side by side and find your best performers.',
          shape: SkeletonShape.rows,
        ),
        LockedPreview(
          title: 'Weekday consistency',
          description: 'Discover which days of the week you\'re most consistent over months, not just a week.',
          shape: SkeletonShape.bars,
        ),
        LockedPreview(
          title: 'Trends',
          description: 'Compare this period with the one before it and see what\'s improving.',
          shape: SkeletonShape.line,
        ),
        ExportReportCard(),
      ]);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, c) in children.indexed)
          Padding(padding: EdgeInsets.only(bottom: i < 3 ? 0 : Space.md), child: c),
      ],
    );
  }
}

class TrendChartCard extends StatelessWidget {
  const TrendChartCard({super.key, required this.view});

  final InsightsView view;

  @override
  Widget build(BuildContext context) {
    final ext = view.extended!;
    final hasPoints = view.trendPoints.any((p) => p.rate != null);
    return InsightCard(
      key: const ValueKey('insights-trend-chart'),
      title: 'Completion trend',
      subtitle: switch (view.range) {
        InsightsRange.month => 'Daily · ${view.range.longLabel}',
        InsightsRange.quarter => 'Weekly · ${view.range.longLabel}',
        InsightsRange.year => 'Monthly · ${view.range.longLabel}',
      },
      info: MetricInfo.trendChart,
      child: !ext.isSufficient || !hasPoints
          ? const NotEnoughData(
              icon: Icons.show_chart_rounded,
              message: 'Your trend line appears after at least three scheduled check-ins in this range.',
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: StatFigure(
                        value: InsightsLogic.percent(ext.overall),
                        suffix: '%',
                        label: 'Completion rate',
                      ),
                    ),
                    Expanded(child: StatFigure(value: ext.totalCompletions, label: 'Check-ins')),
                  ],
                ),
                const SizedBox(height: Space.lg),
                CompletionTrendChart(key: ValueKey('trend-${view.range.name}'), points: view.trendPoints),
              ],
            ),
    );
  }
}

class TrendsCard extends StatelessWidget {
  const TrendsCard({super.key, required this.view});

  final InsightsView view;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final t = view.trend!;
    final delta = t.deltaPoints;
    final Widget body;
    if (delta == null) {
      body = NotEnoughData(
        icon: Icons.compare_arrows_rounded,
        message: 'We need at least three scheduled check-ins in both this period and the '
            '${t.days} days before it to compare them.',
      );
    } else {
      final rounded = delta.round();
      final up = rounded > 0;
      final flat = rounded == 0;
      final color = flat ? dl.textSecondary : (up ? dl.success : dl.warning);
      final improved = t.mostImproved;
      final improvedName = improved == null ? null : view.habitMeta[improved.habitId]?.name;
      final explanation = flat
          ? 'You completed ${Formatting.percent(t.current.value)} of scheduled habits in the last ${t.days} days — '
              'the same as the ${t.days} days before.'
          : 'You completed ${Formatting.percent(t.current.value)} of scheduled habits in the last ${t.days} days, '
              '${up ? 'up' : 'down'} ${rounded.abs()} ${rounded.abs() == 1 ? 'point' : 'points'} from '
              '${Formatting.percent(t.previous.value)} in the ${t.days} days before.';
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                flat ? Icons.trending_flat_rounded : (up ? Icons.trending_up_rounded : Icons.trending_down_rounded),
                color: color,
                size: 30,
              ),
              const SizedBox(width: Space.sm),
              Text(
                '${up ? '+' : (flat ? '±' : '−')}${rounded.abs()} pts',
                style: AppText.display.copyWith(color: color),
              ),
            ],
          ),
          const SizedBox(height: Space.sm),
          Text(explanation, style: AppText.body.copyWith(color: dl.textSecondary)),
          const SizedBox(height: Space.md),
          Text(
            'Check-ins: ${t.currentCompletions} now vs ${t.previousCompletions} before',
            style: AppText.caption.copyWith(color: dl.textTertiary),
          ),
          if (improvedName != null) ...[
            const SizedBox(height: 4),
            Text(
              'Most improved: $improvedName (+${improved!.deltaPoints!.round()} pts)',
              style: AppText.caption.copyWith(color: dl.textTertiary),
            ),
          ],
        ],
      );
    }
    return InsightCard(
      key: const ValueKey('insights-trends'),
      title: 'Trends',
      subtitle: 'This period vs the previous ${t.days} days',
      info: MetricInfo.trends,
      child: body,
    );
  }
}

class BestHabitsCard extends StatelessWidget {
  const BestHabitsCard({super.key, required this.view});

  final InsightsView view;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final best = view.extended!.bestHabits.where((c) => view.habitMeta.containsKey(c.habitId)).toList();
    return InsightCard(
      key: const ValueKey('insights-best'),
      title: 'Best-performing habits',
      subtitle: view.range.longLabel,
      info: MetricInfo.bestHabits,
      child: best.isEmpty
          ? const NotEnoughData(
              icon: Icons.emoji_events_rounded,
              message: 'Habits are ranked once they\'ve been scheduled at least three times in this range.',
            )
          : Column(
              children: [
                for (final (i, c) in best.indexed)
                  Row(
                    children: [
                      SizedBox(
                        width: 26,
                        child: Text(
                          '${i + 1}',
                          style: AppText.headline.copyWith(color: i == 0 ? dl.accent : dl.textTertiary),
                        ),
                      ),
                      Expanded(child: RateRow(meta: view.habitMeta[c.habitId]!, rate: c.rate)),
                    ],
                  ),
              ],
            ),
    );
  }
}

/// Every habit's rate in the window, sortable.
class HabitComparisonCard extends ConsumerWidget {
  const HabitComparisonCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(insightsViewProvider).value;
    final ext = view?.extended;
    if (view == null || ext == null) return const SizedBox.shrink();
    final sort = ref.watch(comparisonSortProvider);
    final rows = InsightsLogic.sortComparison(ext.habits, view.habitMeta, sort)
        .where((c) => !view.habitMeta[c.habitId]!.archived || c.rate.scheduled > 0)
        .toList();
    return InsightCard(
      key: const ValueKey('insights-comparison'),
      title: 'Habit comparison',
      subtitle: view.range.longLabel,
      info: MetricInfo.comparison,
      child: rows.isEmpty
          ? const NotEnoughData(message: 'Add a habit to compare its consistency here.')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SegmentedPills<ComparisonSort>(
                  key: const ValueKey('comparison-sort'),
                  height: 34,
                  selected: sort,
                  segments: const [
                    PillSegment(value: ComparisonSort.rate, label: 'Rate'),
                    PillSegment(value: ComparisonSort.streak, label: 'Streak'),
                    PillSegment(value: ComparisonSort.name, label: 'A–Z'),
                  ],
                  onChanged: (s) {
                    Haptics.selection();
                    ref.read(comparisonSortProvider.notifier).select(s);
                  },
                ),
                const SizedBox(height: Space.sm),
                for (final c in rows)
                  RateRow(
                    key: ValueKey('compare-${c.habitId}'),
                    meta: view.habitMeta[c.habitId]!,
                    rate: c.rate,
                    detail: [
                      if (c.rate.scheduled > 0) '${c.rate.completed} of ${c.rate.scheduled}',
                      if (c.rate.scheduled == 0) 'Nothing scheduled',
                      if (c.streak.current > 0)
                        '${c.streak.current}-${c.streak.unit.name == 'weeks' ? 'week' : 'day'} streak',
                    ].join(' · '),
                  ),
              ],
            ),
    );
  }
}

class WeekdayChartCard extends StatelessWidget {
  const WeekdayChartCard({super.key, required this.view});

  final InsightsView view;

  @override
  Widget build(BuildContext context) {
    final ext = view.extended!;
    final scheduled = ext.weekdays.fold<int>(0, (a, w) => a + w.rate.scheduled);
    final best = ext.mostConsistentWeekday;
    return InsightCard(
      key: const ValueKey('insights-weekday-chart'),
      title: 'Weekday consistency',
      subtitle: best == null
          ? view.range.longLabel
          : 'Strongest: ${kWeekdayLong[best.weekday - 1]} (${Formatting.percent(best.rate.value)})',
      info: MetricInfo.weekdayChart,
      child: scheduled < 3
          ? const NotEnoughData(
              icon: Icons.calendar_view_week_rounded,
              message: 'Keep checking in — your weekday pattern appears after a few scheduled days.',
            )
          : WeekdayRateChart(key: ValueKey('weekday-${view.range.name}'), weekdays: ext.weekdays),
    );
  }
}

/// Progress report export (CSV) — locked card for free users.
class ExportReportCard extends ConsumerStatefulWidget {
  const ExportReportCard({super.key});

  @override
  ConsumerState<ExportReportCard> createState() => _ExportReportCardState();
}

class _ExportReportCardState extends ConsumerState<ExportReportCard> {
  bool _busy = false;

  Future<void> _export() async {
    final premium = ref.read(premiumProvider);
    if (!premium) {
      openPremium(context);
      return;
    }
    Haptics.medium();
    setState(() => _busy = true);
    try {
      final outcome = await ref.read(insightsControllerProvider).exportReport();
      if (!mounted) return;
      switch (outcome) {
        case ExportOutcome.shared:
          Haptics.success();
          AppSnack.success(context, 'Progress report ready');
        case ExportOutcome.dismissed:
          AppSnack.show(context, 'Sharing cancelled. Export again whenever you like.');
        case ExportOutcome.requiresPremium:
          openPremium(context);
      }
    } on ExportException catch (e) {
      if (mounted) AppSnack.error(context, e.userMessage);
    } on AppException catch (e) {
      if (mounted) AppSnack.error(context, e.userMessage);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final premium = ref.watch(premiumProvider);
    return GlassCard(
      key: const ValueKey('insights-export'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              TileIcon(icon: Icons.ios_share_rounded, color: dl.accent, size: 36),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Progress report', style: AppText.headline),
                    Text(
                      'A CSV with every habit\'s totals, streaks and your daily history.',
                      style: AppText.caption.copyWith(color: dl.textSecondary),
                    ),
                  ],
                ),
              ),
              if (!premium) const PremiumBadge(compact: true),
            ],
          ),
          const SizedBox(height: Space.md),
          DaylightButton.secondary(
            key: const ValueKey('insights-export-button'),
            label: premium ? 'Export progress report' : 'Unlock with Daylight Plus',
            icon: premium ? Icons.download_rounded : Icons.lock_rounded,
            loading: _busy,
            onPressed: _export,
          ),
        ],
      ),
    );
  }
}
