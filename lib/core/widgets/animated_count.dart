import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_text.dart';
import '../utilities/motion.dart';

/// Counts smoothly between integer values using tabular figures so the text
/// never jitters.
class AnimatedCount extends StatelessWidget {
  const AnimatedCount({
    super.key,
    required this.value,
    this.style,
    this.format,
    this.duration,
    this.semanticsLabel,
  });

  final int value;
  final TextStyle? style;

  /// Custom formatter, e.g. `(v) => '$v%'`.
  final String Function(int value)? format;
  final Duration? duration;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final motion = Motion.of(context);
    final effective = (style ?? AppText.numeric).copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: value.toDouble()),
      duration: duration == null ? motion.count : motion.scale(duration!),
      curve: Motion.emphasizedCurve,
      builder: (context, animated, _) {
        final shown = animated.round();
        return Text(
          format?.call(shown) ?? '$shown',
          style: effective,
          semanticsLabel: semanticsLabel ?? (format?.call(value) ?? '$value'),
        );
      },
    );
  }
}
