import 'package:daylight/core/domain/dates.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:daylight/features/insights/presentation/widgets/insight_card.dart';
import 'package:daylight/shared/models/models.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/harness.dart';
import 'insights_test_app.dart';

void main() {
  late Harness h;
  late InsightsTestApp app;

  setUp(() {
    h = Harness();
    app = InsightsTestApp(h);
  });
  tearDown(() => h.dispose());

  testInsights('shows a friendly empty state when there is no data', (tester) async {
    await app.pump(tester);
    expect(find.text('Your insights start here'), findsOneWidget);
    expect(find.byType(BarChart), findsNothing);
    expect(find.textContaining('%'), findsNothing);

    await tester.tap(find.text('Create a habit'));
    await tester.pumpAndSettle();
    expect(find.text('stub:/habits/new'), findsOneWidget);
  });

  testInsights('weekly chart values match seeded completions', (tester) async {
    await tester.runAsync(() => seedWeek(h));
    await app.pump(tester);

    final chart = tester.widget<BarChart>(find.byKey(const ValueKey('weekly-activity-chart')));
    final completed = [for (final g in chart.data.barGroups) g.barRods.single.toY];
    final scheduled = [for (final g in chart.data.barGroups) g.barRods.single.backDrawRodData.toY];
    expect(completed, [1, 1, 1, 1, 2, 2, 1]);
    expect(scheduled, [2, 2, 2, 2, 2, 2, 2]);

    // 9 check-ins; rate = 9 / (6 past days * 2 + today's 1 done) = 9/13 → 69%.
    expect(find.text('Check-ins'), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp(r'Completion rate: 69%')),
      findsOneWidget,
    );
    // Current streak belongs to Read (7 days).
    expect(find.bySemanticsLabel(RegExp(r'Current streak: 7 days')), findsOneWidget);
  });

  testInsights('premium sections are locked previews for free users', (tester) async {
    await tester.runAsync(() => seedWeek(h));
    await app.pump(tester);

    expect(find.byKey(const ValueKey('locked-Completion trend')), findsOneWidget);
    expect(find.byKey(const ValueKey('locked-Habit comparison')), findsOneWidget);
    expect(find.byKey(const ValueKey('locked-Weekday consistency')), findsOneWidget);
    expect(find.byKey(const ValueKey('locked-Trends')), findsOneWidget);
    expect(find.byKey(const ValueKey('trend-chart')), findsNothing);
    expect(find.byKey(const ValueKey('insights-comparison')), findsNothing);
    expect(find.byType(LineChart), findsNothing);

    // Locked range pill explains the limit and links to the paywall.
    await tester.tap(find.text('90 days'));
    await tester.pumpAndSettle();
    expect(find.text('Longer history is part of Plus'), findsOneWidget);
    await tester.tap(find.descendant(of: find.byType(GlassSheet), matching: find.text('Unlock with Daylight Plus')));
    await tester.pumpAndSettle();
    expect(find.text('stub:/premium'), findsOneWidget);
  });

  testInsights('free export button opens the paywall instead of exporting', (tester) async {
    await tester.runAsync(() => seedWeek(h));
    await app.pump(tester);
    await tester.tap(find.byKey(const ValueKey('insights-export-button')));
    await tester.pumpAndSettle();
    expect(find.text('stub:/premium'), findsOneWidget);
    expect(app.export.csvCalls, 0);
  });

  testInsights('premium users see extended sections, sorting and range changes', (tester) async {
    await tester.runAsync(() => seedWeek(h));
    await app.pump(tester, premium: true);

    expect(find.byKey(const ValueKey('locked-Completion trend')), findsNothing);
    expect(find.byKey(const ValueKey('trend-chart')), findsOneWidget);
    expect(find.byKey(const ValueKey('insights-comparison')), findsOneWidget);
    expect(find.byKey(const ValueKey('insights-best')), findsOneWidget);
    expect(find.byKey(const ValueKey('insights-trends')), findsOneWidget);
    expect(find.byKey(const ValueKey('insights-weekday-chart')), findsOneWidget);

    // Comparison sorted by rate: Read (100%) before Stretch.
    final readY = tester.getTopLeft(find.byKey(ValueKey('compare-${await _id(tester, h, 'Read')}'))).dy;
    final stretchY = tester.getTopLeft(find.byKey(ValueKey('compare-${await _id(tester, h, 'Stretch')}'))).dy;
    expect(readY, lessThan(stretchY));

    // 30 days → daily points (30).
    var line = tester.widget<LineChart>(find.byKey(const ValueKey('trend-chart')));
    expect(line.data.lineBarsData.single.spots.length, 30);

    await tester.tap(find.text('90 days'));
    await app.settle(tester);
    line = tester.widget<LineChart>(find.byKey(const ValueKey('trend-chart')));
    expect(line.data.lineBarsData.single.spots.length, 13); // 90 days in 7-day buckets
  });

  testInsights('premium export shares the progress report', (tester) async {
    await tester.runAsync(() => seedWeek(h));
    await app.pump(tester, premium: true);
    await tester.tap(find.byKey(const ValueKey('insights-export-button')));
    await app.settle(tester);
    expect(app.export.csvCalls, 1);
    expect(find.text('Progress report ready'), findsOneWidget);
  });

  testInsights('metric explanations open in a sheet', (tester) async {
    await tester.runAsync(() => seedWeek(h));
    await app.pump(tester);
    await tester.tap(find.byKey(ValueKey('info-${MetricInfo.weeklyActivity.name}')));
    await tester.pumpAndSettle();
    expect(find.text('How it\'s calculated'), findsOneWidget);
    expect(find.text(MetricInfo.weeklyActivity.body), findsOneWidget);
    await tester.tap(find.text('Got it'));
    await tester.pumpAndSettle();
    expect(find.text('How it\'s calculated'), findsNothing);

    await tester.tap(find.byKey(ValueKey('info-${MetricInfo.streaks.name}')));
    await tester.pumpAndSettle();
    expect(find.text(MetricInfo.streaks.body), findsOneWidget);
  });

  testInsights('shows the warming-up state with under three days of history', (tester) async {
    await tester.runAsync(() => h.habits.create(
          const HabitDraft(name: 'Walk', icon: 'book', color: 0xFFE8912D),
          isPremium: false,
        ));
    await app.pump(tester);
    expect(find.byKey(const ValueKey('insights-warming-up')), findsOneWidget);
    expect(find.textContaining('day 1 of your history'), findsOneWidget);
    // No fabricated rate.
    expect(find.bySemanticsLabel(RegExp(r'Completion rate: no data yet')), findsOneWidget);
  });

  testInsights('daily reset summary counts this week and links to history', (tester) async {
    await tester.runAsync(() async {
      await seedWeek(h);
      for (final d in [9, 10]) {
        await h.resets.save(DailyReset.draft(
          date: LocalDate(2026, 3, d),
          answers: const ReflectionAnswers(),
          habitsCompleted: 2,
          habitsScheduled: 2,
          routinesCompleted: 0,
          routinesScheduled: 0,
          tasksCompleted: 0,
          tasksTotal: 0,
          completionPercent: d == 9 ? 100 : 80,
        ));
      }
      // Last week's reset is not counted this week.
      await h.resets.save(DailyReset.draft(
        date: LocalDate(2026, 3, 6),
        answers: const ReflectionAnswers(),
        habitsCompleted: 1,
        habitsScheduled: 2,
        routinesCompleted: 0,
        routinesScheduled: 0,
        tasksCompleted: 0,
        tasksTotal: 0,
        completionPercent: 50,
      ));
    });
    await app.pump(tester, mode: ThemeMode.dark);
    expect(find.bySemanticsLabel(RegExp(r'Resets this week: 2')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'Average day completion: 90%')), findsOneWidget);
    expect(find.textContaining('3 reflections saved in total'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('insights-reset-history')));
    await tester.pumpAndSettle();
    expect(find.text('stub:/daily-reset/history'), findsOneWidget);
  });

  for (final premium in [false, true]) {
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      testInsights('lays out on a phone (premium: $premium, $mode)', (tester) async {
        await tester.runAsync(() => seedWeek(h));
        await app.pump(tester, premium: premium, mode: mode, tall: false);
        for (var i = 0; i < 14; i++) {
          await tester.drag(find.byKey(const ValueKey('insights-scroll')), const Offset(0, -500));
          await tester.pumpAndSettle();
        }
        expect(find.byKey(const ValueKey('insights-export')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
}

Future<String> _id(WidgetTester tester, Harness h, String name) async {
  final habits = await tester.runAsync(() => h.habits.watchActive().first);
  return habits!.firstWhere((x) => x.name == name).id;
}
