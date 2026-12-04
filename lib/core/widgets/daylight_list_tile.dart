import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_text.dart';
import '../../app/theme/daylight_theme.dart';
import '../../app/theme/tokens.dart';
import 'glass_card.dart';
import 'pressable_scale.dart';

/// Rounded-square icon badge used at the start of list rows.
class TileIcon extends StatelessWidget {
  const TileIcon({super.key, required this.icon, this.color, this.size = 32});

  final IconData icon;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final c = color ?? dl.accent;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: c.withValues(alpha: dl.isDark ? 0.20 : 0.14),
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: size * 0.56, color: c),
    );
  }
}

/// Settings-style row. Place several inside a [DaylightListGroup].
class DaylightListTile extends StatelessWidget {
  const DaylightListTile({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.iconColor,
    this.value,
    this.trailing,
    this.onTap,
    this.showChevron,
    this.destructive = false,
    this.enabled = true,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final Color? iconColor;

  /// Short trailing value text (e.g. "System", "7:00 AM").
  final String? value;
  final Widget? trailing;
  final VoidCallback? onTap;

  /// Defaults to true when [onTap] is set.
  final bool? showChevron;
  final bool destructive;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final titleColor = destructive ? dl.danger : dl.textPrimary;
    final chevron = showChevron ?? onTap != null;

    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.md),
      child: Row(
        children: [
          if (icon != null) ...[
            TileIcon(icon: icon!, color: destructive ? dl.danger : iconColor),
            const SizedBox(width: Space.md),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: AppText.bodyStrong.copyWith(color: titleColor)),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(subtitle!, style: AppText.caption.copyWith(color: dl.textSecondary)),
                ],
              ],
            ),
          ),
          if (value != null) ...[
            const SizedBox(width: Space.sm),
            Text(value!, style: AppText.body.copyWith(color: dl.textSecondary)),
          ],
          if (trailing != null) ...[
            const SizedBox(width: Space.sm),
            trailing!,
          ],
          if (chevron) ...[
            const SizedBox(width: Space.xs),
            Icon(Icons.chevron_right_rounded, size: 22, color: dl.textTertiary),
          ],
        ],
      ),
    );

    final content = Opacity(opacity: enabled ? 1 : 0.45, child: row);
    if (onTap == null || !enabled) return content;
    return PressableScale(
      onTap: onTap,
      pressedScale: 0.985,
      haptic: PressHaptic.selection,
      child: content,
    );
  }
}

/// A glass card holding rows separated by inset hairlines, with optional
/// header and footer text (iOS "inset grouped" style).
class DaylightListGroup extends StatelessWidget {
  const DaylightListGroup({super.key, required this.children, this.header, this.footer});

  final List<Widget> children;
  final String? header;
  final String? footer;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (header != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.lg, Space.xl, Space.lg, Space.sm),
            child: Semantics(
              header: true,
              child: Text(
                header!.toUpperCase(),
                style: AppText.overline.copyWith(color: dl.textSecondary),
              ),
            ),
          ),
        GlassCard(
          padding: const EdgeInsets.symmetric(vertical: Space.xs),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0)
                  Padding(
                    padding: const EdgeInsets.only(left: Space.lg),
                    child: Divider(height: 1, thickness: Strokes.hairline, color: dl.divider),
                  ),
                children[i],
              ],
            ],
          ),
        ),
        if (footer != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.lg, 0),
            child: Text(footer!, style: AppText.caption.copyWith(color: dl.textTertiary)),
          ),
      ],
    );
  }
}
