import 'package:daylight/core/widgets/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'harness.dart';

ProgressRingPainter _ringPainter(WidgetTester tester) {
  final paint = tester.widgetList<CustomPaint>(
    find.descendant(of: find.byType(ProgressRing), matching: find.byType(CustomPaint)),
  ).firstWhere((p) => p.painter is ProgressRingPainter);
  return paint.painter! as ProgressRingPainter;
}

CheckPainter _checkPainter(WidgetTester tester) {
  final paint = tester.widgetList<CustomPaint>(
    find.descendant(of: find.byType(AnimatedCheck), matching: find.byType(CustomPaint)),
  ).firstWhere((p) => p.painter is CheckPainter);
  return paint.painter! as CheckPainter;
}

void main() {
  group('GlassCard', () {
    testWidgets('renders its child without blur by default', (tester) async {
      await tester.pumpWidget(harness(const GlassCard(child: Text('Morning'))));
      expect(find.text('Morning'), findsOneWidget);
      expect(
        find.descendant(of: find.byType(GlassCard), matching: find.byType(BackdropFilter)),
        findsNothing,
      );
    });

    testWidgets('blur: true adds a BackdropFilter', (tester) async {
      await tester.pumpWidget(harness(const GlassCard(blur: true, child: Text('Hero'))));
      expect(
        find.descendant(of: find.byType(GlassCard), matching: find.byType(BackdropFilter)),
        findsOneWidget,
      );
    });

    testWidgets('onTap fires', (tester) async {
      var taps = 0;
      await tester.pumpWidget(harness(GlassCard(onTap: () => taps++, child: const Text('Tap me'))));
      await tester.tap(find.text('Tap me'));
      await tester.pumpAndSettle();
      expect(taps, 1);
    });
  });

  group('ProgressRing', () {
    testWidgets('animates to its value', (tester) async {
      await tester.pumpWidget(harness(const ProgressRing(value: 0.6, child: Text('60%'))));
      await tester.pump(const Duration(milliseconds: 50));
      final mid = _ringPainter(tester).progress;
      expect(mid, greaterThan(0));
      expect(mid, lessThan(0.6));
      await tester.pumpAndSettle();
      expect(_ringPainter(tester).progress, closeTo(0.6, 1e-9));
      expect(find.text('60%'), findsOneWidget);
    });

    testWidgets('clamps out-of-range values and exposes semantics', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(harness(const ProgressRing(value: 1.7, semanticLabel: 'Today')));
      await tester.pumpAndSettle();
      expect(_ringPainter(tester).progress, 1.0);
      expect(find.bySemanticsLabel('Today'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('reduced motion jumps straight to the value', (tester) async {
      await tester.pumpWidget(harness(const ProgressRing(value: 0.4), reduceMotion: true));
      await tester.pump();
      expect(_ringPainter(tester).progress, closeTo(0.4, 1e-9));
    });
  });

  group('AnimatedCheck', () {
    testWidgets('tap requests the toggled value and animates the fill', (tester) async {
      var checked = false;
      await tester.pumpWidget(
        harness(
          StatefulBuilder(
            builder: (context, setState) => AnimatedCheck(
              checked: checked,
              semanticLabel: 'Drink water',
              onChanged: (v) => setState(() => checked = v),
            ),
          ),
        ),
      );
      expect(_checkPainter(tester).fill, 0);
      await tester.tap(find.byType(AnimatedCheck));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(checked, isTrue);
      final partial = _checkPainter(tester);
      expect(partial.fill, inExclusiveRange(0, 1));
      await tester.pumpAndSettle();
      expect(_checkPainter(tester).fill, 1);
      expect(_checkPainter(tester).stroke, 1);

      await tester.tap(find.byType(AnimatedCheck));
      await tester.pumpAndSettle();
      expect(checked, isFalse);
      expect(_checkPainter(tester).fill, 0);
    });

    testWidgets('reduced motion snaps without animating', (tester) async {
      await tester.pumpWidget(harness(const AnimatedCheck(checked: false), reduceMotion: true));
      await tester.pumpWidget(harness(const AnimatedCheck(checked: true), reduceMotion: true));
      await tester.pump();
      expect(_checkPainter(tester).fill, 1);
    });
  });

  group('StreakBadge', () {
    testWidgets('shows count, pluralised unit and flame', (tester) async {
      await tester.pumpWidget(harness(const StreakBadge(count: 1)));
      expect(find.text('1'), findsOneWidget);
      expect(find.text('day'), findsOneWidget);
      expect(find.byIcon(Icons.local_fire_department_rounded), findsOneWidget);

      await tester.pumpWidget(harness(const StreakBadge(count: 12, unit: 'week')));
      await tester.pumpAndSettle();
      expect(find.text('12'), findsOneWidget);
      expect(find.text('weeks'), findsOneWidget);
    });
  });

  group('DaylightButton', () {
    testWidgets('calls onPressed; disabled and loading ignore taps', (tester) async {
      var presses = 0;
      await tester.pumpWidget(harness(DaylightButton(label: 'Save', onPressed: () => presses++)));
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(presses, 1);

      await tester.pumpWidget(harness(const DaylightButton(label: 'Save', onPressed: null)));
      await tester.tap(find.text('Save'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(presses, 1);

      await tester.pumpWidget(
        harness(DaylightButton(label: 'Save', loading: true, onPressed: () => presses++)),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(find.byType(DaylightButton));
      await tester.pump(const Duration(milliseconds: 300));
      expect(presses, 1);
    });
  });

  group('SegmentedPills', () {
    testWidgets('selects segments and reports locked taps', (tester) async {
      var selected = 7;
      int? locked;
      await tester.pumpWidget(
        harness(
          StatefulBuilder(
            builder: (context, setState) => SizedBox(
              width: 300,
              child: SegmentedPills<int>(
                segments: const [
                  PillSegment(value: 7, label: '7D'),
                  PillSegment(value: 30, label: '30D'),
                  PillSegment(value: 90, label: '90D', locked: true),
                ],
                selected: selected,
                onChanged: (v) => setState(() => selected = v),
                onLockedTap: (v) => locked = v,
              ),
            ),
          ),
        ),
      );
      final before = tester.getCenter(find.byKey(const ValueKey('segmented-pills-indicator')));
      await tester.tap(find.text('30D'));
      await tester.pumpAndSettle();
      expect(selected, 30);
      final after = tester.getCenter(find.byKey(const ValueKey('segmented-pills-indicator')));
      expect(after.dx, greaterThan(before.dx));

      await tester.tap(find.text('90D'));
      await tester.pumpAndSettle();
      expect(selected, 30);
      expect(locked, 90);
    });
  });

  group('EmptyState', () {
    testWidgets('shows title, message and action', (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        harness(
          EmptyState(
            icon: Icons.task_alt_rounded,
            title: 'No habits yet',
            message: 'Start with one small habit.',
            actionLabel: 'Add habit',
            onAction: () => tapped = true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('No habits yet'), findsOneWidget);
      expect(find.text('Start with one small habit.'), findsOneWidget);
      await tester.tap(find.text('Add habit'));
      await tester.pumpAndSettle();
      expect(tapped, isTrue);
    });
  });

  group('confirm()', () {
    Future<bool?> openAndChoose(WidgetTester tester, String choice) async {
      bool? result;
      await tester.pumpWidget(
        harness(
          Builder(
            builder: (context) => DaylightButton(
              label: 'Delete',
              expand: false,
              onPressed: () async {
                result = await confirm(
                  context,
                  title: 'Delete habit?',
                  message: 'History stays private.',
                  confirmLabel: 'Delete',
                  destructive: true,
                );
              },
            ),
          ),
        ),
      );
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Delete habit?'), findsOneWidget);
      await tester.tap(find.text(choice).last);
      await tester.pumpAndSettle();
      return result;
    }

    testWidgets('resolves true on confirm', (tester) async {
      expect(await openAndChoose(tester, 'Delete'), isTrue);
    });

    testWidgets('resolves false on cancel', (tester) async {
      expect(await openAndChoose(tester, 'Cancel'), isFalse);
    });
  });

  group('DaylightSwitchTile', () {
    testWidgets('row tap toggles; locked shows Plus badge', (tester) async {
      var value = false;
      var lockedTaps = 0;
      await tester.pumpWidget(
        harness(
          StatefulBuilder(
            builder: (context, setState) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DaylightSwitchTile(
                  title: 'Morning reminder',
                  value: value,
                  onChanged: (v) => setState(() => value = v),
                ),
                DaylightSwitchTile(
                  title: 'Streak guard',
                  value: false,
                  onChanged: (_) {},
                  locked: true,
                  onLockedTap: () => lockedTaps++,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.tap(find.text('Morning reminder'));
      await tester.pumpAndSettle();
      expect(value, isTrue);
      expect(find.byType(PremiumBadge), findsOneWidget);
      await tester.tap(find.text('Streak guard'));
      expect(lockedTaps, 1);
    });
  });

  group('HabitIcons', () {
    test('every required key maps to an icon and unknown keys fall back', () {
      const keys = [
        'sun', 'moon', 'book', 'dumbbell', 'water', 'bed', 'run', 'meditate', 'journal',
        'check', 'star', 'heart', 'leaf', 'focus', 'coffee', 'music', 'code', 'walk',
        'sleep', 'broom', 'target', 'timer', 'sparkle', 'brain',
      ];
      for (final key in keys) {
        expect(kHabitIcons.containsKey(key), isTrue, reason: key);
      }
      expect(kHabitIcons.length, keys.length);
      expect(iconFor('nope'), Icons.check_circle_rounded);
      expect(HabitIcons.iconFor(null), Icons.check_circle_rounded);
      expect(iconFor('water'), Icons.water_drop_rounded);
    });

    test('eight opaque, distinct colour presets', () {
      expect(kHabitColors.length, 8);
      expect(kHabitColors.toSet().length, 8);
      for (final c in kHabitColors) {
        expect(c >> 24, 0xFF);
      }
      expect(HabitIcons.colorName(kHabitColors[4]), 'Ocean');
    });

    testWidgets('icon picker reports keys', (tester) async {
      String? picked;
      await tester.pumpWidget(
        harness(
          SingleChildScrollView(
            child: HabitIconPicker(selectedKey: 'sun', onChanged: (k) => picked = k),
          ),
        ),
      );
      await tester.tap(find.byIcon(Icons.water_drop_rounded));
      expect(picked, 'water');
    });
  });

  group('Motion', () {
    testWidgets('durations collapse to zero under reduced motion', (tester) async {
      late Motion normal;
      late Motion reduced;
      await tester.pumpWidget(harness(Builder(builder: (c) {
        normal = Motion.of(c);
        return const SizedBox();
      })));
      await tester.pumpWidget(harness(reduceMotion: true, Builder(builder: (c) {
        reduced = Motion.of(c);
        return const SizedBox();
      })));
      expect(normal.medium, Motion.mediumBase);
      expect(normal.reduced, isFalse);
      expect(reduced.reduced, isTrue);
      expect(reduced.fast, Duration.zero);
      expect(reduced.medium, Duration.zero);
      expect(reduced.emphasized, Duration.zero);
      expect(reduced.scale(const Duration(seconds: 1)), Duration.zero);
    });
  });
}
