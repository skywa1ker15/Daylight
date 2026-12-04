import 'package:daylight/app/routes.dart';
import 'package:daylight/core/domain/limit_policy.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Explains the free active-habit limit and offers Daylight Plus.
Future<void> showHabitLimitSheet(BuildContext context, {required String message, int? limit}) async {
  Haptics.warning();
  final upgrade = await showGlassSheet<bool>(
    context,
    title: 'Habit limit reached',
    builder: (sheetContext) => _HabitLimitSheet(message: message, limit: limit ?? LimitPolicy.freeActiveHabits),
  );
  if (upgrade == true && context.mounted) {
    await context.push(Routes.premium);
  }
}

class _HabitLimitSheet extends StatelessWidget {
  const _HabitLimitSheet({required this.message, required this.limit});

  final String message;
  final int limit;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return Column(
      key: const ValueKey('habit-limit-sheet'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: PremiumBadge.gradient,
              ),
              child: const Icon(Icons.auto_awesome_rounded, color: Color(0xFFFFFFFF)),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Text(
                '$limit active habits on the free plan',
                style: AppText.headline.copyWith(color: dl.textPrimary),
              ),
            ),
          ],
        ),
        const SizedBox(height: Space.lg),
        Text(message, style: AppText.body.copyWith(color: dl.textSecondary)),
        const SizedBox(height: Space.sm),
        Text(
          'Your existing habits and their history always stay safe.',
          style: AppText.caption.copyWith(color: dl.textTertiary),
        ),
        const SizedBox(height: Space.xl),
        DaylightButton(
          label: 'See Daylight Plus',
          icon: Icons.auto_awesome_rounded,
          onPressed: () => Navigator.of(context).pop(true),
        ),
        const SizedBox(height: Space.sm),
        DaylightButton.secondary(label: 'Not now', onPressed: () => Navigator.of(context).pop(false)),
      ],
    );
  }
}
