import 'package:material_ui/material_ui.dart';

import '../../app/theme/daylight_theme.dart';
import '../../app/theme/tokens.dart';
import '../utilities/haptics.dart';
import '../utilities/motion.dart';
import 'habit_icons.dart';

/// Colour swatch. When [selected], a ring with a gap appears around it.
class ColorDot extends StatelessWidget {
  const ColorDot({
    super.key,
    required this.color,
    this.size = 30,
    this.selected = false,
    this.onTap,
    this.semanticLabel,
  });

  final Color color;
  final double size;
  final bool selected;
  final VoidCallback? onTap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final motion = Motion.of(context);
    final outer = size + 12;
    final dot = SizedBox.square(
      dimension: outer < 44 && onTap != null ? 44 : outer,
      child: Center(
        child: AnimatedContainer(
          duration: motion.medium,
          curve: Motion.standard,
          width: outer,
          height: outer,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? color : const Color(0x00000000),
              width: 2,
            ),
          ),
          alignment: Alignment.center,
          child: AnimatedScale(
            scale: selected ? 0.82 : 1,
            duration: motion.medium,
            curve: Motion.spring,
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color,
                border: Border.all(color: dl.glassBorder, width: Strokes.hairline),
                boxShadow: [
                  BoxShadow(color: color.withValues(alpha: 0.35), blurRadius: 8, offset: const Offset(0, 2)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (onTap == null) return Semantics(label: semanticLabel, child: dot);
    return Semantics(
      button: true,
      selected: selected,
      label: semanticLabel,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          Haptics.selection();
          onTap!();
        },
        child: dot,
      ),
    );
  }
}

/// Picker over [kHabitColors].
class HabitColorPicker extends StatelessWidget {
  const HabitColorPicker({super.key, required this.selected, required this.onChanged});

  /// Selected ARGB value.
  final int selected;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: Space.xs,
      runSpacing: Space.xs,
      children: [
        for (var i = 0; i < kHabitColors.length; i++)
          ColorDot(
            color: Color(kHabitColors[i]),
            selected: kHabitColors[i] == selected,
            semanticLabel: kHabitColorNames[i],
            onTap: () => onChanged(kHabitColors[i]),
          ),
      ],
    );
  }
}
