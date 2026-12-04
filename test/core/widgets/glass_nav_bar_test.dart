import 'package:daylight/core/widgets/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'harness.dart';

void main() {
  Widget bar({required int index, required ValueChanged<int> onTap, bool reduce = false}) {
    Haptics.enabled = false;
    return MaterialApp(
      theme: AppTheme.light(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
        child: child!,
      ),
      home: Scaffold(
        extendBody: true,
        body: const SizedBox.expand(),
        bottomNavigationBar: GlassNavBar(currentIndex: index, onTap: onTap),
      ),
    );
  }

  testWidgets('shows five labelled destinations', (tester) async {
    await tester.pumpWidget(bar(index: 0, onTap: (_) {}));
    for (final label in ['Today', 'Habits', 'Routines', 'Insights', 'Profile']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(
      find.descendant(of: find.byType(GlassNavBar), matching: find.byType(BackdropFilter)),
      findsOneWidget,
    );
  });

  testWidgets('tapping switches tab and the indicator slides', (tester) async {
    var index = 0;
    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) => bar(index: index, onTap: (i) => setState(() => index = i)),
      ),
    );
    final indicator = find.byKey(const ValueKey('glass-nav-indicator'));
    final start = tester.getCenter(indicator).dx;

    await tester.tap(find.text('Routines'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(index, 2);
    final midway = tester.getCenter(indicator).dx;
    expect(midway, greaterThan(start));

    await tester.pumpAndSettle();
    final end = tester.getCenter(indicator).dx;
    expect(end, greaterThan(midway));
    // Indicator sits under the Routines item.
    expect(end, closeTo(tester.getCenter(find.text('Routines')).dx, 1));
  });

  testWidgets('exposes selected state to accessibility', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(bar(index: 3, onTap: (_) {}));
    expect(
      tester.getSemantics(find.text('Insights')),
      matchesSemantics(label: 'Insights', isButton: true, isSelected: true, hasSelectedState: true, hasTapAction: true),
    );
    handle.dispose();
  });

  testWidgets('reduced motion moves the indicator instantly', (tester) async {
    var index = 0;
    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) =>
            bar(index: index, reduce: true, onTap: (i) => setState(() => index = i)),
      ),
    );
    await tester.tap(find.text('Profile'));
    await tester.pump();
    await tester.pump();
    final indicatorX = tester.getCenter(find.byKey(const ValueKey('glass-nav-indicator'))).dx;
    expect(indicatorX, closeTo(tester.getCenter(find.text('Profile')).dx, 1));
  });

  testWidgets('harness smoke', (tester) async {
    await tester.pumpWidget(harness(const SizedBox()));
    expect(find.byType(SizedBox), findsWidgets);
  });
}
