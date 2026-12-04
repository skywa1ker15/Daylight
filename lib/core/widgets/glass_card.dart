import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import '../../app/theme/daylight_theme.dart';
import '../../app/theme/tokens.dart';
import 'pressable_scale.dart';

/// Visual recipe shared by every glass surface: translucent fill with a
/// subtle top reflection, a fine hairline border and a soft shadow.
abstract final class GlassStyle {
  /// Fill gradient: the reflection fades into the fill over the top third.
  static Gradient fill(DaylightTheme dl, {bool strong = false, Color? tint}) {
    var base = strong ? dl.glassFillStrong : dl.glassFill;
    if (tint != null) base = Color.alphaBlend(tint.withValues(alpha: dl.isDark ? 0.14 : 0.10), base);
    final top = Color.alphaBlend(dl.glassHighlight, base);
    return LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [top, base, base],
      stops: const [0, 0.38, 1],
    );
  }

  static List<BoxShadow> shadow(DaylightTheme dl, {double elevation = 1}) => [
        BoxShadow(
          color: dl.shadow,
          blurRadius: 28 * elevation,
          spreadRadius: -6,
          offset: Offset(0, 10 * elevation),
        ),
      ];

  static Border border(DaylightTheme dl, {Color? color}) =>
      Border.all(color: color ?? dl.glassBorder, width: Strokes.fine);
}

/// The core Daylight surface.
///
/// * `blur: false` (default) — translucent fill only. Use for list items and
///   anything repeated in scrolling content (keeps 60fps).
/// * `blur: true` — real frosted glass via [BackdropFilter]. Use sparingly:
///   hero cards, overlays, floating controls.
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(Space.lg),
    this.margin,
    this.radius = Radii.lg,
    this.blur = false,
    this.onTap,
    this.onLongPress,
    this.tint,
    this.borderColor,
    this.elevation = 1,
    this.width,
    this.height,
    this.semanticLabel,
    this.clipBehavior = Clip.antiAlias,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final double radius;

  /// Enables the frosted [BackdropFilter].
  final bool blur;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// Optional colour wash (e.g. a habit's colour) blended into the fill.
  final Color? tint;

  /// Overrides the hairline border colour (e.g. accent for a selected card).
  final Color? borderColor;

  /// Shadow strength multiplier; 0 removes the shadow.
  final double elevation;
  final double? width;
  final double? height;
  final String? semanticLabel;
  final Clip clipBehavior;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final borderRadius = BorderRadius.circular(radius);

    Widget surface = DecoratedBox(
      decoration: BoxDecoration(
        gradient: GlassStyle.fill(dl, strong: blur, tint: tint),
        borderRadius: borderRadius,
        border: GlassStyle.border(dl, color: borderColor),
      ),
      child: Padding(padding: padding, child: child),
    );

    if (blur) {
      surface = ClipRRect(
        borderRadius: borderRadius,
        clipBehavior: clipBehavior,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: dl.blurSigma, sigmaY: dl.blurSigma),
          child: surface,
        ),
      );
    } else if (clipBehavior != Clip.none) {
      surface = ClipRRect(borderRadius: borderRadius, clipBehavior: clipBehavior, child: surface);
    }

    Widget card = Container(
      width: width,
      height: height,
      margin: margin,
      decoration: elevation <= 0
          ? null
          : BoxDecoration(
              borderRadius: borderRadius,
              boxShadow: GlassStyle.shadow(dl, elevation: elevation),
            ),
      child: surface,
    );

    if (onTap != null || onLongPress != null) {
      card = PressableScale(
        onTap: onTap,
        onLongPress: onLongPress,
        semanticLabel: semanticLabel,
        pressedScale: 0.98,
        child: card,
      );
    } else if (semanticLabel != null) {
      card = Semantics(container: true, label: semanticLabel, child: card);
    }
    return card;
  }
}
