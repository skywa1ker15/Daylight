import 'package:daylight/core/utilities/formatting.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// Pill-shaped progress indicator: the current step stretches into a bar.
class ProgressDots extends StatelessWidget {
  const ProgressDots({super.key, required this.count, required this.index});

  final int count;
  final int index;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final motion = Motion.of(context);
    return Semantics(
      label: 'Step ${index + 1} of $count',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < count; i++)
            AnimatedContainer(
              duration: motion.medium,
              curve: Motion.standard,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: i == index ? 22 : 7,
              height: 7,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(Radii.pill),
                color: i == index
                    ? dl.accent
                    : i < index
                    ? dl.accent.withValues(alpha: 0.45)
                    : dl.textTertiary.withValues(alpha: 0.35),
              ),
            ),
        ],
      ),
    );
  }
}

/// Standard scrollable layout for one onboarding page.
class OnboardingPageBody extends StatelessWidget {
  const OnboardingPageBody({super.key, required this.title, required this.children, this.subtitle, this.eyebrow});

  final String title;
  final String? subtitle;
  final String? eyebrow;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return ListView(
      padding: const EdgeInsets.fromLTRB(Space.screen, Space.xl, Space.screen, Space.xxl),
      children: [
        if (eyebrow != null) ...[
          Text(eyebrow!.toUpperCase(), style: AppText.overline.copyWith(color: dl.accent)),
          const SizedBox(height: Space.sm),
        ],
        Semantics(
          header: true,
          child: Text(title, style: AppText.display.copyWith(color: dl.textPrimary)),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: Space.sm),
          Text(subtitle!, style: AppText.body.copyWith(color: dl.textSecondary)),
        ],
        const SizedBox(height: Space.xxl),
        ...children,
      ],
    );
  }
}

/// Multi-select glass chip with an icon and an animated check.
class SelectableChip extends StatelessWidget {
  const SelectableChip({super.key, required this.label, required this.selected, required this.onTap, this.icon});

  final String label;
  final IconData? icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final motion = Motion.of(context);
    final fg = selected ? dl.textPrimary : dl.textSecondary;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: PressableScale(
        onTap: () {
          Haptics.selection();
          onTap();
        },
        haptic: PressHaptic.none,
        child: AnimatedContainer(
          duration: motion.fast,
          curve: Motion.standard,
          padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.md),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(Radii.pill),
            gradient: GlassStyle.fill(dl, tint: selected ? dl.accent : null),
            border: Border.all(
              color: selected ? dl.accent : dl.glassBorder,
              width: selected ? Strokes.regular * 1.5 : Strokes.fine,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 18, color: selected ? dl.accent : dl.textSecondary),
                const SizedBox(width: Space.sm),
              ],
              Flexible(
                child: Text(label, style: AppText.bodyStrong.copyWith(color: fg, fontSize: 15)),
              ),
              AnimatedSize(
                duration: motion.fast,
                curve: Motion.standard,
                child: selected
                    ? Padding(
                        padding: const EdgeInsets.only(left: Space.sm),
                        child: Icon(Icons.check_rounded, size: 16, color: dl.accent),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Formats minutes after midnight in the user's 12/24h convention.
String formatMinutes(BuildContext context, int minutes) =>
    MediaQuery.alwaysUse24HourFormatOf(context) ? Formatting.minutesToHhMm(minutes) : Formatting.minutesTo12h(minutes);

/// Glass row showing a preferred time; tapping opens [showTimeSheet].
class TimeTile extends StatelessWidget {
  const TimeTile({
    super.key,
    required this.label,
    required this.description,
    required this.icon,
    required this.minutes,
    required this.onChanged,
  });

  final String label;
  final String description;
  final IconData icon;
  final int minutes;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final time = formatMinutes(context, minutes);
    return GlassCard(
      semanticLabel: '$label, $time. Double tap to change.',
      onTap: () async {
        final picked = await showTimeSheet(context, title: label, minutes: minutes);
        if (picked != null) onChanged(picked);
      },
      child: Row(
        children: [
          TileIcon(icon: icon, size: 40),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: AppText.headline.copyWith(color: dl.textPrimary)),
                const SizedBox(height: Space.xxs),
                Text(description, style: AppText.caption.copyWith(color: dl.textSecondary)),
              ],
            ),
          ),
          const SizedBox(width: Space.sm),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.sm),
            decoration: BoxDecoration(color: dl.accentSoft, borderRadius: BorderRadius.circular(Radii.sm)),
            child: Text(time, style: AppText.numeric.copyWith(color: dl.textPrimary, fontSize: 17)),
          ),
        ],
      ),
    );
  }
}

/// Frosted sheet with a wheel time picker. Resolves to minutes after
/// midnight, or null when dismissed.
Future<int?> showTimeSheet(BuildContext context, {required String title, required int minutes}) {
  return showGlassSheet<int>(
    context,
    title: title,
    builder: (sheetContext) => _TimeSheet(minutes: minutes),
  );
}

class _TimeSheet extends StatefulWidget {
  const _TimeSheet({required this.minutes});

  final int minutes;

  @override
  State<_TimeSheet> createState() => _TimeSheetState();
}

class _TimeSheetState extends State<_TimeSheet> {
  late int _hour = widget.minutes ~/ 60;
  late int _minute = widget.minutes % 60;
  late final FixedExtentScrollController _hours = FixedExtentScrollController(initialItem: _hour);
  late final FixedExtentScrollController _minutes = FixedExtentScrollController(initialItem: _minute);

  static const double _itemExtent = 44;

  @override
  void dispose() {
    _hours.dispose();
    _minutes.dispose();
    super.dispose();
  }

  /// Wheel label: `07` (24h) or `7` (12h; the AM/PM marker sits beside the
  /// minutes so the wheel reads like a clock).
  String _hourLabel(int h, bool use24h) {
    if (use24h) return h.toString().padLeft(2, '0');
    return '${h % 12 == 0 ? 12 : h % 12}';
  }

  static String _period(int h) => h < 12 ? 'AM' : 'PM';

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final use24h = MediaQuery.alwaysUse24HourFormatOf(context);
    final selectedStyle = AppText.title.copyWith(color: dl.textPrimary, fontSize: 22);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: _itemExtent * 5,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Selection band.
              Container(
                height: _itemExtent,
                decoration: BoxDecoration(color: dl.accentSoft, borderRadius: BorderRadius.circular(Radii.sm)),
              ),
              Row(
                children: [
                  Expanded(
                    child: _Wheel(
                      semanticLabel: 'Hour, ${_hourLabel(_hour, use24h)}${use24h ? '' : ' ${_period(_hour)}'}',
                      controller: _hours,
                      itemExtent: _itemExtent,
                      count: 24,
                      label: (i) => _hourLabel(i, use24h),
                      style: selectedStyle,
                      onChanged: (i) => setState(() => _hour = i),
                    ),
                  ),
                  Text(':', style: selectedStyle),
                  Expanded(
                    child: _Wheel(
                      semanticLabel: 'Minute, ${_minute.toString().padLeft(2, '0')}',
                      controller: _minutes,
                      itemExtent: _itemExtent,
                      count: 60,
                      label: (i) => i.toString().padLeft(2, '0'),
                      style: selectedStyle,
                      onChanged: (i) => setState(() => _minute = i),
                    ),
                  ),
                  if (!use24h)
                    SizedBox(
                      width: 64,
                      child: AnimatedSwitcher(
                        duration: Motion.of(context).fast,
                        child: Text(
                          _period(_hour),
                          key: ValueKey(_period(_hour)),
                          textAlign: TextAlign.center,
                          style: AppText.headline.copyWith(color: dl.accent),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.lg),
        DaylightButton(label: 'Done', onPressed: () => Navigator.of(context).pop(_hour * 60 + _minute)),
      ],
    );
  }
}

class _Wheel extends StatelessWidget {
  const _Wheel({
    required this.semanticLabel,
    required this.controller,
    required this.itemExtent,
    required this.count,
    required this.label,
    required this.style,
    required this.onChanged,
  });

  final String semanticLabel;
  final FixedExtentScrollController controller;
  final double itemExtent;
  final int count;
  final String Function(int) label;
  final TextStyle style;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: semanticLabel,
      child: ListWheelScrollView.useDelegate(
        controller: controller,
        itemExtent: itemExtent,
        physics: const FixedExtentScrollPhysics(),
        perspective: 0.004,
        diameterRatio: 1.6,
        overAndUnderCenterOpacity: 0.4,
        onSelectedItemChanged: (i) {
          Haptics.selection();
          onChanged(i % count);
        },
        childDelegate: ListWheelChildLoopingListDelegate(
          children: [for (var i = 0; i < count; i++) Center(child: Text(label(i), style: style))],
        ),
      ),
    );
  }
}
