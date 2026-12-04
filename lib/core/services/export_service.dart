import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../database/app_database.dart';
import '../domain/dates.dart';
import 'app_logger.dart';

/// Export failed or isn't allowed; [userMessage] is safe to show.
class ExportException implements Exception {
  const ExportException(this.userMessage, {this.requiresPremium = false});
  final String userMessage;
  final bool requiresPremium;
  @override
  String toString() => 'ExportException';
}

/// Files written by an export and how the share sheet was closed.
class ExportResult {
  const ExportResult({required this.files, required this.shared});
  final List<File> files;

  /// False when the user dismissed the share sheet.
  final bool shared;
}

/// Personal data export (ARCHITECTURE §10).
abstract interface class ExportService {
  /// Everything Daylight stores about the user, as versioned JSON (free).
  Future<ExportResult> exportAllDataJson();

  /// Progress report as CSV (Daylight Plus).
  Future<ExportResult> exportProgressReportCsv();
}

/// Hands files to the OS share sheet.
typedef FileSharer = Future<bool> Function(List<File> files, String subject);

Future<bool> shareWithSharePlus(List<File> files, String subject) async {
  final result = await SharePlus.instance.share(ShareParams(
    files: [for (final f in files) XFile(f.path)],
    subject: subject,
    title: subject,
  ));
  return result.status != ShareResultStatus.dismissed;
}

/// Builds export documents from the database (pure apart from reads; tested).
class ExportBuilder {
  ExportBuilder(this._db, this._clock);

  final AppDatabase _db;
  final Clock _clock;

  static const String format = 'daylight-export';
  static const int formatVersion = 1;

  static Map<String, Object?> _clean(Map<String, dynamic> json) =>
      Map<String, Object?>.of(json)..remove('dirty');

  static List<Map<String, Object?>> _live(Iterable<Map<String, dynamic>> rows) =>
      [for (final r in rows) if (r['deletedAt'] == null) _clean(r)];

  /// Full JSON export: every table except internal sync bookkeeping.
  /// Soft-deleted rows are omitted (they are no longer the user's data).
  Future<Map<String, Object?>> buildJsonDocument() async {
    final db = _db;
    final tables = <String, Object?>{
      'user_profiles': [for (final r in await db.select(db.userProfiles).get()) _clean(r.toJson())],
      'habits': _live((await db.select(db.habits).get()).map((r) => r.toJson())),
      'habit_schedule_versions': _live((await db.select(db.habitScheduleVersions).get()).map((r) => r.toJson())),
      'habit_completions': _live((await db.select(db.habitCompletions).get()).map((r) => r.toJson())),
      'routines': _live((await db.select(db.routines).get()).map((r) => r.toJson())),
      'routine_steps': _live((await db.select(db.routineSteps).get()).map((r) => r.toJson())),
      'routine_completions': _live((await db.select(db.routineCompletions).get()).map((r) => r.toJson())),
      'day_tasks': _live((await db.select(db.dayTasks).get()).map((r) => r.toJson())),
      'daily_resets': _live((await db.select(db.dailyResets).get()).map((r) => r.toJson())),
      'subscription_cache': [for (final r in await db.select(db.subscriptionCache).get()) r.toJson()],
      'preferences': [for (final r in await db.select(db.preferences).get()) r.toJson()],
    };
    return {
      'format': format,
      'formatVersion': formatVersion,
      'schemaVersion': db.schemaVersion,
      'exportedAt': _clock.now().toUtc().toIso8601String(),
      'notes': 'Times are UTC milliseconds since epoch; dates are local calendar days (yyyy-MM-dd). '
          'Colors are ARGB integers. Purchase tokens are stored only as SHA-256 references.',
      'tables': tables,
    };
  }

  /// CSV-escapes [value] and neutralises spreadsheet formula injection.
  static String csvCell(Object? value) {
    if (value == null) return '';
    var s = value.toString();
    if (s.isNotEmpty && '=+-@\t\r'.contains(s[0]) && num.tryParse(s) == null) s = "'$s";
    if (s.contains(RegExp(r'[",\n\r]'))) s = '"${s.replaceAll('"', '""')}"';
    return s;
  }

  static String csv(List<List<Object?>> rows) => '${rows.map((r) => r.map(csvCell).join(',')).join('\r\n')}\r\n';

  static String _scheduleLabel(String type, int mask, int weeklyTarget) {
    const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return switch (type) {
      'weekdays' => [for (var i = 0; i < 7; i++) if (mask & (1 << i) != 0) names[i]].join(' '),
      'weekly' => '$weeklyTarget× per week',
      _ => 'Daily',
    };
  }

  /// Per-habit summary CSV.
  Future<String> buildHabitSummaryCsv() async {
    final db = _db;
    final today = LocalDate.today(_clock);
    final habits = (await db.select(db.habits).get()).where((h) => h.deletedAt == null).toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    final completions = (await db.select(db.habitCompletions).get()).where((c) => c.deletedAt == null);
    final byHabit = <String, List<LocalDate>>{};
    for (final c in completions) {
      final d = LocalDate.tryParse(c.localDate);
      if (d != null) (byHabit[c.habitId] ??= []).add(d);
    }
    int countSince(List<LocalDate> dates, int days) {
      final from = today.addDays(-(days - 1));
      return dates.where((d) => d.compareTo(from) >= 0 && d.compareTo(today) <= 0).length;
    }

    final rows = <List<Object?>>[
      ['habit', 'status', 'schedule', 'created', 'completions_last_7_days', 'completions_last_30_days',
        'completions_last_90_days', 'completions_total', 'last_completed'],
    ];
    for (final h in habits) {
      final dates = byHabit[h.id] ?? const <LocalDate>[];
      final last = dates.isEmpty ? null : dates.reduce((a, b) => a.compareTo(b) >= 0 ? a : b);
      rows.add([
        h.name,
        h.archivedAt == null ? 'active' : 'archived',
        _scheduleLabel(h.scheduleType, h.weekdayMask, h.weeklyTarget),
        LocalDate.fromDateTime(DateTime.fromMillisecondsSinceEpoch(h.createdAt).toLocal()).toIsoString(),
        countSince(dates, 7),
        countSince(dates, 30),
        countSince(dates, 90),
        dates.length,
        last?.toIsoString(),
      ]);
    }
    return csv(rows);
  }

  /// One row per day with recorded activity (most recent first).
  Future<String> buildDailyCsv() async {
    final db = _db;
    final days = <String, List<int>>{}; // [habits, tasksDone, tasksTotal, routines, resetPercent(-1)]
    List<int> day(String d) => days[d] ??= [0, 0, 0, 0, -1];

    for (final c in await db.select(db.habitCompletions).get()) {
      if (c.deletedAt == null) day(c.localDate)[0]++;
    }
    for (final t in await db.select(db.dayTasks).get()) {
      if (t.deletedAt != null) continue;
      final r = day(t.localDate);
      r[2]++;
      if (t.completedAt != null) r[1]++;
    }
    for (final rc in await db.select(db.routineCompletions).get()) {
      if (rc.deletedAt == null && rc.status == 'completed') day(rc.localDate)[3]++;
    }
    for (final dr in await db.select(db.dailyResets).get()) {
      if (dr.deletedAt == null) day(dr.localDate)[4] = dr.completionPercent;
    }
    final keys = days.keys.where((k) => LocalDate.tryParse(k) != null).toList()..sort((a, b) => b.compareTo(a));
    return csv([
      ['date', 'habits_completed', 'tasks_completed', 'tasks_total', 'routines_completed', 'daily_reset_completion_percent'],
      for (final k in keys)
        [k, days[k]![0], days[k]![1], days[k]![2], days[k]![3], days[k]![4] < 0 ? null : days[k]![4]],
    ]);
  }
}

class DefaultExportService implements ExportService {
  DefaultExportService({
    required AppDatabase db,
    required Clock clock,
    required this._isPremium,
    FileSharer? sharer,
    Future<Directory> Function()? directory,
  })  : _builder = ExportBuilder(db, clock),
        _clock = clock,
        _share = sharer ?? shareWithSharePlus,
        _directory = directory ?? getTemporaryDirectory;

  final ExportBuilder _builder;
  final Clock _clock;
  final bool Function() _isPremium;
  final FileSharer _share;
  final Future<Directory> Function() _directory;

  String get _stamp => LocalDate.today(_clock).toIsoString();

  Future<File> _write(String name, String contents) async {
    final dir = Directory(p.join((await _directory()).path, 'exports'));
    await dir.create(recursive: true);
    final file = File(p.join(dir.path, name));
    await file.writeAsString(contents, flush: true);
    return file;
  }

  @override
  Future<ExportResult> exportAllDataJson() async {
    try {
      final doc = await _builder.buildJsonDocument();
      final file = await _write('daylight-data-$_stamp.json', const JsonEncoder.withIndent('  ').convert(doc));
      final shared = await _share([file], 'Daylight data export');
      return ExportResult(files: [file], shared: shared);
    } on ExportException {
      rethrow;
    } catch (e, st) {
      AppLogger.error('Data export failed.', e, st);
      throw const ExportException('We couldn\'t create your export. Please try again.');
    }
  }

  @override
  Future<ExportResult> exportProgressReportCsv() async {
    if (!_isPremium()) {
      throw const ExportException('Progress reports are part of Daylight Plus.', requiresPremium: true);
    }
    try {
      final habits = await _write('daylight-habits-$_stamp.csv', await _builder.buildHabitSummaryCsv());
      final daily = await _write('daylight-daily-$_stamp.csv', await _builder.buildDailyCsv());
      final shared = await _share([habits, daily], 'Daylight progress report');
      return ExportResult(files: [habits, daily], shared: shared);
    } catch (e, st) {
      AppLogger.error('Progress report export failed.', e, st);
      throw const ExportException('We couldn\'t create your report. Please try again.');
    }
  }
}
