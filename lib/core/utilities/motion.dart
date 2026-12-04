import 'package:flutter/widgets.dart';

/// Motion tokens for Daylight.
///
/// Always resolve durations through [Motion.of] so animations collapse to
/// zero when the platform requests reduced motion
/// (`MediaQuery.disableAnimationsOf`).
///
/// ```dart
/// final motion = Motion.of(context);
/// AnimatedOpacity(duration: motion.medium, curve: Motion.standard, ...);
/// ```
@immutable
class Motion {
  const Motion({required this.reduced});

  /// Full motion (used where no [BuildContext] is available).
  static const Motion full = Motion(reduced: false);

  /// Reduced motion: every duration is [Duration.zero].
  static const Motion none = Motion(reduced: true);

  static Motion of(BuildContext context) =>
      (MediaQuery.maybeDisableAnimationsOf(context) ?? false) ? none : full;

  /// Whether the platform asked to minimise animations.
  static bool isReduced(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  /// True when animations are disabled.
  final bool reduced;

  // Base durations (before the reduced-motion check).
  static const Duration fastBase = Duration(milliseconds: 160);
  static const Duration mediumBase = Duration(milliseconds: 280);
  static const Duration slowBase = Duration(milliseconds: 450);
  static const Duration emphasizedBase = Duration(milliseconds: 700);
  static const Duration countBase = Duration(milliseconds: 900);

  /// Micro interactions: press feedback, colour changes.
  Duration get fast => reduced ? Duration.zero : fastBase;

  /// Standard state changes: indicator slides, cross-fades.
  Duration get medium => reduced ? Duration.zero : mediumBase;

  /// Larger layout changes, sheet content.
  Duration get slow => reduced ? Duration.zero : slowBase;

  /// Celebratory or hero motion: rings filling, completion pops.
  Duration get emphasized => reduced ? Duration.zero : emphasizedBase;

  /// Number count-ups.
  Duration get count => reduced ? Duration.zero : countBase;

  /// Scales an arbitrary duration (zero when reduced).
  Duration scale(Duration base) => reduced ? Duration.zero : base;

  /// Default ease-out for most transitions.
  static const Curve standard = Curves.easeOutCubic;

  /// Material 3 "emphasized decelerate"-like curve for entrances.
  static const Curve emphasizedCurve = Cubic(0.2, 0.0, 0.0, 1.0);

  /// Gentle overshoot for indicators and pops.
  static const Curve spring = Cubic(0.34, 1.36, 0.64, 1.0);

  /// Exit curve.
  static const Curve exit = Curves.easeInCubic;
}
