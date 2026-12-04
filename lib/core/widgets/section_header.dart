import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_text.dart';
import '../../app/theme/daylight_theme.dart';
import '../../app/theme/tokens.dart';
import 'pressable_scale.dart';

/// Title row above a group of cards, with an optional action ("See all").
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
    this.trailing,
    this.padding = const EdgeInsets.fromLTRB(Space.xs, Space.xl, Space.xs, Space.md),
  });

  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  /// Custom trailing widget (replaces the action label).
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title, style: AppText.title.copyWith(fontSize: 20, color: dl.textPrimary)),
                  if (subtitle != null) ...[
                    const SizedBox(height: Space.xxs),
                    Text(subtitle!, style: AppText.caption.copyWith(color: dl.textSecondary)),
                  ],
                ],
              ),
            ),
          ),
          if (trailing != null)
            trailing!
          else if (actionLabel != null && onAction != null)
            PressableScale(
              onTap: onAction,
              haptic: PressHaptic.selection,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.xs, vertical: Space.xs),
                child: Text(
                  actionLabel!,
                  style: AppText.bodyStrong.copyWith(color: dl.accent, fontSize: 14),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
