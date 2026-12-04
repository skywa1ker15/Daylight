import 'package:daylight/core/database/app_database.dart';
import 'package:daylight/core/domain/dates.dart';
import 'package:daylight/core/sync/sync_engine.dart';
import 'package:daylight/shared/repositories/repositories.dart';

import '../core/database/test_database.dart';

/// Repositories over an in-memory database with a controllable clock.
class Harness {
  Harness({DateTime? now, RemoteSyncGateway? gateway})
      : db = newTestDatabase(),
        clock = FixedClock(now ?? DateTime(2026, 3, 11, 9)) {
    sync = SyncEngine(db, gateway, clock, autoSync: false);
    habits = HabitRepository(db, clock, sync);
    routines = RoutineRepository(db, clock, sync);
    tasks = TaskRepository(db, clock, sync);
    resets = DailyResetRepository(db, clock, sync);
    profile = ProfileRepository(db, clock, sync);
    prefs = PreferencesRepository(db, clock, sync);
  }

  final AppDatabase db;
  final FixedClock clock;
  late final SyncEngine sync;
  late final HabitRepository habits;
  late final RoutineRepository routines;
  late final TaskRepository tasks;
  late final DailyResetRepository resets;
  late final ProfileRepository profile;
  late final PreferencesRepository prefs;

  LocalDate get today => LocalDate.today(clock);

  void advanceDays(int n) => clock.advance(Duration(days: n));

  Future<Set<String>> queued(String table) async {
    final rows = await (db.select(db.syncQueue)..where((q) => q.entityTable.equals(table))).get();
    return rows.map((r) => r.entityId).toSet();
  }

  Future<void> dispose() async {
    sync.dispose();
    await db.close();
  }
}
