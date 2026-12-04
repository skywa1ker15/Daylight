import 'package:daylight/core/domain/routine_templates.dart';
import 'package:daylight/core/services/service_providers.dart';
import 'package:daylight/features/insights/application/insights_controller.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/services/fakes.dart';
import '../../shared/harness.dart';
import 'insights_test_app.dart';

void main() {
  late Harness h;
  late FakeExportService export;

  setUp(() {
    h = Harness();
    export = FakeExportService();
  });
  tearDown(() => h.dispose());

  ProviderContainer container({required bool premium}) {
    export.premium = premium;
    final c = ProviderContainer(overrides: [
      databaseProvider.overrideWithValue(h.db),
      clockProvider.overrideWithValue(h.clock),
      premiumProvider.overrideWithValue(premium),
      exportServiceProvider.overrideWithValue(export),
    ]);
    addTearDown(c.dispose);
    return c;
  }

  Future<InsightsView> load(ProviderContainer c) async {
    final sub = c.listen(insightsViewProvider, (_, _) {});
    addTearDown(sub.close);
    for (var i = 0; i < 50; i++) {
      final v = c.read(insightsViewProvider);
      if (v.hasValue) return v.requireValue;
      if (v.hasError) throw v.error!;
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    fail('insights never loaded');
  }

  test('builds the view from stored habits, routines and names', () async {
    final seeded = await seedWeek(h);
    final routine = await h.routines.createFromTemplate(kRoutineTemplates.first);
    final run = await h.routines.startRun(routine.id, h.today);
    await h.routines.completeRun(run.id, markRemainingDone: true);

    final c = container(premium: false);
    final v = await load(c);
    expect(v.habitCount, 2);
    expect(v.habitMeta[seeded.read.id]!.name, 'Read');
    expect([for (final d in v.week.activity) d.completed], [1, 1, 1, 1, 2, 2, 1]);
    expect(v.week.totalCompletions, 9);
    expect(v.routineCount, 1);
    expect(v.weekRoutineRate.completed, 1);
    expect(v.extended, isNull);
  });

  test('premium view follows the selected range', () async {
    await seedWeek(h);
    final c = container(premium: true);
    var v = await load(c);
    expect(v.extended!.windowDays, 30);
    c.read(insightsRangeProvider.notifier).select(InsightsRange.year);
    v = await load(c);
    expect(v.range, InsightsRange.year);
    expect(v.extended!.windowDays, 365);
    expect(v.trend!.days, 365);
  });

  test('export requires premium and never calls the service for free users', () async {
    final free = container(premium: false);
    expect(await free.read(insightsControllerProvider).exportReport(), ExportOutcome.requiresPremium);
    expect(export.csvCalls, 0);
  });

  test('premium export shares the CSV report', () async {
    final c = container(premium: true);
    expect(await c.read(insightsControllerProvider).exportReport(), ExportOutcome.shared);
    expect(export.csvCalls, 1);
  });

  test('archived habits stay in history but not in the active count', () async {
    final seeded = await seedWeek(h);
    await h.habits.archive(seeded.stretch.id);
    final v = await load(container(premium: false));
    expect(v.habitCount, 1);
    expect(v.habitMeta[seeded.stretch.id]!.archived, isTrue);
    expect(v.week.totalCompletions, 9);
  });
}
