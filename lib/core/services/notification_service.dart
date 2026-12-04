import 'dart:async';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'app_logger.dart';
import 'reminder_plan.dart';

export 'reminder_plan.dart';

/// Whether the OS lets Daylight post notifications.
enum NotificationPermission {
  granted,
  denied,

  /// Not determinable on this platform (tests, desktop).
  unknown,
}

/// Thin wrapper over the platform plugin so scheduling logic is testable.
abstract interface class LocalNotificationsClient {
  Future<void> initialize({required void Function(String? payload) onTap});
  Future<void> createChannels(List<ReminderChannel> channels);
  Future<bool?> requestPermission();
  Future<bool?> areNotificationsEnabled();
  Future<void> zonedSchedule({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduledDate,
    required ReminderChannel channel,
    DateTimeComponents? matchDateTimeComponents,
    String? payload,
  });
  Future<void> cancel(int id);
  Future<void> cancelAll();
  Future<Set<int>> pendingIds();

  /// Payload of the notification that launched the app, if any.
  Future<String?> launchPayload();
}

/// Real implementation backed by flutter_local_notifications.
class FlutterLocalNotificationsClient implements LocalNotificationsClient {
  FlutterLocalNotificationsClient([FlutterLocalNotificationsPlugin? plugin])
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;

  /// Monochrome small icon (android/app/src/main/res/drawable/ic_stat_daylight.xml).
  static const String smallIcon = 'ic_stat_daylight';

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  @override
  Future<void> initialize({required void Function(String? payload) onTap}) async {
    await _plugin.initialize(
      settings: const InitializationSettings(android: AndroidInitializationSettings(smallIcon)),
      onDidReceiveNotificationResponse: (r) => onTap(r.payload),
    );
  }

  @override
  Future<void> createChannels(List<ReminderChannel> channels) async {
    final android = _android;
    if (android == null) return;
    for (final c in channels) {
      await android.createNotificationChannel(AndroidNotificationChannel(
        c.id,
        c.title,
        description: c.description,
        importance: Importance.defaultImportance,
      ));
    }
  }

  @override
  Future<bool?> requestPermission() async => _android?.requestNotificationsPermission();

  @override
  Future<bool?> areNotificationsEnabled() async => _android?.areNotificationsEnabled();

  @override
  Future<void> zonedSchedule({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduledDate,
    required ReminderChannel channel,
    DateTimeComponents? matchDateTimeComponents,
    String? payload,
  }) =>
      _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: scheduledDate,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            channel.id,
            channel.title,
            channelDescription: channel.description,
            icon: smallIcon,
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
            category: AndroidNotificationCategory.reminder,
          ),
        ),
        // Inexact: no exact-alarm permission is requested (battery friendly).
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: matchDateTimeComponents,
        payload: payload,
      );

  @override
  Future<void> cancel(int id) => _plugin.cancel(id: id);

  @override
  Future<void> cancelAll() => _plugin.cancelAll();

  @override
  Future<Set<int>> pendingIds() async => {for (final p in await _plugin.pendingNotificationRequests()) p.id};

  @override
  Future<String?> launchPayload() async {
    final details = await _plugin.getNotificationAppLaunchDetails();
    if (details == null || !details.didNotificationLaunchApp) return null;
    return details.notificationResponse?.payload;
  }
}

/// Resolves the device's IANA time zone.
typedef TimeZoneResolver = Future<String> Function();

Future<String> _platformTimeZone() async => (await FlutterTimezone.getLocalTimezone()).identifier;

/// Initialises the tz database and sets `tz.local` to the device zone.
/// Safe to call repeatedly (e.g. after a time-zone change). Returns the
/// zone name in use.
Future<String> configureLocalTimeZone({TimeZoneResolver? resolver}) async {
  tz_data.initializeTimeZones();
  try {
    final name = await (resolver ?? _platformTimeZone)();
    tz.setLocalLocation(tz.getLocation(name));
    return name;
  } catch (e) {
    AppLogger.warning('Could not resolve the device time zone; using UTC for reminders.', e);
    tz.setLocalLocation(tz.UTC);
    return 'UTC';
  }
}

/// Next occurrence of [minutes] after midnight (optionally on [weekday],
/// 1 = Monday) strictly after [now], in [now]'s location. DST safe.
tz.TZDateTime nextInstanceOf(tz.TZDateTime now, int minutes, {int? weekday}) {
  final loc = now.location;
  var candidate = tz.TZDateTime(loc, now.year, now.month, now.day, minutes ~/ 60, minutes % 60);
  var guard = 0;
  while (!candidate.isAfter(now) || (weekday != null && candidate.weekday != weekday)) {
    final next = DateTime(candidate.year, candidate.month, candidate.day + 1);
    candidate = tz.TZDateTime(loc, next.year, next.month, next.day, minutes ~/ 60, minutes % 60);
    if (++guard > 8) break;
  }
  return candidate;
}

/// Builds the current [ReminderPlan] from app data (provided by the providers).
typedef ReminderPlanSource = Future<ReminderPlan> Function();

/// Local notifications (ARCHITECTURE §10).
abstract interface class NotificationService {
  Future<void> initialize();
  Future<bool> requestPermission();
  Future<NotificationPermission> permissionStatus();

  /// Schedules a repeating reminder identified by [key].
  Future<void> scheduleDaily(
    String key,
    String title,
    String body,
    int minutesAfterMidnight, {
    Set<int>? weekdays,
    ReminderChannel channel = ReminderChannel.reminders,
    String? payload,
  });

  /// Makes the scheduled notifications exactly match [plan]: cancels every
  /// pending notification not in the plan, then (re)schedules the plan. A
  /// disabled plan cancels everything.
  Future<void> rescheduleFromPlan(ReminderPlan plan);

  /// Rebuilds the plan from preferences, habits and routines and applies it.
  Future<void> rescheduleAll();

  Future<void> cancel(String key);
  Future<void> cancelAll();

  /// Routes from tapped notifications (e.g. `/daily-reset`).
  Stream<String> get taps;

  /// Route of the notification that launched the app, if any.
  Future<String?> launchRoute();
}

class LocalNotificationService implements NotificationService {
  LocalNotificationService({
    required this._client,
    this._planSource,
    TimeZoneResolver? timeZoneResolver,
    this._now,
  }) : _tzResolver = timeZoneResolver;

  final LocalNotificationsClient _client;
  ReminderPlanSource? _planSource;
  final TimeZoneResolver? _tzResolver;
  final tz.TZDateTime Function()? _now;
  final StreamController<String> _taps = StreamController<String>.broadcast();
  Future<void>? _init;
  Future<void> _queue = Future.value();

  /// Lets providers attach the data source after construction.
  set planSource(ReminderPlanSource? source) => _planSource = source;

  tz.TZDateTime get _nowTz => _now?.call() ?? tz.TZDateTime.now(tz.local);

  @override
  Stream<String> get taps => _taps.stream;

  @override
  Future<void> initialize() => _init ??= _doInit().catchError((Object e, StackTrace st) {
        _init = null;
        AppLogger.warning('Notification initialisation failed.', e, st);
      });

  Future<void> _doInit() async {
    await configureLocalTimeZone(resolver: _tzResolver);
    await _client.initialize(onTap: (payload) {
      if (payload != null && payload.startsWith('/')) _taps.add(payload);
    });
    await _client.createChannels(ReminderChannel.values);
  }

  @override
  Future<bool> requestPermission() async {
    await initialize();
    try {
      final granted = await _client.requestPermission();
      return granted ?? (await permissionStatus()) == NotificationPermission.granted;
    } catch (e, st) {
      AppLogger.warning('Notification permission request failed.', e, st);
      return false;
    }
  }

  @override
  Future<NotificationPermission> permissionStatus() async {
    try {
      final enabled = await _client.areNotificationsEnabled();
      if (enabled == null) return NotificationPermission.unknown;
      return enabled ? NotificationPermission.granted : NotificationPermission.denied;
    } catch (_) {
      return NotificationPermission.unknown;
    }
  }

  /// Serialises scheduling operations so concurrent reschedules can't interleave.
  Future<T> _serial<T>(Future<T> Function() body) {
    final result = _queue.then((_) => body());
    _queue = result.then((_) {}, onError: (_) {});
    return result;
  }

  @override
  Future<void> scheduleDaily(
    String key,
    String title,
    String body,
    int minutesAfterMidnight, {
    Set<int>? weekdays,
    ReminderChannel channel = ReminderChannel.reminders,
    String? payload,
  }) =>
      _serial(() async {
        await initialize();
        final spec = ReminderSpec(
          stableKey: key,
          title: title,
          body: body,
          minutes: minutesAfterMidnight,
          weekdays: weekdays,
          channel: channel,
          payload: payload,
        );
        // Remove variants from a previous schedule shape (daily ↔ weekdays).
        final keep = {for (final s in spec.expand()) s.id};
        for (final id in NotificationIds.allForKey(key).difference(keep)) {
          await _client.cancel(id);
        }
        await _scheduleSpec(spec);
      });

  Future<void> _scheduleSpec(ReminderSpec spec) async {
    final now = _nowTz;
    for (final s in spec.expand()) {
      final tz.TZDateTime when;
      final DateTimeComponents? match;
      if (spec.isOneShot) {
        final d = spec.onDate!;
        when = tz.TZDateTime(now.location, d.year, d.month, d.day, spec.minutes ~/ 60, spec.minutes % 60);
        if (!when.isAfter(now)) {
          await _client.cancel(s.id);
          continue;
        }
        match = null;
      } else if (s.weekday != null) {
        when = nextInstanceOf(now, spec.minutes, weekday: s.weekday);
        match = DateTimeComponents.dayOfWeekAndTime;
      } else {
        when = nextInstanceOf(now, spec.minutes);
        match = DateTimeComponents.time;
      }
      await _client.zonedSchedule(
        id: s.id,
        title: spec.title,
        body: spec.body,
        scheduledDate: when,
        channel: spec.channel,
        matchDateTimeComponents: match,
        payload: spec.payload,
      );
    }
  }

  @override
  Future<void> rescheduleFromPlan(ReminderPlan plan) => _serial(() async {
        await initialize();
        if (!plan.enabled) {
          await _client.cancelAll();
          return;
        }
        // Pick up time-zone changes since the last schedule.
        if (_now == null) await configureLocalTimeZone(resolver: _tzResolver);
        final wanted = plan.ids;
        Set<int> pending;
        try {
          pending = await _client.pendingIds();
        } catch (e) {
          AppLogger.warning('Could not list pending notifications; cancelling all before rescheduling.', e);
          await _client.cancelAll();
          pending = const {};
        }
        for (final id in pending.difference(wanted)) {
          await _client.cancel(id);
        }
        for (final spec in plan.reminders) {
          await _scheduleSpec(spec);
        }
      });

  @override
  Future<void> rescheduleAll() async {
    final source = _planSource;
    if (source == null) {
      AppLogger.warning('rescheduleAll called without a plan source.');
      return;
    }
    try {
      await rescheduleFromPlan(await source());
    } catch (e, st) {
      AppLogger.error('Rescheduling reminders failed.', e, st);
    }
  }

  @override
  Future<void> cancel(String key) => _serial(() async {
        await initialize();
        for (final id in NotificationIds.allForKey(key)) {
          await _client.cancel(id);
        }
      });

  @override
  Future<void> cancelAll() => _serial(() async {
        await initialize();
        await _client.cancelAll();
      });

  @override
  Future<String?> launchRoute() async {
    try {
      final p = await _client.launchPayload();
      return (p != null && p.startsWith('/')) ? p : null;
    } catch (_) {
      return null;
    }
  }

  void dispose() => _taps.close();
}
