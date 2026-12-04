import 'package:drift/drift.dart';

import '../../core/database/app_database.dart';
import '../../core/domain/dates.dart';
import '../../core/domain/limit_policy.dart';
import '../../core/sync/sync_engine.dart';
import '../../core/utilities/ids.dart';
import '../models/user_profile.dart';

/// Preference keys (ARCHITECTURE §9).
abstract final class PreferenceKeys {
  static const String themeMode = 'theme_mode';
  static const String accentKey = 'accent_key';
  static const String notificationsEnabled = 'notifications_enabled';
  static const String morningReminderEnabled = 'morning_reminder_enabled';
  static const String eveningReminderEnabled = 'evening_reminder_enabled';
  static const String habitRemindersEnabled = 'habit_reminders_enabled';
  static const String routineRemindersEnabled = 'routine_reminders_enabled';
  static const String streakGuardEnabled = 'streak_guard_enabled';
  static const String analyticsConsent = 'analytics_consent';
  static const String crashReportsConsent = 'crash_reports_consent';
  static const String lastSyncAt = 'last_sync_at';
  static const String onboardingStep = 'onboarding_step';

  /// Default values for boolean keys.
  static const Map<String, bool> boolDefaults = {
    notificationsEnabled: false,
    morningReminderEnabled: true,
    eveningReminderEnabled: true,
    habitRemindersEnabled: true,
    routineRemindersEnabled: true,
    streakGuardEnabled: false,
    analyticsConsent: false,
    crashReportsConsent: false,
  };
}

/// Device-local key/value settings (not synced).
class PreferencesRepository {
  PreferencesRepository(this._db, this._clock, this._sync);

  final AppDatabase _db;
  final Clock _clock;
  final SyncEngine _sync;

  // ---------------------------------------------------------------- generic

  Future<String?> getString(String key) async =>
      (await (_db.select(_db.preferences)..where((p) => p.key.equals(key))).getSingleOrNull())?.value;

  /// Stores [value]; null removes the key.
  Future<void> setString(String key, String? value) async {
    if (value == null) {
      await (_db.delete(_db.preferences)..where((p) => p.key.equals(key))).go();
    } else {
      await _db.into(_db.preferences).insertOnConflictUpdate(PreferencesCompanion.insert(key: key, value: value));
    }
  }

  Stream<String?> watch(String key) => (_db.select(_db.preferences)..where((p) => p.key.equals(key)))
      .watchSingleOrNull()
      .map((r) => r?.value)
      .distinct();

  Future<bool> getBool(String key, {bool? defaultValue}) async =>
      _parseBool(await getString(key)) ?? defaultValue ?? PreferenceKeys.boolDefaults[key] ?? false;

  Future<void> setBool(String key, bool value) => setString(key, value ? 'true' : 'false');

  Stream<bool> watchBool(String key, {bool? defaultValue}) => watch(key)
      .map((v) => _parseBool(v) ?? defaultValue ?? PreferenceKeys.boolDefaults[key] ?? false)
      .distinct();

  Future<int?> getInt(String key) async => int.tryParse(await getString(key) ?? '');

  Future<void> setInt(String key, int? value) => setString(key, value?.toString());

  // ------------------------------------------------------------------ typed

  Stream<ThemePreference> watchThemeMode() =>
      watch(PreferenceKeys.themeMode).map(ThemePreference.fromName).distinct();

  Future<ThemePreference> getThemeMode() async =>
      ThemePreference.fromName(await getString(PreferenceKeys.themeMode));

  /// Saves the theme and mirrors it onto the (synced) profile.
  Future<void> setThemeMode(ThemePreference mode) async {
    await _db.transaction(() async {
      await setString(PreferenceKeys.themeMode, mode.name);
      await _updateProfile(UserProfilesCompanion(preferredTheme: Value(mode.name)));
    });
  }

  Stream<String> watchAccentKey() =>
      watch(PreferenceKeys.accentKey).map((v) => v ?? LimitPolicy.freeAccentKey).distinct();

  Future<String> getAccentKey() async =>
      await getString(PreferenceKeys.accentKey) ?? LimitPolicy.freeAccentKey;

  /// Saves the accent colour. Non-amber accents require Daylight Plus.
  Future<void> setAccentKey(String key, {required bool isPremium}) async {
    LimitPolicy.canUseAccent(key: key, isPremium: isPremium).throwIfBlocked();
    await _db.transaction(() async {
      await setString(PreferenceKeys.accentKey, key);
      await _updateProfile(UserProfilesCompanion(accentKey: Value(key)));
    });
  }

  Future<bool> notificationsEnabled() => getBool(PreferenceKeys.notificationsEnabled);
  Future<void> setNotificationsEnabled(bool v) => setBool(PreferenceKeys.notificationsEnabled, v);
  Future<bool> morningReminderEnabled() => getBool(PreferenceKeys.morningReminderEnabled);
  Future<void> setMorningReminderEnabled(bool v) => setBool(PreferenceKeys.morningReminderEnabled, v);
  Future<bool> eveningReminderEnabled() => getBool(PreferenceKeys.eveningReminderEnabled);
  Future<void> setEveningReminderEnabled(bool v) => setBool(PreferenceKeys.eveningReminderEnabled, v);
  Future<bool> habitRemindersEnabled() => getBool(PreferenceKeys.habitRemindersEnabled);
  Future<void> setHabitRemindersEnabled(bool v) => setBool(PreferenceKeys.habitRemindersEnabled, v);
  Future<bool> routineRemindersEnabled() => getBool(PreferenceKeys.routineRemindersEnabled);
  Future<void> setRoutineRemindersEnabled(bool v) => setBool(PreferenceKeys.routineRemindersEnabled, v);
  Future<bool> streakGuardEnabled() => getBool(PreferenceKeys.streakGuardEnabled);
  Future<void> setStreakGuardEnabled(bool v) => setBool(PreferenceKeys.streakGuardEnabled, v);
  Future<bool> analyticsConsent() => getBool(PreferenceKeys.analyticsConsent);
  Future<void> setAnalyticsConsent(bool v) => setBool(PreferenceKeys.analyticsConsent, v);
  Future<bool> crashReportsConsent() => getBool(PreferenceKeys.crashReportsConsent);
  Future<void> setCrashReportsConsent(bool v) => setBool(PreferenceKeys.crashReportsConsent, v);

  Future<DateTime?> lastSyncAt() async {
    final ms = await getInt(PreferenceKeys.lastSyncAt);
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  Stream<DateTime?> watchLastSyncAt() => watch(PreferenceKeys.lastSyncAt).map((v) {
        final ms = int.tryParse(v ?? '');
        return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
      });

  Future<int> onboardingStep() async => await getInt(PreferenceKeys.onboardingStep) ?? 0;
  Future<void> setOnboardingStep(int step) => setInt(PreferenceKeys.onboardingStep, step);

  Future<void> _updateProfile(UserProfilesCompanion changes) async {
    final n = await (_db.update(_db.userProfiles)..where((p) => p.id.equals(kLocalUserId))).write(
      changes.copyWith(updatedAt: Value(_clock.nowMs()), dirty: const Value(true)),
    );
    if (n > 0) await _sync.enqueue('user_profiles', kLocalUserId);
  }

  static bool? _parseBool(String? v) => switch (v) {
        'true' || '1' => true,
        'false' || '0' => false,
        _ => null,
      };
}
