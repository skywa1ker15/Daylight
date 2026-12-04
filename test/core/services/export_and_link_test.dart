import 'dart:convert';
import 'dart:io';

import 'package:daylight/core/database/app_database.dart';
import 'package:daylight/core/domain/dates.dart';
import 'package:daylight/core/services/account_link_service.dart';
import 'package:daylight/core/services/export_service.dart';
import 'package:daylight/core/sync/sync_engine.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _seed(AppDatabase db) async {
  final created = DateTime(2026, 3, 1, 9).millisecondsSinceEpoch;
  await db.into(db.userProfiles).insert(UserProfilesCompanion.insert(id: 'local', createdAt: created, updatedAt: created));
  for (final (id, name, deleted) in [('h1', 'Read', false), ('h2', '=HYPERLINK("x")', false), ('h3', 'Gone', true)]) {
    await db.into(db.habits).insert(HabitsCompanion.insert(
          id: id,
          userId: 'local',
          name: name,
          icon: 'book',
          color: 0xFFFFA000,
          scheduleType: 'daily',
          weekdayMask: 127,
          weeklyTarget: 7,
          createdAt: created,
          updatedAt: created,
          deletedAt: Value(deleted ? created : null),
        ));
  }
  for (final d in ['2026-03-08', '2026-03-09', '2026-03-10']) {
    await db.into(db.habitCompletions).insert(HabitCompletionsCompanion.insert(
          id: 'c-$d',
          habitId: 'h1',
          userId: 'local',
          localDate: d,
          completedAt: created,
          updatedAt: created,
        ));
  }
  await db.into(db.dayTasks).insert(DayTasksCompanion.insert(
        id: 't1',
        userId: 'local',
        title: 'Call, "mom"',
        localDate: '2026-03-10',
        createdAt: created,
        updatedAt: created,
        completedAt: Value(created),
      ));
  await db.into(db.preferences).insert(PreferencesCompanion.insert(key: 'theme_mode', value: 'dark'));
}

void main() {
  late AppDatabase db;
  final clock = FixedClock(DateTime(2026, 3, 10, 18));

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    await _seed(db);
  });
  tearDown(() => db.close());

  group('ExportBuilder', () {
    test('JSON export is versioned, complete and excludes tombstones/internal state', () async {
      final doc = await ExportBuilder(db, clock).buildJsonDocument();
      expect(doc['format'], 'daylight-export');
      expect(doc['formatVersion'], 1);
      expect(doc['schemaVersion'], db.schemaVersion);
      final tables = doc['tables']! as Map<String, Object?>;
      expect(tables.keys, containsAll(['habits', 'habit_completions', 'day_tasks', 'preferences', 'user_profiles']));
      expect(tables.containsKey('sync_queue'), isFalse);
      final habits = (tables['habits']! as List).cast<Map<String, Object?>>();
      expect(habits.map((h) => h['id']), ['h1', 'h2']);
      expect(habits.first.containsKey('dirty'), isFalse);
      expect((tables['habit_completions']! as List), hasLength(3));
      // Serialisable as JSON.
      expect(() => jsonEncode(doc), returnsNormally);
    });

    test('habit CSV: counts, escaping and formula-injection protection', () async {
      final csv = await ExportBuilder(db, clock).buildHabitSummaryCsv();
      final lines = csv.trim().split('\r\n');
      expect(lines.first, startsWith('habit,status,schedule'));
      expect(lines, hasLength(3)); // header + 2 live habits
      expect(lines[1], 'Read,active,Daily,2026-03-01,3,3,3,3,2026-03-10');
      expect(lines[2], startsWith('"\'=HYPERLINK(""x"")"'));
    });

    test('daily CSV lists active days, newest first', () async {
      final csv = await ExportBuilder(db, clock).buildDailyCsv();
      final lines = csv.trim().split('\r\n');
      expect(lines[0], 'date,habits_completed,tasks_completed,tasks_total,routines_completed,daily_reset_completion_percent');
      expect(lines[1], '2026-03-10,1,1,1,0,');
      expect(lines.last, '2026-03-08,1,0,0,0,');
    });

    test('csvCell', () {
      expect(ExportBuilder.csvCell(null), '');
      expect(ExportBuilder.csvCell(-5), '-5');
      expect(ExportBuilder.csvCell('+cmd'), "'+cmd");
      expect(ExportBuilder.csvCell('a\nb'), '"a\nb"');
    });
  });

  group('DefaultExportService', () {
    late Directory tmp;
    setUp(() async => tmp = await Directory.systemTemp.createTemp('daylight_export_test'));
    tearDown(() => tmp.delete(recursive: true));

    test('JSON export writes a file and shares it (free)', () async {
      List<File>? sharedFiles;
      final service = DefaultExportService(
        db: db,
        clock: clock,
        isPremium: () => false,
        directory: () async => tmp,
        sharer: (files, _) async {
          sharedFiles = files;
          return true;
        },
      );
      final result = await service.exportAllDataJson();
      expect(result.shared, isTrue);
      expect(sharedFiles!.single.path, endsWith('daylight-data-2026-03-10.json'));
      final decoded = jsonDecode(await sharedFiles!.single.readAsString()) as Map<String, dynamic>;
      expect(decoded['format'], 'daylight-export');
    });

    test('CSV progress report requires premium', () async {
      var shares = 0;
      Future<bool> sharer(List<File> files, String subject) async {
        shares++;
        return true;
      }

      final free = DefaultExportService(
          db: db, clock: clock, isPremium: () => false, directory: () async => tmp, sharer: sharer);
      await expectLater(
        free.exportProgressReportCsv(),
        throwsA(isA<ExportException>().having((e) => e.requiresPremium, 'requiresPremium', isTrue)),
      );
      expect(shares, 0);

      final plus = DefaultExportService(
          db: db, clock: clock, isPremium: () => true, directory: () async => tmp, sharer: sharer);
      final result = await plus.exportProgressReportCsv();
      expect(result.files, hasLength(2));
      expect(shares, 1);
    });
  });

  group('DefaultAccountLinkService', () {
    late SyncEngine engine;
    setUp(() => engine = SyncEngine(db, null, clock, autoSync: false));
    tearDown(() => engine.dispose());

    Future<List<String>> habitOwners() async =>
        [for (final h in await db.select(db.habits).get()) h.userId];

    test('guest data is re-keyed to the account and queued for upload', () async {
      final link = DefaultAccountLinkService(db: db, syncEngine: engine);
      expect(await link.linkAfterSignIn('uid-1'), AccountLinkOutcome.linked);
      expect(await habitOwners(), everyElement('uid-1'));
      final profile = await db.select(db.userProfiles).getSingle();
      expect(profile.remoteUid, 'uid-1');
      expect(await engine.pendingCount(), greaterThan(0));
      expect(await link.linkAfterSignIn('uid-1'), AccountLinkOutcome.alreadyLinked);
    });

    test('data of another account is never merged silently', () async {
      final link = DefaultAccountLinkService(db: db, syncEngine: engine);
      await link.linkAfterSignIn('uid-1');
      expect(await link.linkAfterSignIn('uid-2'), AccountLinkOutcome.belongsToAnotherAccount);
      expect(await habitOwners(), everyElement('uid-1'));

      await link.replaceLocalDataWithAccount('uid-2');
      expect(await db.select(db.habits).get(), isEmpty);
      final profile = await db.select(db.userProfiles).getSingle();
      expect(profile.remoteUid, 'uid-2');
      expect(profile.updatedAt, 0, reason: 'cloud profile must win on pull');
    });

    test('sign-out can remove local data', () async {
      final link = DefaultAccountLinkService(db: db, syncEngine: engine);
      await link.linkAfterSignIn('uid-1');
      await link.handleSignOut(removeLocalData: false);
      expect(await db.select(db.habits).get(), isNotEmpty);
      await link.handleSignOut(removeLocalData: true);
      expect(await db.select(db.habits).get(), isEmpty);
      expect(await engine.pendingCount(), 0);
    });
  });
}
