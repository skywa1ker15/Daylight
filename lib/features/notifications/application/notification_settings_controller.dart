import 'package:daylight/core/errors/app_exception.dart';
import 'package:daylight/core/services/service_providers.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart'
    show AndroidFlutterLocalNotificationsPlugin, FlutterLocalNotificationsPlugin;
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Evening time of the streak guard nudge (mirrors `ReminderInputs.streakGuardMinutes`).
const int kStreakGuardMinutes = 20 * 60;

/// Persisted reminder switches (preferences, ARCHITECTURE §9).
class NotificationSettings {
  const NotificationSettings({
    required this.enabled,
    required this.morning,
    required this.evening,
    required this.habits,
    required this.routines,
    required this.streakGuard,
  });

  final bool enabled;
  final bool morning;
  final bool evening;
  final bool habits;
  final bool routines;
  final bool streakGuard;

  static const List<String> keys = [
    PreferenceKeys.notificationsEnabled,
    PreferenceKeys.morningReminderEnabled,
    PreferenceKeys.eveningReminderEnabled,
    PreferenceKeys.habitRemindersEnabled,
    PreferenceKeys.routineRemindersEnabled,
    PreferenceKeys.streakGuardEnabled,
  ];

  factory NotificationSettings.fromValues(List<bool> v) => NotificationSettings(
        enabled: v[0],
        morning: v[1],
        evening: v[2],
        habits: v[3],
        routines: v[4],
        streakGuard: v[5],
      );
}

bool? _parseBool(String? v) => switch (v) {
      'true' || '1' => true,
      'false' || '0' => false,
      _ => null,
    };

/// All reminder switches from a single preferences query (defaults from
/// [PreferenceKeys.boolDefaults] for keys never set).
final notificationSettingsProvider = StreamProvider<NotificationSettings>((ref) {
  final db = ref.watch(databaseProvider);
  final query = db.select(db.preferences)..where((p) => p.key.isIn(NotificationSettings.keys));
  return query.watch().map((rows) {
    final stored = {for (final r in rows) r.key: r.value};
    return NotificationSettings.fromValues([
      for (final k in NotificationSettings.keys)
        _parseBool(stored[k]) ?? PreferenceKeys.boolDefaults[k] ?? false,
    ]);
  });
});

// -------------------------------------------------------------- permission

/// OS permission plus whether an in-app request was already refused (after
/// which Android stops showing the dialog and only system settings help).
class PermissionView {
  const PermissionView({required this.status, this.requestRefused = false});
  final NotificationPermission status;
  final bool requestRefused;

  bool get granted => status != NotificationPermission.denied;
  bool get needsSystemSettings => status == NotificationPermission.denied && requestRefused;
}

final notificationPermissionViewProvider =
    AsyncNotifierProvider<NotificationPermissionNotifier, PermissionView>(NotificationPermissionNotifier.new);

class NotificationPermissionNotifier extends AsyncNotifier<PermissionView> {
  bool _refused = false;

  NotificationService get _service => ref.read(notificationServiceProvider);

  @override
  Future<PermissionView> build() async {
    final status = await ref.watch(notificationServiceProvider).permissionStatus();
    if (status != NotificationPermission.denied) _refused = false;
    return PermissionView(status: status, requestRefused: _refused);
  }

  /// Shows the system dialog when Android allows it. True when granted.
  Future<bool> request() async {
    final granted = await _service.requestPermission();
    final status = await _service.permissionStatus();
    _refused = !granted && status == NotificationPermission.denied;
    state = AsyncData(PermissionView(status: granted ? NotificationPermission.granted : status, requestRefused: _refused));
    return granted || status != NotificationPermission.denied;
  }

  /// Re-reads the OS state (e.g. after returning from system settings).
  Future<void> refresh() async {
    final status = await _service.permissionStatus();
    if (status != NotificationPermission.denied) _refused = false;
    state = AsyncData(PermissionView(status: status, requestRefused: _refused));
  }
}

/// Opens Android's notification settings page for Daylight. Resolves to
/// false when it couldn't be opened (the UI then shows manual steps).
/// Overridable in tests.
final openSystemNotificationSettingsProvider = Provider<Future<bool> Function()>((ref) => () async {
      try {
        final android = FlutterLocalNotificationsPlugin()
            .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
        return await android?.openAppNotificationSettings() ?? false;
      } catch (e, st) {
        AppLogger.warning('Opening notification settings failed.', e, st);
        return false;
      }
    });

// -------------------------------------------------------------- controller

/// A Daylight Plus feature was requested on the free plan.
class PremiumRequiredException implements Exception {
  const PremiumRequiredException(this.userMessage);
  final String userMessage;
}

enum MasterToggleResult { enabled, disabled, permissionDenied }

final notificationSettingsControllerProvider =
    Provider<NotificationSettingsController>(NotificationSettingsController.new);

/// Persists reminder settings and immediately reschedules notifications.
class NotificationSettingsController {
  NotificationSettingsController(this._ref);
  final Ref _ref;

  PreferencesRepository get _prefs => _ref.read(preferencesRepositoryProvider);

  /// Turning reminders on asks for the OS permission first; they stay off
  /// when it's refused (we never schedule what can't be shown).
  Future<MasterToggleResult> setEnabled(bool on) async {
    if (on) {
      final permission = _ref.read(notificationPermissionViewProvider.notifier);
      final current = await _ref.read(notificationServiceProvider).permissionStatus();
      if (current == NotificationPermission.denied && !await permission.request()) {
        return MasterToggleResult.permissionDenied;
      }
    }
    await _prefs.setNotificationsEnabled(on);
    await _reschedule();
    return on ? MasterToggleResult.enabled : MasterToggleResult.disabled;
  }

  Future<void> setMorning(bool on) => _set(_prefs.setMorningReminderEnabled, on);
  Future<void> setEvening(bool on) => _set(_prefs.setEveningReminderEnabled, on);
  Future<void> setHabitReminders(bool on) => _set(_prefs.setHabitRemindersEnabled, on);
  Future<void> setRoutineReminders(bool on) => _set(_prefs.setRoutineRemindersEnabled, on);

  /// Daylight Plus only. Throws [PremiumRequiredException] for free users.
  Future<void> setStreakGuard(bool on) async {
    if (on && !_ref.read(premiumProvider)) throw const PremiumRequiredException('Streak guard is part of Daylight Plus.');
    await _set(_prefs.setStreakGuardEnabled, on);
  }

  Future<void> setMorningTime(int minutes) => _setTime(minutes, morning: true);
  Future<void> setEveningTime(int minutes) => _setTime(minutes, morning: false);

  Future<void> _setTime(int minutes, {required bool morning}) async {
    if (minutes < 0 || minutes >= 24 * 60) {
      throw const ValidationException('time', 'Please choose a valid time of day.');
    }
    final repo = _ref.read(profileRepositoryProvider);
    final profile = await repo.get();
    await repo.update(morning ? profile.copyWith(morningMinutes: minutes) : profile.copyWith(eveningMinutes: minutes));
    await _reschedule();
  }

  Future<void> _set(Future<void> Function(bool) write, bool value) async {
    await write(value);
    await _reschedule();
  }

  Future<void> _reschedule() async {
    try {
      await _ref.read(notificationServiceProvider).rescheduleAll();
    } catch (e, st) {
      AppLogger.warning('Rescheduling after a settings change failed.', e, st);
    }
  }
}
