import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_text.dart';
import '../../app/theme/daylight_theme.dart';
import '../../app/theme/tokens.dart';
import '../utilities/haptics.dart';
import '../utilities/motion.dart';
import 'daylight_button.dart';
import 'glass_card.dart';

/// Glass confirmation dialog. Pops `true` on confirm, `false` on cancel.
/// Prefer the [confirm] helper.
class ConfirmDialog extends StatelessWidget {
  const ConfirmDialog({
    super.key,
    required this.title,
    required this.message,
    this.confirmLabel = 'Confirm',
    this.cancelLabel = 'Cancel',
    this.destructive = false,
    this.icon,
  });

  final String title;
  final String message;
  final String confirmLabel;
  final String cancelLabel;
  final bool destructive;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final accent = destructive ? dl.danger : dl.accent;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.xxl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Material(
            type: MaterialType.transparency,
            child: GlassCard(
              blur: true,
              radius: Radii.xl,
              elevation: 1.6,
              padding: const EdgeInsets.fromLTRB(Space.xxl, Space.xxl, Space.xxl, Space.xl),
              child: Semantics(
                scopesRoute: true,
                namesRoute: true,
                explicitChildNodes: true,
                label: title,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) ...[
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: accent.withValues(alpha: 0.14),
                        ),
                        child: Icon(icon, color: accent, size: 26),
                      ),
                      const SizedBox(height: Space.lg),
                    ],
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: AppText.title.copyWith(fontSize: 20, color: dl.textPrimary),
                    ),
                    const SizedBox(height: Space.sm),
                    Text(
                      message,
                      textAlign: TextAlign.center,
                      style: AppText.body.copyWith(color: dl.textSecondary),
                    ),
                    const SizedBox(height: Space.xxl),
                    if (destructive)
                      DaylightButton.destructive(
                        label: confirmLabel,
                        onPressed: () => Navigator.of(context).pop(true),
                      )
                    else
                      DaylightButton(
                        label: confirmLabel,
                        onPressed: () => Navigator.of(context).pop(true),
                      ),
                    const SizedBox(height: Space.sm),
                    DaylightButton.ghost(
                      label: cancelLabel,
                      expand: true,
                      onPressed: () => Navigator.of(context).pop(false),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Shows a [ConfirmDialog] and resolves to `true` only on explicit confirm.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Confirm',
  String cancelLabel = 'Cancel',
  bool destructive = false,
  IconData? icon,
}) async {
  if (destructive) Haptics.warning();
  final reduced = Motion.isReduced(context);
  final result = await showGeneralDialog<bool>(
    context: context,
    barrierDismissible: true,
    barrierLabel: cancelLabel,
    barrierColor: context.dl.scrim,
    transitionDuration: reduced ? Duration.zero : Motion.mediumBase,
    pageBuilder: (context, _, _) => ConfirmDialog(
      title: title,
      message: message,
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel,
      destructive: destructive,
      icon: icon,
    ),
    transitionBuilder: (context, animation, _, child) {
      final curved = CurvedAnimation(parent: animation, curve: Motion.emphasizedCurve, reverseCurve: Motion.exit);
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(scale: Tween(begin: 0.94, end: 1.0).animate(curved), child: child),
      );
    },
  );
  return result ?? false;
}
