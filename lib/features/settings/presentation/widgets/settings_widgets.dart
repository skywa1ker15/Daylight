import 'dart:math' as math;

import 'package:daylight/app/routes.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Explains a Daylight Plus limit and offers the paywall.
Future<void> showUpgradePrompt(BuildContext context, String message, {String title = 'Daylight Plus'}) async {
  final go = await confirm(
    context,
    title: title,
    message: message,
    confirmLabel: 'See Daylight Plus',
    cancelLabel: 'Not now',
    icon: Icons.workspace_premium_rounded,
  );
  if (go && context.mounted) context.push(Routes.premium);
}

/// Bottom padding for scrolling screens: clears the floating nav bar (tab
/// screens) or the system inset (pushed screens).
double settingsBottomPadding(BuildContext context, {bool tab = false}) {
  final inset = MediaQuery.paddingOf(context).bottom;
  final base = tab ? math.max(inset, GlassNavBar.occupiedHeight(context)) : inset;
  return base + Space.xxl;
}

/// Inline error with a retry action, for async sections.
class SettingsErrorCard extends StatelessWidget {
  const SettingsErrorCard({super.key, required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return GlassCard(
      child: Row(
        children: [
          Icon(Icons.error_outline_rounded, color: dl.danger),
          const SizedBox(width: Space.md),
          Expanded(child: Text(message, style: AppText.body.copyWith(color: dl.textSecondary))),
          DaylightButton.ghost(label: 'Retry', onPressed: onRetry, size: DaylightButtonSize.compact),
        ],
      ),
    );
  }
}

/// A short glass loading placeholder for list groups.
class SettingsLoadingCard extends StatelessWidget {
  const SettingsLoadingCard({super.key, this.height = 72});

  final double height;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return GlassCard(
      height: height,
      child: Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2.4, color: dl.accent),
        ),
      ),
    );
  }
}

/// Bullet line used in explanatory cards.
class SettingsBullet extends StatelessWidget {
  const SettingsBullet({super.key, required this.text, this.icon, this.title});

  final String text;
  final String? title;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon != null)
            Padding(
              padding: const EdgeInsets.only(right: Space.md),
              child: TileIcon(icon: icon!),
            )
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.xs, 8, Space.md, 0),
              child: Container(
                width: 5,
                height: 5,
                decoration: BoxDecoration(color: dl.accent, shape: BoxShape.circle),
              ),
            ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null) ...[
                  Text(title!, style: AppText.bodyStrong.copyWith(color: dl.textPrimary)),
                  const SizedBox(height: 2),
                ],
                Text(text, style: AppText.body.copyWith(color: dl.textSecondary)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
