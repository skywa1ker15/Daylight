import 'package:daylight/core/domain/limit_policy.dart';
import 'package:daylight/core/services/service_providers.dart';
import 'package:daylight/core/sync/sync_status.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'settings_providers.dart';

/// Outcome of a user-initiated export.
enum ExportOutcome { shared, dismissed }

/// Appearance, privacy and device-data actions (ARCHITECTURE §9, §10).
class SettingsController {
  SettingsController(this._ref);

  final Ref _ref;

  PreferencesRepository get _prefs => _ref.read(preferencesRepositoryProvider);

  // ------------------------------------------------------------ appearance

  Future<void> setTheme(ThemePreference mode) => _prefs.setThemeMode(mode);

  /// Whether [key] can be chosen on the current plan.
  LimitDecision accentDecision(String key) =>
      LimitPolicy.canUseAccent(key: key, isPremium: _ref.read(premiumProvider));

  /// Saves the accent. Throws `LimitReachedException` for Plus accents on
  /// the free plan (enforced again by the repository).
  Future<void> setAccent(String key) => _prefs.setAccentKey(key, isPremium: _ref.read(premiumProvider));

  // --------------------------------------------------------------- consent

  Future<void> setAnalyticsConsent(bool value) => _prefs.setAnalyticsConsent(value);

  Future<void> setCrashReportsConsent(bool value) => _prefs.setCrashReportsConsent(value);

  // ---------------------------------------------------------------- export

  /// Exports everything as JSON and opens the share sheet. Throws
  /// `ExportException` with a friendly message on failure.
  Future<ExportOutcome> exportAllData() async {
    final result = await _ref.read(exportServiceProvider).exportAllDataJson();
    return result.shared ? ExportOutcome.shared : ExportOutcome.dismissed;
  }

  // ------------------------------------------------------------------ sync

  /// Runs a sync now (user initiated). Returns the resulting status.
  Future<SyncStatus> syncNow() async {
    final engine = _ref.read(syncEngineProvider);
    await engine.syncNow(ignoreBackoff: true);
    return engine.status;
  }

  // ------------------------------------------------------------------ wipe

  /// Deletes everything Daylight stores on this device: all habits,
  /// routines, tasks, reflections, cached subscription data and settings.
  /// Signs out of the account on this device (cloud data is untouched) and
  /// cancels every scheduled reminder. Afterwards a fresh, not-yet-onboarded
  /// profile exists, so the app returns to onboarding.
  Future<void> wipeDevice() async {
    final auth = _ref.read(authServiceProvider);
    if (auth.currentUser != null) {
      try {
        await auth.signOut();
      } catch (e, st) {
        AppLogger.warning('Sign-out before wiping the device failed.', e, st);
      }
    }
    await _ref.read(databaseProvider).wipeAllData(includePreferences: true);
    try {
      await _ref.read(notificationServiceProvider).cancelAll();
    } catch (e, st) {
      AppLogger.warning('Cancelling reminders after wipe failed.', e, st);
    }
    // Recreates the singleton profile (onboardingCompleted = false).
    await _ref.read(profileRepositoryProvider).get();
  }
}

final settingsControllerProvider = Provider<SettingsController>(SettingsController.new);

/// Sign-out and account deletion.
class AccountController {
  AccountController(this._ref);

  final Ref _ref;

  /// Signs out. Everything already on this device stays here.
  Future<void> signOut() async {
    await _ref.read(authServiceProvider).signOut();
    await _ref.read(accountLinkServiceProvider).handleSignOut(removeLocalData: false);
    await _ref.read(profileRepositoryProvider).unlinkAccount();
  }

  /// Permanently deletes the signed-in account and its cloud data. Data on
  /// this device stays, now as guest data.
  ///
  /// Throws [AuthException] (e.g. `requires-recent-login`, wrong password)
  /// or [AccountDeletionException]; both carry a safe `userMessage`.
  Future<void> deleteAccount({String? password}) async {
    final auth = _ref.read(authServiceProvider);
    if (!auth.isAvailable) {
      throw const AuthException(AuthErrorCodes.unavailable, 'Accounts aren\'t available in this build.');
    }
    final user = auth.currentUser;
    if (user == null) {
      throw const AuthException(AuthErrorCodes.noUser, 'You\'re not signed in.');
    }
    if (user.usesPassword && (password == null || password.isEmpty)) {
      throw const AuthException('missing-password', 'Enter your password to confirm it\'s you.');
    }

    // 1. Cloud data (server-side; also removed by the account-deletion trigger).
    await _ref.read(cloudDataEraserProvider).eraseMyCloudData();

    // 2. The account itself (re-authenticates when Firebase requires it).
    await auth.deleteAccount(password: user.usesPassword ? password : null);

    // 3. Keep this device's data as guest data.
    final db = _ref.read(databaseProvider);
    final sync = _ref.read(syncEngineProvider);
    try {
      await sync.clearQueue();
      await db.reassignUser(user.uid, 'local');
      await db.delete(db.subscriptionCache).go();
      await _ref.read(profileRepositoryProvider).unlinkAccount();
      await sync.clearQueue();
      await sync.resetCursors();
    } catch (e, st) {
      AppLogger.error('Cleaning up local data after account deletion failed.', e, st);
    }
  }
}

final accountControllerProvider = Provider<AccountController>(AccountController.new);
