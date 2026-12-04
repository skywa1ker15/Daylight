import 'package:daylight/app/routes.dart';
import 'package:daylight/core/utilities/formatting.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../application/dashboard_controller.dart';
import 'dashboard_common.dart';

/// Entry to the evening Daily Reset. Emphasised after the user's evening
/// time; shows "Reviewed" once today's reset has been saved.
class DailyResetCard extends ConsumerWidget {
  const DailyResetCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dl = context.dl;
    final reset = ref.watch(todayDailyResetProvider);
    final evening = ref.watch(dashboardEveningProvider);
    final eveningMinutes = ref.watch(profileProvider.select((p) => p.value?.eveningMinutes ?? 1260));
    final today = ref.watch(todayProvider);

    return reset.when(
      skipLoadingOnReload: true,
      loading: () => const SectionLoading(rows: 1),
      error: (_, _) => SectionError(
        message: 'We couldn\'t load your Daily Reset.',
        onRetry: () => ref.invalidate(todayDailyResetProvider),
      ),
      data: (r) {
        if (r != null) {
          return GlassCard(
            key: const ValueKey('daily-reset-reviewed'),
            onTap: () => context.push(Routes.reflectionDetail(today.toIsoString())),
            child: Row(
              children: [
                TileIcon(icon: Icons.nights_stay_rounded, color: dl.success, size: 44),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Daily Reset', style: AppText.bodyStrong.copyWith(color: dl.textPrimary)),
                      const SizedBox(height: Space.xxs),
                      Text(
                        'You closed the day at ${r.completionPercent}%. Tap to read your reflection.',
                        style: AppText.caption.copyWith(color: dl.textSecondary),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: Space.sm),
                StatusPill(label: 'Reviewed', color: dl.success, icon: Icons.check_rounded),
              ],
            ),
          );
        }
        return GlassCard(
          key: ValueKey(evening ? 'daily-reset-evening' : 'daily-reset-pending'),
          onTap: () => context.push(Routes.dailyReset),
          tint: evening ? dl.accent : null,
          borderColor: evening ? dl.accent.withValues(alpha: 0.45) : null,
          elevation: evening ? 1.3 : 1,
          child: Row(
            children: [
              TileIcon(icon: Icons.nights_stay_rounded, size: 44),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Daily Reset', style: AppText.bodyStrong.copyWith(color: dl.textPrimary)),
                    const SizedBox(height: Space.xxs),
                    Text(
                      evening
                          ? 'Your evening check-in is ready. Two calm minutes to close the day.'
                          : 'Reflect and plan tomorrow from ${Formatting.minutesTo12h(eveningMinutes)}.',
                      style: AppText.caption.copyWith(color: dl.textSecondary),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Space.sm),
              if (evening)
                DaylightButton(
                  label: 'Begin',
                  expand: false,
                  size: DaylightButtonSize.compact,
                  onPressed: () => context.push(Routes.dailyReset),
                )
              else
                Icon(Icons.chevron_right_rounded, color: dl.textTertiary),
            ],
          ),
        );
      },
    );
  }
}
