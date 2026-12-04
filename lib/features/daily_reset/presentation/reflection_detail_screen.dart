import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/utilities/formatting.dart';
import '../../../core/widgets/widgets.dart';
import '../../../shared/providers.dart';
import '../application/daily_reset_controller.dart';
import 'widgets/reset_widgets.dart';

/// Read view of one past reflection with its snapshot stats.
class ReflectionDetailScreen extends ConsumerWidget {
  const ReflectionDetailScreen({super.key, required this.date});

  /// Local date, `yyyy-MM-dd`.
  final String date;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final parsed = LocalDate.tryParse(date);
    final today = ref.watch(todayProvider);
    final reset = ref.watch(reflectionForDateProvider(date));
    final title = parsed == null ? 'Reflection' : formatRelativeDate(parsed, today);
    final value = reset.value;

    return DaylightPage(
      title: title,
      subtitle: parsed == null || formatRelativeDate(parsed, today) == formatLongDate(parsed, relativeTo: today)
          ? null
          : formatLongDate(parsed, relativeTo: today),
      actions: [
        if (value != null && parsed == today) ...[
          DaylightIconButton(
            icon: Icons.edit_rounded,
            tooltip: 'Edit today’s reflection',
            onPressed: () => context.push(Routes.dailyReset),
          ),
          const SizedBox(width: Space.sm),
        ],
        if (value != null)
          DaylightIconButton(
            icon: Icons.delete_rounded,
            tooltip: 'Delete reflection',
            onPressed: () => _delete(context, ref, value),
          ),
      ],
      body: switch (reset) {
        AsyncData(:final value) when value == null => ListView(
            padding: const EdgeInsets.fromLTRB(Space.screen, Space.xxxl, Space.screen, Space.xxxl),
            children: [
              EmptyState(
                icon: Icons.nights_stay_rounded,
                title: 'No reflection for this day',
                message: 'This day hasn’t been reviewed, or its reflection was deleted.',
                actionLabel: 'See all reflections',
                onAction: () => context.pushReplacement(Routes.reflectionHistory),
              ),
            ],
          ),
        AsyncData(:final value) => _DetailBody(reset: value!),
        AsyncError() => const Center(
            child: EmptyState(
              icon: Icons.cloud_off_rounded,
              title: 'Couldn’t load this reflection',
              message: 'Something went wrong reading it. Please try again in a moment.',
            ),
          ),
        _ => const Center(child: CircularProgressIndicator.adaptive()),
      },
    );
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, DailyReset reset) async {
    final ok = await confirm(
      context,
      title: 'Delete this reflection?',
      message: 'Your answers and the summary for this day will be removed. '
          'Your habits, routines and tasks are not affected.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    try {
      await ref.read(dailyResetRepositoryProvider).delete(reset.localDate);
      Haptics.medium();
      if (!context.mounted) return;
      AppSnack.show(context, 'Reflection deleted');
      final router = GoRouter.of(context);
      if (router.canPop()) {
        router.pop();
      } else {
        router.go(Routes.reflectionHistory);
      }
    } on AppException catch (e) {
      if (context.mounted) AppSnack.error(context, e.userMessage);
    } catch (_) {
      if (context.mounted) AppSnack.error(context, 'Couldn’t delete the reflection. Please try again.');
    }
  }
}

class _DetailBody extends StatelessWidget {
  const _DetailBody({required this.reset});

  final DailyReset reset;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final empty = reset.habitsScheduled + reset.routinesScheduled + reset.tasksTotal == 0;
    final local = reset.completedAt.toLocal();
    final reviewedAt = Formatting.minutesTo12h(local.hour * 60 + local.minute);
    final missed = reset.tasksMissed;
    return ListView(
      padding: EdgeInsets.fromLTRB(
          Space.screen, Space.md, Space.screen, Space.xxxl + MediaQuery.paddingOf(context).bottom),
      children: [
        GlassCard(
          blur: true,
          padding: const EdgeInsets.all(Space.xl),
          child: Row(
            children: [
              ResetRing(percent: reset.completionPercent, empty: empty, size: 112),
              const SizedBox(width: Space.xl),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('DAY REVIEWED', style: AppText.overline.copyWith(color: dl.accent)),
                    const SizedBox(height: Space.xs),
                    Text('at $reviewedAt', style: AppText.headline.copyWith(color: dl.textPrimary)),
                    const SizedBox(height: Space.sm),
                    Text(
                      empty
                          ? 'Nothing was planned this day.'
                          : missed == 0
                              ? 'No tasks were left open.'
                              : '${Formatting.plural(missed, 'task')} left open.',
                      style: AppText.caption.copyWith(color: dl.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.md),
        ResetStatsRow.fromReset(reset),
        const SectionHeader(title: 'Reflection'),
        for (final q in ReflectionQuestion.values)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.sm),
            child: ReflectionAnswerCard(question: q, answer: q.answerIn(reset.answers)),
          ),
        const SizedBox(height: Space.lg),
        const PrivacyNote(),
      ],
    );
  }
}
