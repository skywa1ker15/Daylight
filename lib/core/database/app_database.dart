import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import 'tables.dart';

export 'tables.dart';

part 'app_database.g.dart';

/// SQL names of the tables that are synced with the cloud, parents first
/// (so foreign keys are satisfied when applying remote rows).
const List<String> kSyncedTables = [
  'user_profiles',
  'habits',
  'habit_schedule_versions',
  'habit_completions',
  'routines',
  'routine_steps',
  'routine_completions',
  'day_tasks',
  'daily_resets',
];

/// Tables that carry a `user_id` column.
const List<String> _userOwnedTables = [
  'habits',
  'habit_completions',
  'routines',
  'routine_completions',
  'day_tasks',
  'daily_resets',
];

@DriftDatabase(
  tables: [
    UserProfiles,
    Habits,
    HabitScheduleVersions,
    HabitCompletions,
    Routines,
    RoutineSteps,
    RoutineCompletions,
    DayTasks,
    DailyResets,
    SubscriptionCache,
    Preferences,
    SyncQueue,
  ],
)
class AppDatabase extends _$AppDatabase {
  /// Production database stored in the app's documents directory.
  AppDatabase() : super(driftDatabase(name: 'daylight'));

  /// For tests, e.g. `AppDatabase.forTesting(NativeDatabase.memory())`.
  AppDatabase.forTesting(super.e);

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          // Creates all tables and the @TableIndex indexes.
          await m.createAll();
        },
        onUpgrade: (m, from, to) async {
          // Schema v1 is the first release; future versions add steps here.
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );

  /// Re-keys every user-owned row from [from] to [to] (guest → account) and
  /// marks it dirty so it is uploaded on the next sync. Also records the
  /// remote uid on the profile row.
  Future<void> reassignUser(String from, String to) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await transaction(() async {
      for (final table in _userOwnedTables) {
        await customUpdate(
          'UPDATE $table SET user_id = ?, dirty = 1, updated_at = MAX(updated_at, ?) WHERE user_id = ?',
          variables: [Variable.withString(to), Variable.withInt(now), Variable.withString(from)],
          updates: {_tableByName(table)},
        );
      }
      await customUpdate(
        'UPDATE user_profiles SET remote_uid = ?, dirty = 1, updated_at = MAX(updated_at, ?)',
        variables: [Variable.withString(to), Variable.withInt(now)],
        updates: {userProfiles},
      );
      await customUpdate(
        'UPDATE subscription_cache SET user_id = ? WHERE user_id = ?',
        variables: [Variable.withString(to), Variable.withString(from)],
        updates: {subscriptionCache},
      );
    });
  }

  /// Marks every synced row dirty (e.g. after linking an account).
  Future<void> markAllDirty() async {
    await transaction(() async {
      for (final table in kSyncedTables) {
        await customUpdate('UPDATE $table SET dirty = 1', updates: {_tableByName(table)});
      }
    });
  }

  /// Permanently deletes all local user data (account deletion / sign-out
  /// wipe). Preferences are kept unless [includePreferences] is true.
  Future<void> wipeAllData({bool includePreferences = false}) async {
    await transaction(() async {
      for (final table in kSyncedTables.reversed) {
        await customUpdate('DELETE FROM $table', updates: {_tableByName(table)});
      }
      await customUpdate('DELETE FROM sync_queue', updates: {syncQueue});
      await customUpdate('DELETE FROM subscription_cache', updates: {subscriptionCache});
      if (includePreferences) {
        await customUpdate('DELETE FROM preferences', updates: {preferences});
      }
    });
  }

  TableInfo<Table, Object?> _tableByName(String name) =>
      allTables.firstWhere((t) => t.actualTableName == name);

  /// Looks up a table by SQL name.
  TableInfo<Table, Object?> tableByName(String name) => _tableByName(name);
}
