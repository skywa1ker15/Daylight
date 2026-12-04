import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/utilities/formatting.dart';
import '../../../core/widgets/widgets.dart';
import '../../../shared/providers.dart';
import '../application/daily_reset_controller.dart';
import 'widgets/reset_widgets.dart';

/// Past Daily Resets, newest first.
class ReflectionHistoryScreen extends ConsumerWidget {
  const ReflectionHistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(dailyResetHistoryProvider);
    final today = ref.watch(todayProvider);
    return DaylightPage(
      title: 'Reflections',
      subtitle: 'Your reviewed days, in your own words.',
      body: switch (history) {
        AsyncData(:final value) when value.isEmpty => ListView(
            padding: EdgeInsets.fromLTRB(
                Space.screen, Space.xxxl, Space.screen, Space.xxxl + MediaQuery.paddingOf(context).bottom),
            children: [
              EmptyState(
                icon: Icons.nights_stay_rounded,
                title: 'No reflections yet',
                message: 'Each evening, a Daily Reset helps you look back on your day and set up tomorrow. '
                    'Your reviewed days will gather here.',
                actionLabel: 'Start today’s reset',
                onAction: () => context.push(Routes.dailyReset),
              ),
            ],
          ),
        AsyncData(:final value) => _HistoryList(resets: value, today: today),
        AsyncError() => const Center(
            child: EmptyState(
              icon: Icons.cloud_off_rounded,
              title: 'Couldn’t load reflections',
              message: 'Something went wrong reading your history. Please try again in a moment.',
            ),
          ),
        _ => const Center(child: CircularProgressIndicator.adaptive()),
      },
    );
  }
}

class _HistoryList extends StatelessWidget {
  const _HistoryList({required this.resets, required this.today});

  final List<DailyReset> resets;
  final LocalDate today;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final reviewedToday = resets.any((r) => r.localDate == today);
    return ListView.builder(
      padding: EdgeInsets.fromLTRB(
          Space.screen, Space.sm, Space.screen, Space.xxxl + MediaQuery.paddingOf(context).bottom),
      itemCount: resets.length + 1,
      itemBuilder: (context, i) {
        if (i == 0) {
          return Padding(
            padding: const EdgeInsets.only(bottom: Space.md),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${Formatting.plural(resets.length, 'day')} reviewed',
                    style: AppText.label.copyWith(color: dl.textSecondary),
                  ),
                ),
                if (!reviewedToday)
                  DaylightButton.ghost(
                    label: 'Review today',
                    icon: Icons.nights_stay_rounded,
                    size: DaylightButtonSize.compact,
                    onPressed: () => context.push(Routes.dailyReset),
                  ),
              ],
            ),
          );
        }
        final r = resets[i - 1];
        return Padding(
          padding: const EdgeInsets.only(bottom: Space.sm),
          child: _HistoryTile(reset: r, today: today),
        );
      },
    );
  }
}

class _HistoryTile extends StatelessWidget {
  const _HistoryTile({required this.reset, required this.today});

  final DailyReset reset;
  final LocalDate today;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final a = reset.answers;
    final preview = a.wentWell ?? a.improve ?? a.priorityTomorrow;
    final empty = reset.habitsScheduled + reset.routinesScheduled + reset.tasksTotal == 0;
    final date = formatRelativeDate(reset.localDate, today);
    return GlassCard(
      onTap: () => context.push(Routes.reflectionDetail(reset.localDate.toIsoString())),
      semanticLabel: 'Reflection for $date, ${empty ? 'nothing planned' : '${reset.completionPercent} percent complete'}',
      padding: const EdgeInsets.all(Space.md),
      child: Row(
        children: [
          ResetRing(percent: reset.completionPercent, empty: empty, size: 52),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(date, style: AppText.bodyStrong.copyWith(color: dl.textPrimary)),
                const SizedBox(height: 2),
                Text(
                  preview?.trim() ?? 'No written reflection',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: preview == null
                      ? AppText.caption.copyWith(color: dl.textTertiary, fontStyle: FontStyle.italic)
                      : AppText.caption.copyWith(color: dl.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(width: Space.sm),
          Icon(Icons.chevron_right_rounded, color: dl.textTertiary),
        ],
      ),
    );
  }
}
