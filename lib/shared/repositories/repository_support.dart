import 'dart:async';

import 'package:drift/drift.dart';

import '../../core/database/app_database.dart';
import '../../core/domain/dates.dart';
import '../../core/domain/schedule.dart';
import '../../core/utilities/ids.dart';

/// Emits [load]'s result immediately and again after every write to any of
/// [tables]. Bursts of updates are coalesced: at most one load runs at a time
/// and one more is scheduled if writes happened meanwhile, so the last
/// emitted value always reflects the latest data.
Stream<T> watchTables<T>(
  AppDatabase db,
  Set<ResultSetImplementation<dynamic, dynamic>> tables,
  Future<T> Function() load,
) {
  late final StreamController<T> controller;
  StreamSubscription<Set<TableUpdate>>? updates;
  var running = false;
  var rerun = false;

  Future<void> run() async {
    if (running) {
      rerun = true;
      return;
    }
    running = true;
    try {
      do {
        rerun = false;
        final value = await load();
        if (controller.isClosed) return;
        controller.add(value);
      } while (rerun);
    } on Object catch (e, st) {
      if (!controller.isClosed) controller.addError(e, st);
    } finally {
      running = false;
    }
  }

  controller = StreamController<T>(
    onListen: () {
      // Subscribe before the first load so no write can be missed.
      updates = db.tableUpdates(TableUpdateQuery.onAllTables(tables)).listen((_) => run());
      run();
    },
    onCancel: () async {
      await updates?.cancel();
      await controller.close();
    },
  );
  return controller.stream;
}

/// The id new rows should be owned by: the linked account uid, or `local`.
Future<String> currentOwnerId(AppDatabase db) async {
  final row = await (db.select(db.userProfiles)..where((p) => p.id.equals(kLocalUserId))).getSingleOrNull();
  return row?.remoteUid ?? kLocalUserId;
}

DateTime instant(int ms) => DateTime.fromMillisecondsSinceEpoch(ms);
DateTime? instantOrNull(int? ms) => ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);

HabitSchedule scheduleFromColumns(String type, int mask, int weeklyTarget) =>
    HabitSchedule.fromMask(type: ScheduleType.fromName(type), weekdayMask: mask, weeklyTarget: weeklyTarget);

LocalDate parseDate(String iso) => LocalDate.parse(iso);
