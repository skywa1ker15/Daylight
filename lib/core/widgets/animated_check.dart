import 'dart:ui' show PathMetric;

import 'package:material_ui/material_ui.dart';

import '../../app/theme/daylight_theme.dart';
import '../utilities/haptics.dart';
import '../utilities/motion.dart';

/// Habit completion control: the circle fills, the check mark draws itself
/// and the whole mark gives a small pop. Controlled by [checked].
class AnimatedCheck extends StatefulWidget {
  const AnimatedCheck({
    super.key,
    required this.checked,
    this.onChanged,
    this.size = 30,
    this.color,
    this.semanticLabel,
  });

  final bool checked;

  /// Called with the requested new value. Null makes the check read-only.
  final ValueChanged<bool>? onChanged;
  final double size;

  /// Fill colour (defaults to the theme accent, e.g. pass the habit colour).
  final Color? color;
  final String? semanticLabel;

  @override
  State<AnimatedCheck> createState() => _AnimatedCheckState();
}

class _AnimatedCheckState extends State<AnimatedCheck> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: Motion.slowBase + const Duration(milliseconds: 100),
    reverseDuration: Motion.mediumBase,
    value: widget.checked ? 1 : 0,
  );

  late final Animation<double> _fill = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0, 0.45, curve: Curves.easeOutCubic),
  );
  late final Animation<double> _stroke = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0.3, 0.85, curve: Curves.easeOutCubic),
  );
  late final Animation<double> _pop = TweenSequence<double>([
    TweenSequenceItem(tween: Tween<double>(begin: 1, end: 1.14).chain(CurveTween(curve: Curves.easeOut)), weight: 45),
    TweenSequenceItem(tween: Tween<double>(begin: 1.14, end: 1).chain(CurveTween(curve: Curves.easeInOutBack)), weight: 55),
  ]).animate(_controller);

  @override
  void didUpdateWidget(AnimatedCheck oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.checked == widget.checked) return;
    if (Motion.isReduced(context)) {
      _controller.value = widget.checked ? 1 : 0;
    } else if (widget.checked) {
      _controller.forward(from: 0);
    } else {
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _toggle() {
    final next = !widget.checked;
    next ? Haptics.success() : Haptics.light();
    widget.onChanged?.call(next);
  }

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final color = widget.color ?? dl.accent;
    final hitSize = widget.size < 44 ? 44.0 : widget.size;

    final mark = AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => Transform.scale(
        scale: widget.checked ? _pop.value : 1,
        child: CustomPaint(
          size: Size.square(widget.size),
          painter: CheckPainter(
            fill: _fill.value,
            stroke: _stroke.value,
            color: color,
            outline: dl.textTertiary.withValues(alpha: 0.8),
            checkColor: const Color(0xFFFFFFFF),
          ),
        ),
      ),
    );

    return Semantics(
      checked: widget.checked,
      enabled: widget.onChanged != null,
      label: widget.semanticLabel,
      onTap: widget.onChanged == null ? null : _toggle,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onChanged == null ? null : _toggle,
        child: SizedBox.square(dimension: hitSize, child: Center(child: mark)),
      ),
    );
  }
}

/// Paints the check mark. [fill] and [stroke] are 0..1 animation phases.
class CheckPainter extends CustomPainter {
  CheckPainter({
    required this.fill,
    required this.stroke,
    required this.color,
    required this.outline,
    required this.checkColor,
  });

  final double fill;
  final double stroke;
  final Color color;
  final Color outline;
  final Color checkColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    final ringWidth = (size.shortestSide * 0.07).clamp(1.5, 2.5);

    // Outline fades as the fill takes over.
    if (fill < 1) {
      canvas.drawCircle(
        center,
        radius - ringWidth / 2,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = ringWidth
          ..color = Color.lerp(outline, color, fill)!.withValues(alpha: outline.a * (1 - fill) + fill),
      );
    }
    if (fill > 0) {
      canvas.drawCircle(center, radius * fill, Paint()..color = color.withValues(alpha: color.a * (0.4 + 0.6 * fill)));
    }
    if (stroke > 0) {
      final s = size.shortestSide;
      final path = Path()
        ..moveTo(s * 0.29, s * 0.52)
        ..lineTo(s * 0.44, s * 0.66)
        ..lineTo(s * 0.72, s * 0.37);
      final metrics = path.computeMetrics().toList();
      final total = metrics.fold<double>(0, (sum, PathMetric m) => sum + m.length);
      var remaining = total * stroke;
      final partial = Path();
      for (final metric in metrics) {
        final take = remaining.clamp(0.0, metric.length);
        partial.addPath(metric.extractPath(0, take), Offset.zero);
        remaining -= take;
        if (remaining <= 0) break;
      }
      canvas.drawPath(
        partial,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = s * 0.095
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = checkColor,
      );
    }
  }

  @override
  bool shouldRepaint(CheckPainter oldDelegate) =>
      oldDelegate.fill != fill ||
      oldDelegate.stroke != stroke ||
      oldDelegate.color != color ||
      oldDelegate.outline != outline;
}
