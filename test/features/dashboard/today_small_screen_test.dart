import 'package:daylight/core/domain/routine_templates.dart';
import 'package:daylight/core/domain/schedule.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/harness.dart';
import 'dashboard_test_app.dart';

/// Smoke tests on a small phone (360x640), dark theme and 1.3 text scale:
/// any RenderFlex overflow fails the test.
void main() {
  late Harness h;
  late DashboardTestApp app;

  setUp(() {
    h = Harness(now: DateTime(2026, 3, 11, 21, 30)); // evening: emphasised reset card
    app = DashboardTestApp(h);
  });

  tearDown(() async {
    await h.dispose();
  });

  Future<void> pumpSmall(WidgetTester tester) =>
      app.pump(tester, mode: ThemeMode.dark, textScale: 1.3, surface: const Size(360, 640));

  Future<void> scrollThrough(WidgetTester tester) async {
    final scrollable = find.byType(Scrollable).first;
    for (var i = 0; i < 8; i++) {
      await tester.drag(scrollable, const Offset(0, -300));
      await tester.pumpAndSettle();
    }
  }

  testDashboard('welcome state fits a small dark screen at 1.3x text', (tester) async {
    await tester.runAsync(
      () => h.profile.get().then((p) => h.profile.update(p.copyWith(displayName: 'Maximiliana Alexandrova-Whitfield'))),
    );
    await pumpSmall(tester);
    expect(find.text('Let\'s shape your day'), findsOneWidget);
    await scrollThrough(tester);
    expect(tester.takeException(), isNull);
  });

  testDashboard('full dashboard fits a small dark screen at 1.3x text', (tester) async {
    await tester.runAsync(() async {
      Future<Habit> habit(String name, HabitSchedule schedule) =>
          h.habits.create(HabitDraft(name: name, icon: 'book', color: 0xFFE8912D, schedule: schedule), isPremium: true);
      final read = await habit('Read twenty pages of a very long novel before bed', const HabitSchedule.daily());
      await habit('Swim', HabitSchedule.weekly(3));
      await h.habits.complete(read.id, h.today);
      await h.tasks.add('Call the dentist about the appointment that was moved twice', h.today);
      await h.tasks.add('Water plants', h.today);
      final morning = await h.routines.createFromTemplate(kRoutineTemplates.first);
      await h.routines.startRun(morning.id, h.today);
      await h.routines.create(
        const RoutineDraft(name: 'An empty custom routine with a long name', icon: 'book', color: 0xFF5B8DEF),
        isPremium: true,
      );
    });
    await pumpSmall(tester);
    expect(find.byKey(const ValueKey('progress-hero')), findsOneWidget);
    expect(find.byKey(const ValueKey('daily-reset-evening')), findsOneWidget);
    await scrollThrough(tester);
    expect(tester.takeException(), isNull);
  });

  testDashboard('quick-add, task edit and streak sheets fit a small screen', (tester) async {
    await tester.runAsync(() => h.tasks.add('Draft email', h.today));
    await pumpSmall(tester);

    await tester.tap(find.byKey(const ValueKey('quick-add-button')));
    await app.settle(tester);
    expect(find.text('New routine'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tapAt(const Offset(180, 20)); // dismiss via the barrier
    await app.settle(tester);

    expect(find.text('Quick add'), findsNothing);
    await tester.ensureVisible(find.text('Draft email'));
    await tester.pumpAndSettle();
    await tester.longPress(find.text('Draft email'));
    await app.settle(tester);
    expect(find.text('Move to tomorrow'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tapAt(const Offset(180, 20));
    await app.settle(tester);

    expect(find.text('Edit task'), findsNothing);
    await tester.ensureVisible(find.byKey(const ValueKey('streak-chip')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('streak-chip')));
    await app.settle(tester);
    expect(find.text('Got it'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testDashboard('routine limit sheet fits a small screen', (tester) async {
    await tester.runAsync(() async {
      for (var i = 0; i < 2; i++) {
        await h.routines.create(RoutineDraft(name: 'Custom $i', icon: 'book', color: 0xFF5B8DEF), isPremium: true);
      }
    });
    await pumpSmall(tester);
    await tester.tap(find.byKey(const ValueKey('quick-add-button')));
    await app.settle(tester);
    await tester.tap(find.text('New routine'));
    await app.settle(tester);
    expect(find.text('Routine limit reached'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
