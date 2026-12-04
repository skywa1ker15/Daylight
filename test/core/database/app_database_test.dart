import 'package:daylight/core/database/app_database.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart' show SqliteException;
import 'package:flutter_test/flutter_test.dart';

import 'test_database.dart';

void main() {
  late AppDatabase db;

  setUp(() => db = newTestDatabase());
  tearDown(() => db.close());

  Future<void> insertHabit(String id, {String userId = 'local'}) => db.into(db.habits).insert(HabitsCompanion.insert(
        id: id,
        userId: userId,
        name: 'Read',
        icon: 'book',
        color: 0xFF000000,
        scheduleType: 'daily',
        weekdayMask: 127,
        weeklyTarget: 7,
        createdAt: 1,
        updatedAt: 1,
      ));

  Future<void> insertCompletion(String id, String habitId, String date) =>
      db.into(db.habitCompletions).insert(HabitCompletionsCompanion.insert(
            id: id,
            habitId: habitId,
            userId: 'local',
            localDate: date,
            completedAt: 1,
            updatedAt: 1,
          ));

  test('creates all tables and indexes', () async {
    final rows = await db.customSelect("SELECT name, type FROM sqlite_master WHERE type IN ('table','index')").get();
    final names = rows.map((r) => r.read<String>('name')).toSet();
    for (final t in [
      'user_profiles',
      'habits',
      'habit_schedule_versions',
      'habit_completions',
      'routines',
      'routine_steps',
      'routine_completions',
      'day_tasks',
      'daily_resets',
      'subscription_cache',
      'preferences',
      'sync_queue',
    ]) {
      expect(names, contains(t));
    }
    for (final i in [
      'idx_schedule_versions_habit',
      'idx_habit_completions_date',
      'idx_routine_steps_position',
      'idx_routine_completions_date',
      'idx_day_tasks_date',
    ]) {
      expect(names, contains(i));
    }
  });

  test('foreign keys are enforced', () async {
    final fk = await db.customSelect('PRAGMA foreign_keys').getSingle();
    expect(fk.read<int>('foreign_keys'), 1);
    expect(() => insertCompletion('c1', 'missing-habit', '2026-03-01'), throwsA(isA<SqliteException>()));
  });

  test('UNIQUE(habitId, localDate) on completions', () async {
    await insertHabit('h1');
    await insertCompletion('c1', 'h1', '2026-03-01');
    expect(() => insertCompletion('c2', 'h1', '2026-03-01'), throwsA(isA<SqliteException>()));
    await insertCompletion('c3', 'h1', '2026-03-02');
  });

  test('UNIQUE localDate on daily resets', () async {
    DailyResetsCompanion reset(String id) => DailyResetsCompanion.insert(
          id: id,
          userId: 'local',
          localDate: '2026-03-01',
          habitsCompleted: 0,
          habitsScheduled: 0,
          routinesCompleted: 0,
          routinesScheduled: 0,
          tasksCompleted: 0,
          tasksTotal: 0,
          completionPercent: 0,
          completedAt: 1,
          updatedAt: 1,
        );
    await db.into(db.dailyResets).insert(reset('r1'));
    expect(() => db.into(db.dailyResets).insert(reset('r2')), throwsA(isA<SqliteException>()));
  });

  test('UNIQUE(entityTable, entityId) on sync queue', () async {
    final item = SyncQueueCompanion.insert(entityTable: 'habits', entityId: 'h1', createdAt: 1);
    await db.into(db.syncQueue).insert(item);
    expect(() => db.into(db.syncQueue).insert(item), throwsA(isA<SqliteException>()));
  });

  test('deleting a habit row cascades to children', () async {
    await insertHabit('h1');
    await insertCompletion('c1', 'h1', '2026-03-01');
    await (db.delete(db.habits)..where((h) => h.id.equals('h1'))).go();
    expect(await db.select(db.habitCompletions).get(), isEmpty);
  });

  test('defaults: dirty = true, profile defaults', () async {
    await insertHabit('h1');
    final h = await db.select(db.habits).getSingle();
    expect(h.dirty, isTrue);
    expect(h.deletedAt, isNull);
    await db.into(db.userProfiles).insert(UserProfilesCompanion.insert(id: 'local', createdAt: 1, updatedAt: 1));
    final p = await db.select(db.userProfiles).getSingle();
    expect(p.morningMinutes, 420);
    expect(p.eveningMinutes, 1260);
    expect(p.accentKey, 'amber');
    expect(p.preferredTheme, 'system');
    expect(p.onboardingCompleted, isFalse);
  });

  test('reassignUser re-keys rows and marks them dirty', () async {
    await db.into(db.userProfiles).insert(UserProfilesCompanion.insert(id: 'local', createdAt: 1, updatedAt: 1));
    await insertHabit('h1');
    await insertHabit('h2', userId: 'someone-else');
    await (db.update(db.habits)).write(const HabitsCompanion(dirty: Value(false)));
    await db.reassignUser('local', 'uid-123');
    final habits = {for (final h in await db.select(db.habits).get()) h.id: h};
    expect(habits['h1']!.userId, 'uid-123');
    expect(habits['h1']!.dirty, isTrue);
    expect(habits['h2']!.userId, 'someone-else');
    expect((await db.select(db.userProfiles).getSingle()).remoteUid, 'uid-123');
  });

  test('markAllDirty and wipeAllData', () async {
    await insertHabit('h1');
    await (db.update(db.habits)).write(const HabitsCompanion(dirty: Value(false)));
    await db.markAllDirty();
    expect((await db.select(db.habits).getSingle()).dirty, isTrue);
    await db.into(db.preferences).insert(PreferencesCompanion.insert(key: 'k', value: 'v'));
    await db.wipeAllData();
    expect(await db.select(db.habits).get(), isEmpty);
    expect(await db.select(db.preferences).get(), hasLength(1));
    await db.wipeAllData(includePreferences: true);
    expect(await db.select(db.preferences).get(), isEmpty);
  });
}
