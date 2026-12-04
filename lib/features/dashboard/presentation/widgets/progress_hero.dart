import 'package:daylight/core/domain/daily_progress.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../application/dashboard_logic.dart';
import '../dashboard_actions.dart';
import 'dashboard_common.dart';

/// Greeting, date and the day's motivational line.
class DashboardHeader extends StatelessWidget {
  const DashboardHeader({super.key, required this.greeting, required this.date, required this.motivation});

  final String greeting;
  final String date;
  final String motivation;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.xs, Space.sm, Space.xs, Space.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(date.toUpperCase(), style: AppText.overline.copyWith(color: dl.accent)),
          const SizedBox(height: Space.xs + 2),
          Semantics(
            header: true,
            child: Text(greeting, style: AppText.display.copyWith(color: dl.textPrimary)),
          ),
          const SizedBox(height: Space.md),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(Icons.format_quote_rounded, size: 18, color: dl.textTertiary),
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: Text(
                  motivation,
                  key: const ValueKey('daily-motivation'),
                  style: AppText.body.copyWith(color: dl.textSecondary, height: 1.4),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The hero card: animated progress ring with today's real percentage,
/// completed / remaining counts and the perfect-day streak.
class ProgressHero extends ConsumerWidget {
  const ProgressHero({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(dailyProgressProvider);
    return progress.when(
      skipLoadingOnReload: true,
      data: (p) => _HeroCard(progress: p),
      loading: () => const _HeroCard(progress: null),
      error: (_, _) => SectionError(
        message: 'We couldn\'t load today\'s progress.',
        onRetry: () {
          ref.invalidate(todayHabitStatusProvider);
          ref.invalidate(todayTasksProvider);
          ref.invalidate(todayRoutineStatusProvider);
        },
      ),
    );
  }
}

class _HeroCard extends ConsumerWidget {
  const _HeroCard({required this.progress});

  /// Null while loading.
  final DailyProgress? progress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dl = context.dl;
    final p = progress;
    final streak = ref.watch(perfectDayStreakProvider).value;

    return GlassCard(
      key: const ValueKey('progress-hero'),
      blur: true,
      radius: Radii.xl,
      elevation: 1.4,
      padding: const EdgeInsets.all(Space.xl),
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Shrink the ring on narrow phones so the stats column keeps room.
          final ringSize = (constraints.maxWidth * 0.42).clamp(96.0, 128.0);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  ProgressRing(
                    value: p?.fraction ?? 0,
                    size: ringSize,
                    strokeWidth: ringSize >= 120 ? 12 : 10,
                    semanticLabel: p == null
                        ? 'Today\'s progress, loading'
                        : 'Today\'s progress: ${p.percent} percent, ${p.completed} of ${p.total} done',
                    child: Padding(
                      padding: const EdgeInsets.all(Space.md),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: p == null
                            // Static placeholder (no endless spinner) while the day loads.
                            ? Text('–', style: AppText.display.copyWith(color: dl.textTertiary, fontSize: 30))
                            : Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  AnimatedCount(
                                    key: const ValueKey('progress-percent'),
                                    value: p.percent,
                                    format: (v) => '$v%',
                                    style: AppText.display.copyWith(color: dl.textPrimary, fontSize: 30),
                                  ),
                                  Text('today', style: AppText.caption.copyWith(color: dl.textSecondary)),
                                ],
                              ),
                      ),
                    ),
                  ),
                  const SizedBox(width: Space.lg),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p == null ? 'Loading your day' : DashboardText.progressHeadline(p),
                          style: AppText.headline.copyWith(color: dl.textPrimary),
                        ),
                        const SizedBox(height: Space.md),
                        _StatLine(
                          key: const ValueKey('stat-completed'),
                          color: dl.success,
                          label: 'Completed',
                          value: p?.completed,
                        ),
                        const SizedBox(height: Space.xs + 2),
                        _StatLine(
                          key: const ValueKey('stat-remaining'),
                          color: dl.accent,
                          label: 'Remaining',
                          value: p?.remaining,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              // The streak only appears once it is known — never a placeholder 0.
              if (streak != null) ...[
                const SizedBox(height: Space.lg),
                _StreakFooter(current: streak.current, longest: streak.longest),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// Perfect-day streak row at the foot of the hero; tap for the explanation.
class _StreakFooter extends StatelessWidget {
  const _StreakFooter({required this.current, required this.longest});

  final int current;
  final int longest;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return PressableScale(
      key: const ValueKey('streak-chip'),
      semanticLabel: 'Perfect-day streak: ${current == 1 ? '1 day' : '$current days'}. Tap for details.',
      haptic: PressHaptic.none, // showStreakInfoSheet plays the haptic.
      onTap: () => showStreakInfoSheet(context, current: current, longest: longest),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.sm),
        decoration: BoxDecoration(
          color: dl.textTertiary.withValues(alpha: dl.isDark ? 0.10 : 0.07),
          borderRadius: BorderRadius.circular(Radii.pill),
        ),
        child: Row(
          children: [
            StreakBadge(count: current),
            const SizedBox(width: Space.sm),
            Expanded(
              child: Text(
                'Perfect-day streak',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.caption.copyWith(color: dl.textSecondary),
              ),
            ),
            Icon(Icons.info_outline_rounded, size: 16, color: dl.textTertiary),
          ],
        ),
      ),
    );
  }
}

class _StatLine extends StatelessWidget {
  const _StatLine({super.key, required this.color, required this.label, required this.value});

  final Color color;
  final String label;
  final int? value;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return Semantics(
      label: '$label: ${value ?? 'loading'}',
      excludeSemantics: true,
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: Space.sm),
          Expanded(child: Text(label, style: AppText.body.copyWith(color: dl.textSecondary))),
          if (value == null)
            Text('–', style: AppText.numeric.copyWith(color: dl.textTertiary))
          else
            AnimatedCount(
              value: value!,
              style: AppText.numeric.copyWith(color: dl.textPrimary, fontSize: 16),
            ),
        ],
      ),
    );
  }
}

/// One caption under the hero summarising what's left, from real counts.
class ProgressCaption extends ConsumerWidget {
  const ProgressCaption({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(dailyProgressProvider).value;
    if (p == null) return const SizedBox.shrink();
    final dl = context.dl;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.xs, Space.md, Space.xs, 0),
      child: AnimatedSwitcher(
        duration: Motion.of(context).medium,
        child: Text(
          DashboardText.progressCaption(p),
          key: ValueKey(DashboardText.progressCaption(p)),
          style: AppText.caption.copyWith(color: dl.textSecondary),
        ),
      ),
    );
  }
}
