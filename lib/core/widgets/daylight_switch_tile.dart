import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_text.dart';
import '../../app/theme/daylight_theme.dart';
import '../../app/theme/tokens.dart';
import '../utilities/haptics.dart';
import 'daylight_list_tile.dart';
import 'premium_badge.dart';

/// Row with a switch. The whole row toggles. When [locked] (premium gated)
/// the switch is replaced by a Plus badge and taps call [onLockedTap].
class DaylightSwitchTile extends StatelessWidget {
  const DaylightSwitchTile({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
    this.icon,
    this.iconColor,
    this.locked = false,
    this.onLockedTap,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final Color? iconColor;
  final bool value;

  /// Null disables the tile.
  final ValueChanged<bool>? onChanged;
  final bool locked;
  final VoidCallback? onLockedTap;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final enabled = locked ? onLockedTap != null : onChanged != null;

    void handleTap() {
      if (locked) {
        Haptics.light();
        onLockedTap?.call();
        return;
      }
      Haptics.selection();
      onChanged?.call(!value);
    }

    return Semantics(
      toggled: locked ? null : value,
      enabled: enabled,
      button: locked,
      label: locked ? '$title, Daylight Plus' : title,
      hint: subtitle,
      excludeSemantics: true,
      onTap: enabled ? handleTap : null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? handleTap : null,
        child: Opacity(
          opacity: enabled ? 1 : 0.45,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.md, Space.sm),
            child: Row(
              children: [
                if (icon != null) ...[
                  TileIcon(icon: icon!, color: iconColor),
                  const SizedBox(width: Space.md),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(title, style: AppText.bodyStrong.copyWith(color: dl.textPrimary)),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(subtitle!, style: AppText.caption.copyWith(color: dl.textSecondary)),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: Space.sm),
                if (locked)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: Space.md),
                    child: PremiumBadge(),
                  )
                else
                  Switch(
                    value: value,
                    onChanged: onChanged == null
                        ? null
                        : (v) {
                            Haptics.selection();
                            onChanged!(v);
                          },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
