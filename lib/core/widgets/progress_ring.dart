import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

import '../../app/theme/daylight_theme.dart';
import '../utilities/motion.dart';

/// Animated circular progress with rounded caps and a subtle accent
/// gradient. Animates from 0 on first build and between values afterwards.
class ProgressRing extends StatelessWidget {
  const ProgressRing({
    super.key,
    required this.value,
    this.size = 120,
    this.strokeWidth = 10,
    this.child,
    this.color,
    this.gradient,
    this.trackColor,
    this.duration,
    this.semanticLabel,
  });

  /// Progress in 0..1 (values outside are clamped; NaN treated as 0).
  final double value;
  final double size;
  final double strokeWidth;

  /// Content centred inside the ring (e.g. a percentage).
  final Widget? child;

  /// Solid ring colour; ignored when [gradient] is given. Defaults to the
  /// theme's accent gradient.
  final Color? color;
  final List<Color>? gradient;
  final Color? trackColor;
  final Duration? duration;

  /// Accessibility label, e.g. "Today's progress".
  final String? semanticLabel;

  double get clampedValue => value.isNaN ? 0 : value.clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final motion = Motion.of(context);
    final colors = gradient ??
        (color != null ? [color!, color!] : dl.accentGradient.colors);
    final track = trackColor ??
        (color ?? dl.accent).withValues(alpha: dl.isDark ? 0.16 : 0.13);

    return Semantics(
      label: semanticLabel,
      value: '${(clampedValue * 100).round()}%',
      child: SizedBox.square(
        dimension: size,
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0, end: clampedValue),
          duration: duration == null ? motion.emphasized : motion.scale(duration!),
          curve: Motion.emphasizedCurve,
          builder: (context, animated, inner) => CustomPaint(
            painter: ProgressRingPainter(
              progress: animated,
              strokeWidth: strokeWidth,
              colors: colors,
              trackColor: track,
            ),
            child: inner,
          ),
          child: child == null ? null : Center(child: child),
        ),
      ),
    );
  }
}

/// Paints the ring. Public so tests can read the animated [progress].
class ProgressRingPainter extends CustomPainter {
  ProgressRingPainter({
    required this.progress,
    required this.strokeWidth,
    required this.colors,
    required this.trackColor,
  });

  final double progress;
  final double strokeWidth;
  final List<Color> colors;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = (size.shortestSide - strokeWidth) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..color = trackColor,
    );

    if (progress <= 0.001) return;
    final sweep = 2 * math.pi * progress;
    // Rotate so the gradient starts at 12 o'clock; leave room for the cap
    // so the end colour does not bleed onto the starting cap.
    final shader = SweepGradient(
      startAngle: 0,
      endAngle: math.max(sweep, 0.01),
      colors: colors,
      transform: const GradientRotation(-math.pi / 2),
      tileMode: TileMode.clamp,
    ).createShader(rect);
    canvas.drawArc(
      rect,
      -math.pi / 2,
      sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round
        ..shader = shader,
    );
  }

  @override
  bool shouldRepaint(ProgressRingPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.strokeWidth != strokeWidth ||
      oldDelegate.trackColor != trackColor ||
      !listEquals(oldDelegate.colors, colors);
}
