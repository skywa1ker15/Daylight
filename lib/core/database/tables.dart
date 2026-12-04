import 'package:drift/drift.dart';

/// Columns shared by every synced table.
mixin SyncColumns on Table {
  /// UTC milliseconds of the last local or remote modification.
  IntColumn get updatedAt => integer()();

  /// Tombstone: UTC milliseconds of deletion, null while alive.
  IntColumn get deletedAt => integer().nullable()();

  /// True while the row has local changes not yet uploaded.
  BoolColumn get dirty => boolean().withDefault(const Constant(true))();
}

@DataClassName('UserProfileRow')
class UserProfiles extends Table {
  TextColumn get id => text()();
  TextColumn get remoteUid => text().nullable()();
  TextColumn get displayName => text().nullable()();
  TextColumn get email => text().nullable()();
  IntColumn get createdAt => integer()();
  TextColumn get preferredTheme => text().withDefault(const Constant('system'))();
  TextColumn get timezone => text().withDefault(const Constant('UTC'))();
  BoolColumn get onboardingCompleted => boolean().withDefault(const Constant(false))();
  TextColumn get goals => text().withDefault(const Constant('[]'))();
  TextColumn get interests => text().withDefault(const Constant('[]'))();
  IntColumn get morningMinutes => integer().withDefault(const Constant(420))();
  IntColumn get eveningMinutes => integer().withDefault(const Constant(1260))();
  TextColumn get accentKey => text().withDefault(const Constant('amber'))();
  IntColumn get updatedAt => integer()();
  BoolColumn get dirty => boolean().withDefault(const Constant(true))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('HabitRow')
@TableIndex(name: 'idx_habits_sort', columns: {#archivedAt, #sortOrder})
class Habits extends Table with SyncColumns {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get name => text()();
  TextColumn get description => text().nullable()();
  TextColumn get icon => text()();
  IntColumn get color => integer()();
  TextColumn get scheduleType => text()();
  IntColumn get weekdayMask => integer()();
  IntColumn get weeklyTarget => integer()();
  IntColumn get reminderMinutes => integer().nullable()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  IntColumn get createdAt => integer()();
  IntColumn get archivedAt => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('HabitScheduleVersionRow')
@TableIndex(name: 'idx_schedule_versions_habit', columns: {#habitId, #effectiveFrom})
class HabitScheduleVersions extends Table with SyncColumns {
  TextColumn get id => text()();
  TextColumn get habitId => text().references(Habits, #id, onDelete: KeyAction.cascade)();
  TextColumn get effectiveFrom => text()();
  TextColumn get scheduleType => text()();
  IntColumn get weekdayMask => integer()();
  IntColumn get weeklyTarget => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('HabitCompletionRow')
@TableIndex(name: 'idx_habit_completions_date', columns: {#localDate})
class HabitCompletions extends Table with SyncColumns {
  TextColumn get id => text()();
  TextColumn get habitId => text().references(Habits, #id, onDelete: KeyAction.cascade)();
  TextColumn get userId => text()();
  TextColumn get localDate => text()();
  IntColumn get completedAt => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<Set<Column<Object>>> get uniqueKeys => [
        {habitId, localDate},
      ];
}

@DataClassName('RoutineRow')
@TableIndex(name: 'idx_routines_sort', columns: {#archivedAt, #sortOrder})
class Routines extends Table with SyncColumns {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get name => text()();
  TextColumn get description => text().nullable()();
  TextColumn get icon => text()();
  IntColumn get color => integer()();
  TextColumn get templateKey => text().nullable()();
  TextColumn get timeOfDay => text().withDefault(const Constant('anytime'))();
  TextColumn get scheduleType => text()();
  IntColumn get weekdayMask => integer()();
  IntColumn get reminderMinutes => integer().nullable()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  IntColumn get createdAt => integer()();
  IntColumn get archivedAt => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('RoutineStepRow')
@TableIndex(name: 'idx_routine_steps_position', columns: {#routineId, #position})
class RoutineSteps extends Table with SyncColumns {
  TextColumn get id => text()();
  TextColumn get routineId => text().references(Routines, #id, onDelete: KeyAction.cascade)();
  TextColumn get title => text()();
  TextColumn get description => text().nullable()();
  IntColumn get position => integer()();
  IntColumn get durationMinutes => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('RoutineCompletionRow')
@TableIndex(name: 'idx_routine_completions_date', columns: {#routineId, #localDate})
class RoutineCompletions extends Table with SyncColumns {
  TextColumn get id => text()();
  TextColumn get routineId => text().references(Routines, #id, onDelete: KeyAction.cascade)();
  TextColumn get userId => text()();
  TextColumn get localDate => text()();
  IntColumn get startedAt => integer()();
  IntColumn get completedAt => integer().nullable()();
  TextColumn get completedStepIds => text().withDefault(const Constant('[]'))();
  IntColumn get totalSteps => integer()();
  TextColumn get status => text()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('DayTaskRow')
@TableIndex(name: 'idx_day_tasks_date', columns: {#localDate})
class DayTasks extends Table with SyncColumns {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get title => text()();
  TextColumn get localDate => text()();
  IntColumn get completedAt => integer().nullable()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  IntColumn get createdAt => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('DailyResetRow')
class DailyResets extends Table with SyncColumns {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get localDate => text().unique()();
  TextColumn get reflectionAnswers => text().withDefault(const Constant('{}'))();
  IntColumn get habitsCompleted => integer()();
  IntColumn get habitsScheduled => integer()();
  IntColumn get routinesCompleted => integer()();
  IntColumn get routinesScheduled => integer()();
  IntColumn get tasksCompleted => integer()();
  IntColumn get tasksTotal => integer()();
  IntColumn get completionPercent => integer()();
  IntColumn get completedAt => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('SubscriptionCacheRow')
class SubscriptionCache extends Table {
  TextColumn get userId => text()();
  TextColumn get productId => text()();

  /// SHA-256 hex of the purchase token — never the raw token.
  TextColumn get purchaseTokenReference => text()();
  TextColumn get status => text()();
  IntColumn get expiryDate => integer().nullable()();
  IntColumn get lastVerifiedAt => integer()();

  @override
  String get tableName => 'subscription_cache';

  @override
  Set<Column<Object>> get primaryKey => {userId};
}

@DataClassName('PreferenceRow')
class Preferences extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

@DataClassName('SyncQueueRow')
class SyncQueue extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get entityTable => text()();
  TextColumn get entityId => text()();
  IntColumn get createdAt => integer()();
  IntColumn get attempts => integer().withDefault(const Constant(0))();
  TextColumn get lastError => text().nullable()();

  /// Earliest UTC ms the item may be retried (exponential backoff).
  IntColumn get nextAttemptAt => integer().nullable()();

  @override
  String get tableName => 'sync_queue';

  @override
  List<Set<Column<Object>>> get uniqueKeys => [
        {entityTable, entityId},
      ];
}
