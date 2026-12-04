import 'package:drift/drift.dart';

import '../database/app_database.dart';

/// JSON value serializer for sync payloads: tolerant of `num`/`bool`/`int`
/// variations produced by remote stores.
class SyncValueSerializer extends ValueSerializer {
  const SyncValueSerializer();

  @override
  T fromJson<T>(dynamic json) {
    final probe = <T>[];
    if (probe is List<int?>) {
      if (json == null) return null as T;
      if (json is num) return json.toInt() as T;
      if (json is String) return int.parse(json) as T;
    }
    if (probe is List<bool?>) {
      if (json == null) return null as T;
      if (json is bool) return json as T;
      if (json is num) return (json != 0) as T;
    }
    if (probe is List<String?>) {
      if (json == null) return null as T;
      return json.toString() as T;
    }
    return json as T;
  }

  @override
  dynamic toJson<T>(T value) => value;
}

/// Local sync metadata of one row.
class LocalRowMeta {
  const LocalRowMeta({required this.updatedAt, required this.dirty});
  final int updatedAt;
  final bool dirty;
}

/// (De)serialisation and storage access for one synced table.
///
/// JSON keys are the camelCase Dart field names (e.g. `habitId`,
/// `updatedAt`); the local-only `dirty` flag is never sent.
class SyncTableCodec<T extends Table, D extends DataClass> {
  SyncTableCodec({
    required this.db,
    required this.table,
    required this.fromJson,
    required this.toJson,
    this.naturalKey = const [],
  });

  final AppDatabase db;
  final TableInfo<T, D> table;
  final D Function(Map<String, dynamic> json, {ValueSerializer? serializer}) fromJson;
  final Map<String, dynamic> Function(D row, {ValueSerializer? serializer}) toJson;

  /// Dart field names forming a UNIQUE key besides `id` (e.g. habitId +
  /// localDate). Used to resolve conflicts between rows created on two
  /// devices for the same natural entity.
  final List<String> naturalKey;

  static const SyncValueSerializer serializer = SyncValueSerializer();

  String get name => table.actualTableName;

  GeneratedColumn<String> get _idColumn => table.columnsByName['id']! as GeneratedColumn<String>;

  Future<D?> _row(String id) =>
      (db.select(table)..where((_) => _idColumn.equals(id))).getSingleOrNull();

  /// Full JSON of the row (tombstones included), or null if it doesn't exist.
  Future<Map<String, Object?>?> loadJson(String id) async {
    final row = await _row(id);
    if (row == null) return null;
    final json = Map<String, Object?>.from(toJson(row, serializer: serializer))..remove('dirty');
    json.putIfAbsent('deletedAt', () => null);
    return json;
  }

  Future<LocalRowMeta?> meta(String id) async {
    final rows = await db.customSelect(
      'SELECT updated_at, dirty FROM $name WHERE id = ?',
      variables: [Variable.withString(id)],
      readsFrom: {table},
    ).get();
    if (rows.isEmpty) return null;
    return LocalRowMeta(updatedAt: rows.first.read<int>('updated_at'), dirty: rows.first.read<bool>('dirty'));
  }

  /// Clears the dirty flag if the row was not modified after [pushedUpdatedAt].
  Future<void> markClean(String id, int pushedUpdatedAt) async {
    await db.customUpdate(
      'UPDATE $name SET dirty = 0 WHERE id = ? AND updated_at = ?',
      variables: [Variable.withString(id), Variable.withInt(pushedUpdatedAt)],
      updates: {table},
    );
  }

  /// Ids of rows with local changes.
  Future<List<String>> dirtyIds() async {
    final rows = await db.customSelect('SELECT id FROM $name WHERE dirty = 1', readsFrom: {table}).get();
    return [for (final r in rows) r.read<String>('id')];
  }

  /// Parses a remote document into a local row (dirty = false). Returns null
  /// when the document is malformed.
  D? decode(Map<String, Object?> json) {
    try {
      final normalised = Map<String, dynamic>.from(json)..['dirty'] = false;
      return fromJson(normalised, serializer: serializer);
    } on Object {
      return null;
    }
  }

  /// Local row with the same natural key as [json] but a different id.
  Future<({String id, int updatedAt})?> naturalKeyConflict(Map<String, Object?> json) async {
    if (naturalKey.isEmpty) return null;
    final columns = table.columnsByName;
    final where = <String>[];
    final vars = <Variable>[];
    for (final field in naturalKey) {
      final column = columns.values.firstWhere((c) => _camel(c.name) == field);
      where.add('${column.name} = ?');
      final value = json[field];
      if (value == null) return null;
      vars.add(Variable(value is num ? value.toInt() : value.toString()));
    }
    vars.add(Variable.withString(json['id'].toString()));
    final rows = await db.customSelect(
      'SELECT id, updated_at FROM $name WHERE ${where.join(' AND ')} AND id <> ?',
      variables: vars,
      readsFrom: {table},
    ).get();
    if (rows.isEmpty) return null;
    return (id: rows.first.read<String>('id'), updatedAt: rows.first.read<int>('updated_at'));
  }

  Future<void> hardDelete(String id) async {
    await db.customUpdate('DELETE FROM $name WHERE id = ?', variables: [Variable.withString(id)], updates: {table});
  }

  Future<void> upsert(D row) async {
    await db.into(table).insertOnConflictUpdate(row as Insertable<D>);
  }

  static String _camel(String snake) {
    final parts = snake.split('_');
    return parts.first + parts.skip(1).map((p) => p.isEmpty ? p : p[0].toUpperCase() + p.substring(1)).join();
  }
}

/// Codecs for every synced table, parents first.
List<SyncTableCodec> buildSyncCodecs(AppDatabase db) => [
      SyncTableCodec<$UserProfilesTable, UserProfileRow>(
        db: db,
        table: db.userProfiles,
        fromJson: UserProfileRow.fromJson,
        toJson: (r, {serializer}) => r.toJson(serializer: serializer),
      ),
      SyncTableCodec<$HabitsTable, HabitRow>(
        db: db,
        table: db.habits,
        fromJson: HabitRow.fromJson,
        toJson: (r, {serializer}) => r.toJson(serializer: serializer),
      ),
      SyncTableCodec<$HabitScheduleVersionsTable, HabitScheduleVersionRow>(
        db: db,
        table: db.habitScheduleVersions,
        fromJson: HabitScheduleVersionRow.fromJson,
        toJson: (r, {serializer}) => r.toJson(serializer: serializer),
      ),
      SyncTableCodec<$HabitCompletionsTable, HabitCompletionRow>(
        db: db,
        table: db.habitCompletions,
        fromJson: HabitCompletionRow.fromJson,
        toJson: (r, {serializer}) => r.toJson(serializer: serializer),
        naturalKey: const ['habitId', 'localDate'],
      ),
      SyncTableCodec<$RoutinesTable, RoutineRow>(
        db: db,
        table: db.routines,
        fromJson: RoutineRow.fromJson,
        toJson: (r, {serializer}) => r.toJson(serializer: serializer),
      ),
      SyncTableCodec<$RoutineStepsTable, RoutineStepRow>(
        db: db,
        table: db.routineSteps,
        fromJson: RoutineStepRow.fromJson,
        toJson: (r, {serializer}) => r.toJson(serializer: serializer),
      ),
      SyncTableCodec<$RoutineCompletionsTable, RoutineCompletionRow>(
        db: db,
        table: db.routineCompletions,
        fromJson: RoutineCompletionRow.fromJson,
        toJson: (r, {serializer}) => r.toJson(serializer: serializer),
      ),
      SyncTableCodec<$DayTasksTable, DayTaskRow>(
        db: db,
        table: db.dayTasks,
        fromJson: DayTaskRow.fromJson,
        toJson: (r, {serializer}) => r.toJson(serializer: serializer),
      ),
      SyncTableCodec<$DailyResetsTable, DailyResetRow>(
        db: db,
        table: db.dailyResets,
        fromJson: DailyResetRow.fromJson,
        toJson: (r, {serializer}) => r.toJson(serializer: serializer),
        naturalKey: const ['localDate'],
      ),
    ];
