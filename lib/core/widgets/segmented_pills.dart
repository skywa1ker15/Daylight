import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_text.dart';
import '../../app/theme/daylight_theme.dart';
import '../../app/theme/tokens.dart';
import '../utilities/haptics.dart';
import '../utilities/motion.dart';
import 'glass_card.dart';

/// One option of a [SegmentedPills] control.
@immutable
class PillSegment<T> {
  const PillSegment({required this.value, required this.label, this.icon, this.locked = false});

  final T value;
  final String label;
  final IconData? icon;

  /// Shows a small lock (premium gated). Taps call `onLockedTap`.
  final bool locked;
}

/// Glass segmented control with a sliding selection pill.
class SegmentedPills<T> extends StatelessWidget {
  const SegmentedPills({
    super.key,
    required this.segments,
    required this.selected,
    required this.onChanged,
    this.onLockedTap,
    this.height = 40,
  });

  final List<PillSegment<T>> segments;
  final T selected;
  final ValueChanged<T> onChanged;

  /// Called when a locked segment is tapped (e.g. open the paywall).
  final ValueChanged<T>? onLockedTap;
  final double height;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final motion = Motion.of(context);
    final count = segments.length;
    final index = segments.indexWhere((s) => s.value == selected);
    final indicatorX = count <= 1 || index < 0 ? 0.0 : -1 + 2 * index / (count - 1);

    return Container(
      height: height,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: dl.isDark ? const Color(0x14FFFFFF) : const Color(0x0F1C1C1E),
        borderRadius: BorderRadius.circular(Radii.pill),
      ),
      child: Stack(
        children: [
          if (index >= 0)
            AnimatedAlign(
              alignment: Alignment(indicatorX, 0),
              duration: motion.medium,
              curve: Motion.emphasizedCurve,
              child: FractionallySizedBox(
                widthFactor: 1 / count,
                heightFactor: 1,
                child: DecoratedBox(
                  key: const ValueKey('segmented-pills-indicator'),
                  decoration: BoxDecoration(
                    gradient: dl.isDark ? null : GlassStyle.fill(dl, strong: true),
                    color: dl.isDark ? const Color(0x2EFFFFFF) : null,
                    borderRadius: BorderRadius.circular(Radii.pill),
                    boxShadow: GlassStyle.shadow(dl, elevation: 0.3),
                  ),
                ),
              ),
            ),
          Row(
            children: [
              for (final segment in segments)
                Expanded(child: _segment(context, segment, segment.value == selected)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _segment(BuildContext context, PillSegment<T> segment, bool isSelected) {
    final dl = context.dl;
    final color = isSelected ? dl.textPrimary : dl.textSecondary;
    return Semantics(
      button: true,
      selected: isSelected,
      label: segment.locked ? '${segment.label}, Daylight Plus' : segment.label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (segment.locked) {
            Haptics.light();
            onLockedTap?.call(segment.value);
            return;
          }
          if (isSelected) return;
          Haptics.selection();
          onChanged(segment.value);
        },
        child: Center(
          child: AnimatedDefaultTextStyle(
            duration: Motion.of(context).fast,
            style: AppText.label.copyWith(
              fontSize: 13,
              color: color,
              fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (segment.icon != null) ...[
                  Icon(segment.icon, size: 16, color: color),
                  const SizedBox(width: Space.xs),
                ],
                Flexible(child: Text(segment.label, maxLines: 1, overflow: TextOverflow.ellipsis)),
                if (segment.locked) ...[
                  const SizedBox(width: Space.xs),
                  Icon(Icons.lock_rounded, size: 12, color: dl.textTertiary),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
