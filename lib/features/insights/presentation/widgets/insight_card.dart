import 'package:daylight/core/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// "How it's calculated" copy for every metric on the insights screen.
enum MetricInfo {
  weeklyActivity(
    'Weekly activity',
    'Each bar is one of the last seven days. The filled part shows the habits you completed that day; '
        'the faint track behind it shows how many were due.\n\n'
        'Habits with a "times per week" goal count on the days you actually did them. '
        'Today\'s bar fills in as you go.',
  ),
  streaks(
    'Streaks',
    'Current streak is the longest run that is still alive among your habits: consecutive scheduled days '
        '(or weeks, for "times per week" habits) you completed, up to today.\n\n'
        'Rest days don\'t break a streak, and today never breaks it while it\'s still pending. '
        'Longest streak is the best run any habit has ever reached.',
  ),
  consistency(
    'Habit consistency',
    'Completed occurrences divided by scheduled occurrences over the window.\n\n'
        'Today only counts once it\'s done, so an unfinished day never lowers your score. '
        'Days before a habit existed and after it was archived are left out.',
  ),
  routines(
    'Routine completion',
    'Days you finished a routine divided by the days it was scheduled. A run counts once every step '
        'is done (or you mark it complete).\n\n'
        'Flexible routines only count on days you did them, and today counts once finished.',
  ),
  weekday(
    'Most consistent weekday',
    'For each weekday we add up the habits that were scheduled and how many you completed, then pick the '
        'day with the highest completion rate.\n\n'
        'A weekday needs at least two scheduled habits before it can win, so a single lucky day '
        'doesn\'t skew the result.',
  ),
  dailyReset(
    'Daily Reset',
    'The number of evenings you completed a Daily Reset since Monday, and the average day completion '
        'you recorded in them.\n\n'
        'Each reset stores a snapshot of that day, so later edits to habits don\'t rewrite your history.',
  ),
  trendChart(
    'Completion trend',
    'Your completion rate over time. For 30 days each point is a day; for 90 days each point is a week; '
        'for a year each point is about a month.\n\n'
        'Days where nothing was scheduled are skipped rather than counted as zero.',
  ),
  comparison(
    'Habit comparison',
    'Every habit\'s completion rate over the selected window, side by side. Sort by rate, by current '
        'streak or by name.\n\n'
        'Habits with nothing scheduled in the window show a dash instead of a number.',
  ),
  bestHabits(
    'Best-performing habits',
    'Your top habits by completion rate in the selected window (ties go to the habit you completed more '
        'often).\n\n'
        'A habit needs at least three scheduled occurrences in the window to be ranked.',
  ),
  weekdayChart(
    'Weekday consistency',
    'Completion rate for each day of the week across the selected window. "Times per week" habits are '
        'flexible, so they\'re left out of this view.',
  ),
  trends(
    'Trends',
    'Compares your completion rate in the selected window with the window of the same length right '
        'before it. The difference is shown in percentage points.\n\n'
        'Both windows need at least three scheduled occurrences before we compare them.',
  );

  const MetricInfo(this.title, this.body);

  final String title;
  final String body;
}

/// Opens the explanation sheet for [info].
Future<void> showMetricInfo(BuildContext context, MetricInfo info) {
  Haptics.selection();
  return showGlassSheet<void>(
    context,
    title: info.title,
    builder: (context) => SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.only(bottom: Space.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'How it\'s calculated',
              style: AppText.overline.copyWith(color: context.dl.textTertiary),
            ),
            const SizedBox(height: Space.sm),
            Text(info.body, style: AppText.body.copyWith(color: context.dl.textSecondary)),
            const SizedBox(height: Space.xl),
            DaylightButton.secondary(label: 'Got it', onPressed: () => Navigator.of(context).pop()),
          ],
        ),
      ),
    ),
  );
}

/// Small circular "i" button that opens a metric's explanation.
class InfoButton extends StatelessWidget {
  const InfoButton({super.key, required this.info});

  final MetricInfo info;

  @override
  Widget build(BuildContext context) {
    return DaylightIconButton(
      key: ValueKey('info-${info.name}'),
      icon: Icons.info_outline_rounded,
      size: 34,
      tooltip: 'How ${info.title.toLowerCase()} is calculated',
      onPressed: () => showMetricInfo(context, info),
    );
  }
}

/// Glass card with a title row (title, optional subtitle, info button).
class InsightCard extends StatelessWidget {
  const InsightCard({
    super.key,
    required this.title,
    required this.child,
    this.subtitle,
    this.info,
    this.trailing,
    this.blur = false,
  });

  final String title;
  final String? subtitle;
  final MetricInfo? info;
  final Widget? trailing;
  final Widget child;
  final bool blur;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return GlassCard(
      blur: blur,
      padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.md, Space.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(header: true, child: Text(title, style: AppText.headline)),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(subtitle!, style: AppText.caption.copyWith(color: dl.textSecondary)),
                    ],
                  ],
                ),
              ),
              ?trailing,
              if (info != null) ...[
                const SizedBox(width: Space.xs),
                InfoButton(info: info!),
              ],
            ],
          ),
          const SizedBox(height: Space.md),
          Padding(padding: const EdgeInsets.only(right: Space.xs), child: child),
        ],
      ),
    );
  }
}

/// Compact in-card message for metrics without enough data yet.
class NotEnoughData extends StatelessWidget {
  const NotEnoughData({super.key, required this.message, this.icon = Icons.hourglass_empty_rounded});

  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.md),
      decoration: BoxDecoration(
        color: dl.accentSoft.withValues(alpha: dl.isDark ? 0.18 : 0.35),
        borderRadius: BorderRadius.circular(Radii.md),
      ),
      child: Row(
        children: [
          Icon(icon, size: 20, color: dl.accent),
          const SizedBox(width: Space.md),
          Expanded(child: Text(message, style: AppText.caption.copyWith(color: dl.textSecondary))),
        ],
      ),
    );
  }
}

/// A big number with a caption, used in stat rows.
class StatFigure extends StatelessWidget {
  const StatFigure({
    super.key,
    required this.value,
    required this.label,
    this.suffix,
    this.semanticsLabel,
  });

  /// Null renders a dash (no data).
  final int? value;
  final String? suffix;
  final String label;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final style = AppText.display.copyWith(color: dl.textPrimary);
    return Semantics(
      label: semanticsLabel ?? (value == null ? '$label: no data yet' : '$label: $value${suffix ?? ''}'),
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              if (value == null)
                Text('–', style: style.copyWith(color: dl.textTertiary))
              else
                AnimatedCount(value: value!, style: style),
              if (suffix != null && value != null)
                Padding(
                  padding: const EdgeInsets.only(left: 3),
                  child: Text(suffix!, style: AppText.bodyStrong.copyWith(color: dl.textSecondary)),
                ),
            ],
          ),
          const SizedBox(height: 2),
          Text(label, style: AppText.caption.copyWith(color: dl.textSecondary)),
        ],
      ),
    );
  }
}
