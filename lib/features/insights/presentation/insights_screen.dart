import 'dart:math' as math;

import 'package:daylight/app/routes.dart';
import 'package:daylight/core/services/entitlement_providers.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../application/insights_controller.dart';
import 'widgets/free_sections.dart';
import 'widgets/plus_sections.dart';

/// Insights tab (spec §10): free 7-day basics plus Daylight Plus history,
/// comparisons, trends and export. Everything comes from stored data.
class InsightsScreen extends ConsumerWidget {
  const InsightsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final premium = ref.watch(premiumProvider);
    final data = ref.watch(insightsViewProvider);
    final navSpace = math.max(MediaQuery.paddingOf(context).bottom, GlassNavBar.occupiedHeight(context));

    final List<Widget> content;
    final view = data.value;
    if (data.hasError && view == null) {
      content = [_ErrorCard(onRetry: () => ref.read(insightsControllerProvider).retry())];
    } else if (view == null) {
      content = const [_LoadingSkeleton()];
    } else if (!view.hasAnything) {
      content = [
        Padding(
          padding: const EdgeInsets.only(top: Space.xxl),
          child: EmptyState(
            icon: Icons.insights_rounded,
            title: 'Your insights start here',
            message: 'Create a habit or a routine and check in for a few days. Daylight turns your real '
                'progress into charts, streaks and trends — nothing is made up.',
            actionLabel: 'Create a habit',
            onAction: () {
              Haptics.light();
              context.push(Routes.habitNew);
            },
          ),
        ),
      ];
    } else {
      content = [
        if (!view.hasEnoughHistory) _WarmingUpCard(historyDays: view.historyDays),
        WeekOverviewCard(view: view),
        StreaksCard(view: view),
        HabitConsistencyCard(view: view),
        RoutineCompletionCard(view: view),
        BestWeekdayCard(view: view),
        DailyResetSummaryCard(view: view),
        PlusSections(view: view, premium: premium),
      ];
    }

    final motion = Motion.of(context);
    return Scaffold(
      backgroundColor: const Color(0x00000000),
      body: CustomScrollView(
        key: const ValueKey('insights-scroll'),
        slivers: [
          SliverSafeArea(
            bottom: false,
            sliver: SliverPadding(
              padding: EdgeInsets.fromLTRB(Space.screen, Space.lg, Space.screen, navSpace + Space.xxl),
              sliver: SliverList.list(
                children: [
                  _Header(premium: premium),
                  for (final (i, w) in content.indexed)
                    _FadeUp(
                      delay: motion.reduced ? Duration.zero : Duration(milliseconds: 40 * math.min(i, 6)),
                      child: Padding(padding: const EdgeInsets.only(bottom: Space.md), child: w),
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

class _Header extends StatelessWidget {
  const _Header({required this.premium});

  final bool premium;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.lg),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(header: true, child: Text('Insights', style: AppText.display)),
                const SizedBox(height: 2),
                Text(
                  premium ? 'Your progress, from your real history' : 'Your last 7 days at a glance',
                  style: AppText.body.copyWith(color: dl.textSecondary),
                ),
              ],
            ),
          ),
          if (premium) const PremiumBadge(),
        ],
      ),
    );
  }
}

/// Gentle entrance: fade + small rise, collapsed under reduced motion.
class _FadeUp extends StatelessWidget {
  const _FadeUp({required this.child, required this.delay});

  final Widget child;
  final Duration delay;

  @override
  Widget build(BuildContext context) {
    final motion = Motion.of(context);
    if (motion.reduced) return child;
    final total = motion.slow + delay;
    final start = total.inMicroseconds == 0 ? 0.0 : delay.inMicroseconds / total.inMicroseconds;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: total,
      curve: Interval(start, 1, curve: Motion.standard),
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(offset: Offset(0, (1 - t) * 12), child: child),
      ),
      child: child,
    );
  }
}

class _WarmingUpCard extends StatelessWidget {
  const _WarmingUpCard({required this.historyDays});

  final int historyDays;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final day = historyDays < 1 ? 1 : historyDays;
    return GlassCard(
      key: const ValueKey('insights-warming-up'),
      blur: true,
      tint: dl.accent,
      child: Row(
        children: [
          Icon(Icons.wb_sunny_rounded, color: dl.accent, size: 28),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Your insights are warming up', style: AppText.bodyStrong),
                const SizedBox(height: 2),
                Text(
                  'This is day $day of your history. Patterns become meaningful after about three days — '
                  'until then we only show what has really happened.',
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

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      child: Column(
        children: [
          Icon(Icons.cloud_off_rounded, color: context.dl.warning, size: 32),
          const SizedBox(height: Space.md),
          Text('We couldn\'t load your insights', style: AppText.headline, textAlign: TextAlign.center),
          const SizedBox(height: Space.xs),
          Text(
            'Your data is safe on this device. Please try again.',
            style: AppText.caption.copyWith(color: context.dl.textSecondary),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: Space.lg),
          DaylightButton.secondary(
            label: 'Try again',
            icon: Icons.refresh_rounded,
            onPressed: () {
              Haptics.light();
              onRetry();
            },
          ),
        ],
      ),
    );
  }
}

class _LoadingSkeleton extends StatelessWidget {
  const _LoadingSkeleton();

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final shade = dl.isDark ? const Color(0x14FFFFFF) : const Color(0x0F1C1C1E);
    Widget block(double h, double w) => FractionallySizedBox(
          widthFactor: w,
          alignment: Alignment.centerLeft,
          child: Container(
            height: h,
            decoration: BoxDecoration(color: shade, borderRadius: BorderRadius.circular(Radii.sm)),
          ),
        );
    return Semantics(
      label: 'Loading insights',
      child: Column(
        children: [
          for (final h in const [210.0, 110.0, 160.0])
            Padding(
              padding: const EdgeInsets.only(bottom: Space.md),
              child: GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    block(16, 0.4),
                    const SizedBox(height: Space.md),
                    block(h - 60, 1),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
