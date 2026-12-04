import 'package:daylight/app/routes.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../dashboard_actions.dart';

/// Empty state for a brand-new day with nothing planned yet: a warm
/// welcome and three clear first steps.
class WelcomeCard extends ConsumerWidget {
  const WelcomeCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dl = context.dl;
    return GlassCard(
      key: const ValueKey('dashboard-welcome'),
      blur: true,
      radius: Radii.xl,
      elevation: 1.4,
      padding: const EdgeInsets.fromLTRB(Space.xl, Space.xxl, Space.xl, Space.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: GlassStyle.fill(dl, strong: true, tint: dl.accent),
                border: GlassStyle.border(dl),
                boxShadow: [BoxShadow(color: dl.accent.withValues(alpha: 0.22), blurRadius: 30, spreadRadius: -4)],
              ),
              child: Icon(Icons.wb_sunny_rounded, size: 32, color: dl.accent),
            ),
          ),
          const SizedBox(height: Space.lg),
          Text(
            'Let\'s shape your day',
            textAlign: TextAlign.center,
            style: AppText.title.copyWith(color: dl.textPrimary),
          ),
          const SizedBox(height: Space.sm),
          Text(
            'Start small. One habit, one routine or a single task is all it takes to begin.',
            textAlign: TextAlign.center,
            style: AppText.body.copyWith(color: dl.textSecondary),
          ),
          const SizedBox(height: Space.xxl),
          _Step(
            number: 1,
            icon: Icons.task_alt_rounded,
            title: 'Build a habit',
            message: 'Something small you want to repeat.',
            onTap: () => openNewHabit(context, ref),
          ),
          const SizedBox(height: Space.sm),
          _Step(
            number: 2,
            icon: Icons.event_repeat_rounded,
            title: 'Choose a routine',
            message: 'Start from a morning, evening or study template.',
            onTap: () => context.go(Routes.routines),
          ),
          const SizedBox(height: Space.sm),
          _Step(
            number: 3,
            icon: Icons.playlist_add_rounded,
            title: 'Plan today',
            message: 'Add a task you want to finish today.',
            onTap: () => showQuickAddSheet(context, ref, showShortcuts: false),
          ),
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({
    required this.number,
    required this.icon,
    required this.title,
    required this.message,
    required this.onTap,
  });

  final int number;
  final IconData icon;
  final String title;
  final String message;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return GlassCard(
      onTap: onTap,
      elevation: 0,
      padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.md),
      semanticLabel: 'Step $number: $title. $message',
      child: Row(
        children: [
          TileIcon(icon: icon, size: 40),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppText.bodyStrong.copyWith(color: dl.textPrimary)),
                const SizedBox(height: Space.xxs),
                Text(message, style: AppText.caption.copyWith(color: dl.textSecondary)),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: dl.textTertiary),
        ],
      ),
    );
  }
}
