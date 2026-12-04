import 'package:material_ui/material_ui.dart';

/// Shared Daylight route transitions.
///
/// Incoming pages fade in while rising a few logical pixels; the outgoing
/// page fades back so translucent (glass) pages never visibly overlap.
/// Everything collapses to an instant switch when the platform asks for
/// reduced motion.
abstract final class DaylightTransitions {
  static const Duration duration = Duration(milliseconds: 340);
  static const Duration reverseDuration = Duration(milliseconds: 260);
  static const Curve _enterCurve = Cubic(0.2, 0.0, 0.0, 1.0);

  /// Standard push: fade + slight upward slide (16dp).
  static Widget fadeThrough(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child, {
    double slide = 0.02,
  }) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return child;
    final enter = CurvedAnimation(
      parent: animation,
      curve: _enterCurve,
      reverseCurve: Curves.easeInCubic,
    );
    final exit = CurvedAnimation(parent: secondaryAnimation, curve: Curves.easeOutCubic);
    return FadeTransition(
      opacity: Tween<double>(begin: 1, end: 0).animate(exit),
      child: FadeTransition(
        opacity: enter,
        child: SlideTransition(
          position: Tween<Offset>(begin: Offset(0, slide), end: Offset.zero).animate(enter),
          child: child,
        ),
      ),
    );
  }

  /// Full-screen focus transition (routine run): fade up from further below
  /// with a gentle scale.
  static Widget fadeUp(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return child;
    final enter = CurvedAnimation(
      parent: animation,
      curve: _enterCurve,
      reverseCurve: Curves.easeInCubic,
    );
    return FadeTransition(
      opacity: enter,
      child: SlideTransition(
        position: Tween<Offset>(begin: const Offset(0, 0.08), end: Offset.zero).animate(enter),
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.97, end: 1).animate(enter),
          child: child,
        ),
      ),
    );
  }
}

/// [PageTransitionsBuilder] used by the theme so any `MaterialPageRoute`
/// pushed by features matches the router's transitions.
class DaylightPageTransitionsBuilder extends PageTransitionsBuilder {
  const DaylightPageTransitionsBuilder();

  @override
  Duration get transitionDuration => DaylightTransitions.duration;

  @override
  Duration get reverseTransitionDuration => DaylightTransitions.reverseDuration;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return DaylightTransitions.fadeThrough(context, animation, secondaryAnimation, child);
  }
}
