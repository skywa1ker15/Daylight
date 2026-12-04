import 'dart:math' as math;

import 'package:daylight/core/domain/dates.dart';
import 'package:daylight/core/domain/insights_calculator.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../../application/insights_logic.dart';

const List<String> kWeekdayShort = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const List<String> kWeekdayLong = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const List<String> kMonthShort = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String shortDate(LocalDate d) => '${kMonthShort[d.month - 1]} ${d.day}';

/// Animates 0 → 1 once when first shown (instant under reduced motion), so
/// charts grow into place.
class _GrowIn extends StatelessWidget {
  const _GrowIn({required this.builder});

  final Widget Function(double t) builder;

  @override
  Widget build(BuildContext context) {
    final motion = Motion.of(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: motion.reduced ? 1 : 0, end: 1),
      duration: motion.emphasized,
      curve: Motion.emphasizedCurve,
      builder: (context, t, _) => builder(t),
    );
  }
}

BarTouchTooltipData _barTooltip(DaylightTheme dl, String Function(int group) text) => BarTouchTooltipData(
      getTooltipColor: (_) => dl.isDark ? const Color(0xF02C2C2E) : const Color(0xF2FFFFFF),
      tooltipBorderRadius: BorderRadius.circular(Radii.sm),
      tooltipPadding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.sm),
      tooltipMargin: 8,
      fitInsideHorizontally: true,
      fitInsideVertically: true,
      tooltipBorder: BorderSide(color: dl.glassBorder),
      getTooltipItem: (group, groupIndex, rod, rodIndex) => BarTooltipItem(
        text(groupIndex),
        AppText.caption.copyWith(color: dl.textPrimary, fontWeight: FontWeight.w600),
      ),
    );

/// Seven rounded bars: completed habits per day over the due track.
class WeeklyActivityChart extends StatelessWidget {
  const WeeklyActivityChart({super.key, required this.days, required this.today});

  final List<DayActivity> days;
  final LocalDate today;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final maxY = math.max(1, days.fold<int>(0, (m, d) => math.max(m, math.max(d.scheduled, d.completed)))).toDouble();
    final summary = days
        .map((d) => '${kWeekdayLong[d.date.weekday - 1]}: ${d.completed} of ${d.scheduled} habits')
        .join(', ');
    return Semantics(
      label: 'Weekly activity chart. $summary',
      excludeSemantics: true,
      child: SizedBox(
        height: 168,
        child: _GrowIn(
          builder: (t) => BarChart(
            key: const ValueKey('weekly-activity-chart'),
            duration: Duration.zero,
            BarChartData(
              maxY: maxY,
              minY: 0,
              alignment: BarChartAlignment.spaceAround,
              gridData: const FlGridData(show: false),
              borderData: FlBorderData(show: false),
              titlesData: FlTitlesData(
                leftTitles: const AxisTitles(),
                rightTitles: const AxisTitles(),
                topTitles: const AxisTitles(),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 28,
                    getTitlesWidget: (value, meta) {
                      final i = value.toInt();
                      if (i < 0 || i >= days.length) return const SizedBox.shrink();
                      final d = days[i].date;
                      final isToday = d == today;
                      return SideTitleWidget(
                        meta: meta,
                        space: 8,
                        child: Text(
                          isToday ? 'Today' : kWeekdayShort[d.weekday - 1],
                          style: AppText.caption.copyWith(
                            color: isToday ? dl.accent : dl.textTertiary,
                            fontWeight: isToday ? FontWeight.w600 : FontWeight.w500,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              barTouchData: BarTouchData(
                touchTooltipData: _barTooltip(dl, (i) {
                  final d = days[i];
                  if (d.scheduled == 0) return '${shortDate(d.date)}\nNothing due';
                  return '${shortDate(d.date)}\n${d.completed} of ${d.scheduled} done';
                }),
              ),
              barGroups: [
                for (var i = 0; i < days.length; i++)
                  BarChartGroupData(
                    x: i,
                    barRods: [
                      BarChartRodData(
                        toY: days[i].completed * t,
                        width: 22,
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: [dl.accent, dl.accentSecondary],
                        ),
                        borderRadius: BorderRadius.circular(Radii.pill),
                        backDrawRodData: BackgroundBarChartRodData(
                          show: true,
                          toY: days[i].scheduled == 0 ? maxY * 0.04 : days[i].scheduled.toDouble(),
                          color: dl.isDark ? const Color(0x1AFFFFFF) : const Color(0x121C1C1E),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Completion rate per weekday (0–100%), rounded accent bars.
class WeekdayRateChart extends StatelessWidget {
  const WeekdayRateChart({super.key, required this.weekdays});

  final List<WeekdayConsistency> weekdays;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final summary = weekdays.map((w) {
      final v = w.rate.value;
      return '${kWeekdayLong[w.weekday - 1]}: ${v == null ? 'no data' : '${(v * 100).round()} percent'}';
    }).join(', ');
    return Semantics(
      label: 'Weekday consistency chart. $summary',
      excludeSemantics: true,
      child: SizedBox(
        height: 150,
        child: _GrowIn(
          builder: (t) => BarChart(
            key: const ValueKey('weekday-chart'),
            duration: Duration.zero,
            BarChartData(
              maxY: 1,
              minY: 0,
              alignment: BarChartAlignment.spaceAround,
              gridData: const FlGridData(show: false),
              borderData: FlBorderData(show: false),
              titlesData: FlTitlesData(
                leftTitles: const AxisTitles(),
                rightTitles: const AxisTitles(),
                topTitles: const AxisTitles(),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 26,
                    getTitlesWidget: (value, meta) {
                      final i = value.toInt();
                      if (i < 0 || i >= weekdays.length) return const SizedBox.shrink();
                      return SideTitleWidget(
                        meta: meta,
                        child: Text(
                          kWeekdayShort[weekdays[i].weekday - 1].substring(0, 1),
                          style: AppText.caption.copyWith(color: dl.textTertiary),
                        ),
                      );
                    },
                  ),
                ),
              ),
              barTouchData: BarTouchData(
                touchTooltipData: _barTooltip(dl, (i) {
                  final w = weekdays[i];
                  final v = w.rate.value;
                  final name = kWeekdayLong[w.weekday - 1];
                  if (v == null) return '$name\nNothing scheduled';
                  return '$name\n${(v * 100).round()}% · ${w.rate.completed}/${w.rate.scheduled}';
                }),
              ),
              barGroups: [
                for (var i = 0; i < weekdays.length; i++)
                  BarChartGroupData(
                    x: i,
                    barRods: [
                      BarChartRodData(
                        toY: (weekdays[i].rate.value ?? 0) * t,
                        width: 18,
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: [dl.accent, dl.accentSecondary],
                        ),
                        borderRadius: BorderRadius.circular(Radii.pill),
                        backDrawRodData: BackgroundBarChartRodData(
                          show: true,
                          toY: 1,
                          color: dl.isDark ? const Color(0x14FFFFFF) : const Color(0x0F1C1C1E),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Smooth area chart of completion rate per bucket; empty buckets are gaps.
class CompletionTrendChart extends StatelessWidget {
  const CompletionTrendChart({super.key, required this.points});

  final List<TrendPoint> points;

  String _label(TrendPoint p) => p.from == p.to ? shortDate(p.to) : '${shortDate(p.from)} – ${shortDate(p.to)}';

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final rated = points.where((p) => p.rate != null).toList();
    final avg = rated.isEmpty
        ? null
        : rated.fold<int>(0, (a, p) => a + p.completed) / rated.fold<int>(0, (a, p) => a + p.scheduled);
    final summary = avg == null
        ? 'No data'
        : 'From ${_label(points.first)} to ${_label(points.last)}, average ${(avg * 100).round()} percent';
    return Semantics(
      label: 'Completion trend chart. $summary',
      excludeSemantics: true,
      child: SizedBox(
        height: 180,
        child: _GrowIn(
          builder: (t) => LineChart(
            key: const ValueKey('trend-chart'),
            duration: Duration.zero,
            LineChartData(
              minY: 0,
              maxY: 1.05,
              minX: 0,
              maxX: math.max(1, points.length - 1).toDouble(),
              gridData: const FlGridData(show: false),
              borderData: FlBorderData(show: false),
              clipData: const FlClipData.all(),
              titlesData: FlTitlesData(
                leftTitles: const AxisTitles(),
                rightTitles: const AxisTitles(),
                topTitles: const AxisTitles(),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 26,
                    interval: 1,
                    getTitlesWidget: (value, meta) {
                      final i = value.toInt();
                      if (value != i.toDouble() || points.isEmpty) return const SizedBox.shrink();
                      if (i != 0 && i != points.length - 1) return const SizedBox.shrink();
                      return SideTitleWidget(
                        meta: meta,
                        fitInside: SideTitleFitInsideData.fromTitleMeta(meta),
                        child: Text(
                          i == points.length - 1 ? 'Today' : shortDate(points[i].from),
                          style: AppText.caption.copyWith(color: dl.textTertiary),
                        ),
                      );
                    },
                  ),
                ),
              ),
              lineTouchData: LineTouchData(
                getTouchedSpotIndicator: (bar, indexes) => [
                  for (final _ in indexes)
                    TouchedSpotIndicatorData(
                      FlLine(color: dl.accent.withValues(alpha: 0.35), strokeWidth: 1.5, dashArray: const [4, 4]),
                      FlDotData(
                        getDotPainter: (spot, percent, bar, index) => FlDotCirclePainter(
                          radius: 5,
                          color: dl.accent,
                          strokeWidth: 2.5,
                          strokeColor: dl.isDark ? const Color(0xFF1C1C1E) : const Color(0xFFFFFFFF),
                        ),
                      ),
                    ),
                ],
                touchTooltipData: LineTouchTooltipData(
                  getTooltipColor: (_) => dl.isDark ? const Color(0xF02C2C2E) : const Color(0xF2FFFFFF),
                  tooltipBorderRadius: BorderRadius.circular(Radii.sm),
                  tooltipBorder: BorderSide(color: dl.glassBorder),
                  fitInsideHorizontally: true,
                  fitInsideVertically: true,
                  maxContentWidth: 160,
                  getTooltipItems: (spots) => [
                    for (final s in spots)
                      LineTooltipItem(
                        '${_label(points[s.x.toInt()])}\n${(points[s.x.toInt()].rate! * 100).round()}% · '
                        '${points[s.x.toInt()].completed}/${points[s.x.toInt()].scheduled}',
                        AppText.caption.copyWith(color: dl.textPrimary, fontWeight: FontWeight.w600),
                      ),
                  ],
                ),
              ),
              lineBarsData: [
                LineChartBarData(
                  spots: [
                    for (var i = 0; i < points.length; i++)
                      points[i].rate == null ? FlSpot.nullSpot : FlSpot(i.toDouble(), points[i].rate! * t),
                  ],
                  isCurved: true,
                  preventCurveOverShooting: true,
                  curveSmoothness: 0.28,
                  barWidth: 3,
                  isStrokeCapRound: true,
                  gradient: LinearGradient(colors: [dl.accentSecondary, dl.accent]),
                  dotData: FlDotData(show: points.length <= 14),
                  belowBarData: BarAreaData(
                    show: true,
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [dl.accent.withValues(alpha: 0.28), dl.accent.withValues(alpha: 0.0)],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Horizontal rounded rate bar (0–1) that animates its fill.
class RateBar extends StatelessWidget {
  const RateBar({super.key, required this.value, this.color, this.height = 8});

  /// Null shows an empty track.
  final double? value;
  final Color? color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final c = color ?? dl.accent;
    final motion = Motion.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(Radii.pill),
      child: Container(
        height: height,
        color: dl.isDark ? const Color(0x1AFFFFFF) : const Color(0x121C1C1E),
        alignment: Alignment.centerLeft,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: motion.reduced ? (value ?? 0) : 0, end: (value ?? 0).clamp(0.0, 1.0)),
          duration: motion.emphasized,
          curve: Motion.emphasizedCurve,
          builder: (context, v, _) => FractionallySizedBox(
            widthFactor: v,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(Radii.pill),
                gradient: LinearGradient(colors: [c.withValues(alpha: 0.75), c]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
