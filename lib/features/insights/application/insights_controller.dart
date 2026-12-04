import 'package:daylight/core/services/service_providers.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'insights_logic.dart';

export 'insights_logic.dart';

/// Selected Daylight Plus window (30 / 90 / 365 days).
final insightsRangeProvider = NotifierProvider<InsightsRangeNotifier, InsightsRange>(InsightsRangeNotifier.new);

class InsightsRangeNotifier extends Notifier<InsightsRange> {
  @override
  InsightsRange build() => InsightsRange.month;

  void select(InsightsRange range) => state = range;
}

/// Sort order of the detailed habit comparison.
final comparisonSortProvider = NotifierProvider<ComparisonSortNotifier, ComparisonSort>(ComparisonSortNotifier.new);

class ComparisonSortNotifier extends Notifier<ComparisonSort> {
  @override
  ComparisonSort build() => ComparisonSort.rate;

  void select(ComparisonSort sort) => state = sort;
}

/// Names, colours and icons for habits (active + archived) and routines.
final _habitMetaProvider = Provider<AsyncValue<Map<String, ItemMeta>>>((ref) {
  final active = ref.watch(activeHabitsProvider);
  final archived = ref.watch(archivedHabitsProvider);
  for (final v in [active, archived]) {
    if (v.hasError) return AsyncError(v.error!, v.stackTrace ?? StackTrace.empty);
  }
  if (!active.hasValue || !archived.hasValue) return const AsyncLoading();
  return AsyncData({
    for (final h in active.requireValue) h.id: ItemMeta(name: h.name, color: h.color, icon: h.icon),
    for (final h in archived.requireValue)
      h.id: ItemMeta(name: h.name, color: h.color, icon: h.icon, archived: true),
  });
});

final _routineMetaProvider = Provider<AsyncValue<Map<String, ItemMeta>>>((ref) {
  return ref.watch(routinesProvider).whenData(
        (routines) => {for (final r in routines) r.id: ItemMeta(name: r.name, color: r.color, icon: r.icon)},
      );
});

/// Everything the insights screen shows, from real stored data. Loading until
/// every source has emitted; surfaces the first error.
final insightsViewProvider = Provider<AsyncValue<InsightsView>>((ref) {
  final today = ref.watch(todayProvider);
  final premium = ref.watch(premiumProvider);
  final range = ref.watch(insightsRangeProvider);
  final habits = ref.watch(habitHistoriesProvider);
  final routines = ref.watch(routineHistoriesProvider);
  final resets = ref.watch(dailyResetHistoryProvider);
  final habitMeta = ref.watch(_habitMetaProvider);
  final routineMeta = ref.watch(_routineMetaProvider);
  final sources = <AsyncValue<Object?>>[habits, routines, resets, habitMeta, routineMeta];
  for (final s in sources) {
    if (s.hasError) return AsyncError(s.error!, s.stackTrace ?? StackTrace.empty);
  }
  if (sources.any((s) => !s.hasValue)) return const AsyncLoading();
  return AsyncData(InsightsLogic.build(
    today: today,
    habits: habits.requireValue,
    routines: routines.requireValue,
    resets: resets.requireValue,
    habitMeta: habitMeta.requireValue,
    routineMeta: routineMeta.requireValue,
    premium: premium,
    range: range,
  ));
});

/// Outcome of a progress-report export, for the UI to present.
enum ExportOutcome { shared, dismissed, requiresPremium }

final insightsControllerProvider = Provider<InsightsController>(InsightsController.new);

class InsightsController {
  InsightsController(this._ref);

  final Ref _ref;

  /// Re-subscribes every data source (used by the error state's retry).
  void retry() {
    _ref.invalidate(habitHistoriesProvider);
    _ref.invalidate(routineHistoriesProvider);
    _ref.invalidate(dailyResetHistoryProvider);
    _ref.invalidate(activeHabitsProvider);
    _ref.invalidate(archivedHabitsProvider);
    _ref.invalidate(routinesProvider);
  }

  /// Exports the CSV progress report and opens the share sheet. Free users
  /// get [ExportOutcome.requiresPremium] (the service enforces it too).
  /// Throws [ExportException] with a user-facing message on failure.
  Future<ExportOutcome> exportReport() async {
    if (!_ref.read(premiumProvider)) return ExportOutcome.requiresPremium;
    try {
      final result = await _ref.read(exportServiceProvider).exportProgressReportCsv();
      return result.shared ? ExportOutcome.shared : ExportOutcome.dismissed;
    } on ExportException catch (e) {
      if (e.requiresPremium) return ExportOutcome.requiresPremium;
      rethrow;
    }
  }
}
