import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_text.dart';
import '../../app/theme/daylight_theme.dart';
import '../../app/theme/tokens.dart';
import '../utilities/motion.dart';
import 'glass_card.dart';
import 'pressable_scale.dart';

enum DaylightButtonVariant { primary, secondary, ghost, destructive }

enum DaylightButtonSize { regular, compact }

/// Daylight's button. Disabled when [onPressed] is null; shows a spinner and
/// ignores taps while [loading].
class DaylightButton extends StatelessWidget {
  const DaylightButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = DaylightButtonVariant.primary,
    this.icon,
    this.loading = false,
    this.expand = true,
    this.size = DaylightButtonSize.regular,
  });

  const DaylightButton.secondary({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
    this.expand = true,
    this.size = DaylightButtonSize.regular,
  }) : variant = DaylightButtonVariant.secondary;

  const DaylightButton.ghost({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
    this.expand = false,
    this.size = DaylightButtonSize.regular,
  }) : variant = DaylightButtonVariant.ghost;

  const DaylightButton.destructive({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
    this.expand = true,
    this.size = DaylightButtonSize.regular,
  }) : variant = DaylightButtonVariant.destructive;

  final String label;
  final VoidCallback? onPressed;
  final DaylightButtonVariant variant;
  final IconData? icon;
  final bool loading;

  /// Stretch to the available width.
  final bool expand;
  final DaylightButtonSize size;

  bool get _enabled => onPressed != null && !loading;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final motion = Motion.of(context);
    final compact = size == DaylightButtonSize.compact;
    final height = compact ? 40.0 : 52.0;
    final radius = BorderRadius.circular(compact ? Radii.sm : Radii.md);

    final Color foreground;
    BoxDecoration decoration;
    switch (variant) {
      case DaylightButtonVariant.primary:
        foreground = dl.onAccent;
        decoration = BoxDecoration(
          gradient: dl.accentGradient,
          borderRadius: radius,
          boxShadow: _enabled
              ? [
                  BoxShadow(
                    color: dl.accent.withValues(alpha: dl.isDark ? 0.28 : 0.30),
                    blurRadius: 20,
                    spreadRadius: -6,
                    offset: const Offset(0, 8),
                  ),
                ]
              : null,
        );
      case DaylightButtonVariant.secondary:
        foreground = dl.textPrimary;
        decoration = BoxDecoration(
          gradient: GlassStyle.fill(dl, strong: true),
          borderRadius: radius,
          border: GlassStyle.border(dl),
        );
      case DaylightButtonVariant.ghost:
        foreground = dl.accent;
        decoration = BoxDecoration(borderRadius: radius);
      case DaylightButtonVariant.destructive:
        foreground = dl.danger;
        decoration = BoxDecoration(
          color: dl.danger.withValues(alpha: dl.isDark ? 0.16 : 0.10),
          borderRadius: radius,
        );
    }

    final textStyle = (compact ? AppText.label.copyWith(fontSize: 14) : AppText.label)
        .copyWith(color: foreground);

    final content = AnimatedSwitcher(
      duration: motion.fast,
      child: loading
          ? SizedBox(
              key: const ValueKey('loading'),
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2.2,
                strokeCap: StrokeCap.round,
                color: foreground,
              ),
            )
          : Row(
              key: const ValueKey('label'),
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: compact ? 18 : 20, color: foreground),
                  const SizedBox(width: Space.sm),
                ],
                Flexible(
                  child: Text(
                    label,
                    style: textStyle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
    );

    final button = AnimatedOpacity(
      opacity: onPressed == null && !loading ? 0.45 : 1,
      duration: motion.fast,
      child: Container(
        height: height,
        width: expand ? double.infinity : null,
        padding: EdgeInsets.symmetric(horizontal: compact ? Space.lg : Space.xl),
        decoration: decoration,
        alignment: Alignment.center,
        child: content,
      ),
    );

    return Semantics(
      button: true,
      enabled: _enabled,
      label: loading ? '$label, in progress' : label,
      excludeSemantics: true,
      onTap: _enabled ? onPressed : null,
      child: PressableScale(
        onTap: _enabled ? onPressed : null,
        haptic: variant == DaylightButtonVariant.primary ? PressHaptic.medium : PressHaptic.light,
        isButton: false,
        child: button,
      ),
    );
  }
}

/// Circular glass icon button (back buttons, header actions).
class DaylightIconButton extends StatelessWidget {
  const DaylightIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    required this.tooltip,
    this.filled = false,
    this.size = 40,
    this.iconColor,
  });

  final IconData icon;
  final VoidCallback? onPressed;

  /// Accessibility label and long-press tooltip.
  final String tooltip;

  /// Solid accent fill instead of glass.
  final bool filled;
  final double size;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final circle = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: filled ? dl.accentGradient : GlassStyle.fill(dl, strong: true),
        border: filled ? null : GlassStyle.border(dl),
        boxShadow: GlassStyle.shadow(dl, elevation: 0.4),
      ),
      alignment: Alignment.center,
      child: Icon(
        icon,
        size: size * 0.5,
        color: iconColor ?? (filled ? dl.onAccent : dl.textPrimary),
      ),
    );
    return Tooltip(
      message: tooltip,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        enabled: onPressed != null,
        label: tooltip,
        excludeSemantics: true,
        onTap: onPressed,
        child: PressableScale(
          onTap: onPressed,
          pressedScale: 0.92,
          isButton: false,
          child: Opacity(
            opacity: onPressed == null ? 0.45 : 1,
            // Expand the hit target to at least 44dp.
            child: SizedBox(
              width: size < 44 ? 44 : size,
              height: size < 44 ? 44 : size,
              child: Center(child: circle),
            ),
          ),
        ),
      ),
    );
  }
}
