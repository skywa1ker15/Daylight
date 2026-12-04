import 'package:material_ui/material_ui.dart';

import '../../app/theme/daylight_theme.dart';

/// Paints the page background plus three very soft, large warm colour
/// fields so translucent glass surfaces have something to read against.
///
/// Uses static radial gradients (no runtime blur) and is isolated in a
/// [RepaintBoundary], so it costs one rasterisation per theme change.
class AmbientBackground extends StatelessWidget {
  const AmbientBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: CustomPaint(
            key: const ValueKey('ambient-background'),
            isComplex: true,
            painter: AmbientPainter(background: dl.background, fields: dl.ambient),
          ),
        ),
        child,
      ],
    );
  }
}

/// Painter for [AmbientBackground]; public for golden/unit testing.
class AmbientPainter extends CustomPainter {
  const AmbientPainter({required this.background, required this.fields});

  final Color background;
  final List<Color> fields;

  // Field anchors (fractions of the canvas) and radii (fractions of the
  // longest side). Upper-left warm glow, right-side gold, low soft blush.
  static const List<(Offset, double)> _layout = [
    (Offset(0.05, 0.02), 0.62),
    (Offset(1.02, 0.30), 0.55),
    (Offset(0.30, 1.00), 0.70),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = background);
    final longest = size.longestSide;
    for (var i = 0; i < fields.length && i < _layout.length; i++) {
      final (anchor, radiusFactor) = _layout[i];
      final center = Offset(anchor.dx * size.width, anchor.dy * size.height);
      final radius = radiusFactor * longest;
      final color = fields[i];
      final shader = RadialGradient(
        colors: [color, color.withValues(alpha: color.a * 0.45), color.withValues(alpha: 0)],
        stops: const [0, 0.45, 1],
      ).createShader(Rect.fromCircle(center: center, radius: radius));
      canvas.drawCircle(center, radius, Paint()..shader = shader);
    }
  }

  @override
  bool shouldRepaint(AmbientPainter oldDelegate) =>
      oldDelegate.background != background || !_sameFields(oldDelegate.fields);

  bool _sameFields(List<Color> other) {
    if (other.length != fields.length) return false;
    for (var i = 0; i < fields.length; i++) {
      if (other[i] != fields[i]) return false;
    }
    return true;
  }
}
