import 'package:daylight/core/utilities/formatting.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// Frosted sheet with a calm wheel time picker. Returns minutes after
/// midnight, or null when dismissed.
Future<int?> showReminderTimeSheet(BuildContext context, {required String title, required int initialMinutes}) {
  return showGlassSheet<int>(
    context,
    title: title,
    builder: (_) => ReminderTimePicker(initialMinutes: initialMinutes),
  );
}

class ReminderTimePicker extends StatefulWidget {
  const ReminderTimePicker({super.key, required this.initialMinutes});
  final int initialMinutes;

  @override
  State<ReminderTimePicker> createState() => _ReminderTimePickerState();
}

class _ReminderTimePickerState extends State<ReminderTimePicker> {
  static const double _itemExtent = 44;

  late final int _initial = widget.initialMinutes.clamp(0, 24 * 60 - 1);
  late int _hour12 = (_initial ~/ 60) % 12 == 0 ? 12 : (_initial ~/ 60) % 12; // 1..12
  late int _minute = _initial % 60;
  late bool _pm = _initial >= 12 * 60;

  late final FixedExtentScrollController _hours = FixedExtentScrollController(initialItem: _hour12 - 1);
  late final FixedExtentScrollController _minutes = FixedExtentScrollController(initialItem: _minute);
  late final FixedExtentScrollController _period = FixedExtentScrollController(initialItem: _pm ? 1 : 0);

  int get _value => ((_hour12 % 12) + (_pm ? 12 : 0)) * 60 + _minute;

  @override
  void dispose() {
    _hours.dispose();
    _minutes.dispose();
    _period.dispose();
    super.dispose();
  }

  Widget _wheel({
    required String label,
    required FixedExtentScrollController controller,
    required int count,
    required String Function(int) text,
    required ValueChanged<int> onChanged,
    bool looping = false,
  }) {
    final dl = context.dl;
    return Expanded(
      child: Semantics(
        label: label,
        child: ListWheelScrollView.useDelegate(
          controller: controller,
          itemExtent: _itemExtent,
          diameterRatio: 1.6,
          perspective: 0.004,
          physics: const FixedExtentScrollPhysics(),
          onSelectedItemChanged: (i) {
            Haptics.selection();
            onChanged(i);
          },
          childDelegate: looping
              ? ListWheelChildLoopingListDelegate(
                  children: [for (var i = 0; i < count; i++) _item(text(i), dl)],
                )
              : ListWheelChildBuilderDelegate(childCount: count, builder: (_, i) => _item(text(i), dl)),
        ),
      ),
    );
  }

  Widget _item(String text, DaylightTheme dl) => Center(
        child: Text(text, style: AppText.title.copyWith(color: dl.textPrimary, fontSize: 22)),
      );

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: _itemExtent * 4.5,
          child: Stack(
            alignment: Alignment.center,
            children: [
              IgnorePointer(
                child: Container(
                  height: _itemExtent,
                  decoration: BoxDecoration(
                    color: dl.accentSoft,
                    borderRadius: BorderRadius.circular(Radii.sm),
                  ),
                ),
              ),
              Row(
                children: [
                  _wheel(
                    label: 'Hour',
                    controller: _hours,
                    count: 12,
                    looping: true,
                    text: (i) => '${i + 1}',
                    onChanged: (i) => setState(() => _hour12 = i % 12 + 1),
                  ),
                  _wheel(
                    label: 'Minute',
                    controller: _minutes,
                    count: 60,
                    looping: true,
                    text: (i) => i.toString().padLeft(2, '0'),
                    onChanged: (i) => setState(() => _minute = i % 60),
                  ),
                  _wheel(
                    label: 'AM or PM',
                    controller: _period,
                    count: 2,
                    text: (i) => i == 0 ? 'AM' : 'PM',
                    onChanged: (i) => setState(() => _pm = i == 1),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.lg),
        DaylightButton(
          label: 'Save · ${Formatting.minutesTo12h(_value)}',
          onPressed: () {
            Haptics.medium();
            Navigator.of(context).pop(_value);
          },
        ),
        const SizedBox(height: Space.sm),
      ],
    );
  }
}
