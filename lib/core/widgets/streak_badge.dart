import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_text.dart';
import '../../app/theme/daylight_theme.dart';
import '../../app/theme/tokens.dart';
import '../utilities/motion.dart';
import 'animated_count.dart';

/// Streak pill: flame + animated count. The flame glows with the accent
/// gradient while the streak is alive and pops when the count grows.
class StreakBadge extends StatefulWidget {
  const StreakBadge({
    super.key,
    required this.count,
    this.unit = 'day',
    this.compact = false,
    this.large = false,
  });

  final int count;

  /// Singular unit word ("day" / "week"); pluralised automatically.
  final String unit;

  /// Hide the unit text (count + flame only).
  final bool compact;

  /// Hero sized variant for detail screens.
  final bool large;

  @override
  State<StreakBadge> createState() => _StreakBadgeState();
}

class _StreakBadgeState extends State<StreakBadge> with SingleTickerProviderStateMixin {
  late final AnimationController _pop = AnimationController(
    vsync: this,
    duration: Motion.slowBase + const Duration(milliseconds: 150),
  );
  late final Animation<double> _scale = TweenSequence<double>([
    TweenSequenceItem(tween: Tween<double>(begin: 1, end: 1.3).chain(CurveTween(curve: Curves.easeOut)), weight: 40),
    TweenSequenceItem(tween: Tween<double>(begin: 1.3, end: 1).chain(CurveTween(curve: Curves.elasticOut)), weight: 60),
  ]).animate(_pop);

  @override
  void didUpdateWidget(StreakBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.count > oldWidget.count && !Motion.isReduced(context)) {
      _pop.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _pop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final alive = widget.count > 0;
    final iconSize = widget.large ? 26.0 : (widget.compact ? 16.0 : 18.0);
    final textStyle = widget.large
        ? AppText.numeric.copyWith(fontSize: 28)
        : AppText.numeric.copyWith(fontSize: widget.compact ? 14 : 15);
    final unitLabel = widget.count == 1 ? widget.unit : '${widget.unit}s';

    Widget flame = Icon(
      Icons.local_fire_department_rounded,
      size: iconSize,
      color: alive ? const Color(0xFFFFFFFF) : dl.textTertiary,
    );
    if (alive) {
      flame = ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (bounds) => LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [dl.accent, dl.accentSecondary],
        ).createShader(bounds),
        child: flame,
      );
    }
    flame = ScaleTransition(scale: _scale, child: flame);

    return Semantics(
      label: '${widget.count} $unitLabel streak',
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: Motion.of(context).medium,
        padding: EdgeInsets.symmetric(
          horizontal: widget.large ? Space.lg : Space.sm + 2,
          vertical: widget.large ? Space.sm : Space.xs,
        ),
        decoration: BoxDecoration(
          color: alive ? dl.accentSoft : dl.textTertiary.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(Radii.pill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            flame,
            SizedBox(width: widget.large ? Space.xs + 2 : Space.xxs + 1),
            AnimatedCount(
              value: widget.count,
              style: textStyle.copyWith(color: alive ? dl.textPrimary : dl.textSecondary),
            ),
            if (!widget.compact) ...[
              const SizedBox(width: Space.xs),
              Text(
                unitLabel,
                style: (widget.large ? AppText.bodyStrong : AppText.caption).copyWith(
                  color: dl.textSecondary,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
