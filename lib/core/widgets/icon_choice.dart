import 'package:material_ui/material_ui.dart';

import '../../app/theme/daylight_theme.dart';
import '../../app/theme/tokens.dart';
import '../utilities/motion.dart';
import 'glass_card.dart';
import 'habit_icons.dart';
import 'pressable_scale.dart';

/// Selectable icon tile used in icon pickers.
class IconChoice extends StatelessWidget {
  const IconChoice({
    super.key,
    required this.icon,
    this.selected = false,
    this.onTap,
    this.color,
    this.size = 48,
    this.semanticLabel,
  });

  final IconData icon;
  final bool selected;
  final VoidCallback? onTap;

  /// Selection colour (defaults to accent; pass the habit colour).
  final Color? color;
  final double size;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final c = color ?? dl.accent;
    final tile = AnimatedContainer(
      duration: Motion.of(context).medium,
      curve: Motion.standard,
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: selected ? null : GlassStyle.fill(dl),
        color: selected ? c.withValues(alpha: dl.isDark ? 0.24 : 0.16) : null,
        borderRadius: BorderRadius.circular(Radii.sm),
        border: Border.all(
          color: selected ? c : dl.glassBorder,
          width: selected ? 1.5 : Strokes.fine,
        ),
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: size * 0.48, color: selected ? c : dl.textSecondary),
    );
    return Semantics(
      button: true,
      selected: selected,
      label: semanticLabel,
      excludeSemantics: true,
      onTap: onTap,
      child: PressableScale(
        onTap: onTap,
        haptic: PressHaptic.selection,
        pressedScale: 0.92,
        isButton: false,
        child: tile,
      ),
    );
  }
}

/// Grid picker over [kHabitIcons]; reports the selected **key**.
class HabitIconPicker extends StatelessWidget {
  const HabitIconPicker({
    super.key,
    required this.selectedKey,
    required this.onChanged,
    this.color,
  });

  final String selectedKey;
  final ValueChanged<String> onChanged;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: Space.sm,
      runSpacing: Space.sm,
      children: [
        for (final entry in kHabitIcons.entries)
          IconChoice(
            icon: entry.value,
            selected: entry.key == selectedKey,
            color: color,
            semanticLabel: HabitIcons.labelFor(entry.key),
            onTap: () => onChanged(entry.key),
          ),
      ],
    );
  }
}
