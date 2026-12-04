import 'package:drift/drift.dart';

import '../../core/database/app_database.dart';
import '../../core/domain/dates.dart';
import '../../core/sync/sync_engine.dart';
import '../../core/utilities/ids.dart';
import '../../core/utilities/json_lists.dart';
import '../../core/utilities/validation.dart';
import '../models/user_profile.dart';
import 'repository_support.dart';

/// The singleton local profile row (`id = 'local'`).
class ProfileRepository {
  ProfileRepository(this._db, this._clock, this._sync);

  final AppDatabase _db;
  final Clock _clock;
  final SyncEngine _sync;

  static const String _table = 'user_profiles';

  /// Preference keys mirrored from the profile (kept in sync on write).
  static const String themeModeKey = 'theme_mode';
  static const String accentKeyKey = 'accent_key';

  Stream<UserProfile> watch() async* {
    await _ensure();
    yield* (_db.select(_db.userProfiles)..where((p) => p.id.equals(kLocalUserId)))
        .watchSingleOrNull()
        .where((r) => r != null)
        .map((r) => _toProfile(r!));
  }

  Future<UserProfile> get() async => _toProfile(await _ensure());

  /// Saves editable profile fields.
  Future<UserProfile> update(UserProfile profile) async {
    final displayName = Validate.optionalText(profile.displayName,
        field: 'displayName', max: TextLimits.displayName, label: 'Name');
    Validate.minutesOfDay(profile.morningMinutes, field: 'morningMinutes');
    Validate.minutesOfDay(profile.eveningMinutes, field: 'eveningMinutes');
    await _db.transaction(() async {
      await _ensure();
      await (_db.update(_db.userProfiles)..where((p) => p.id.equals(kLocalUserId))).write(UserProfilesCompanion(
            displayName: Value(displayName),
            email: Value(profile.email),
            preferredTheme: Value(profile.preferredTheme.name),
            timezone: Value(profile.timezone),
            onboardingCompleted: Value(profile.onboardingCompleted),
            goals: Value(JsonColumns.encodeStringList(profile.goals)),
            interests: Value(JsonColumns.encodeStringList(profile.interests)),
            morningMinutes: Value(profile.morningMinutes),
            eveningMinutes: Value(profile.eveningMinutes),
            accentKey: Value(profile.accentKey),
            updatedAt: Value(_clock.nowMs()),
            dirty: const Value(true),
          ));
      await _setPref(themeModeKey, profile.preferredTheme.name);
      await _setPref(accentKeyKey, profile.accentKey);
      await _sync.enqueue(_table, kLocalUserId);
    });
    return get();
  }

  /// Stores the onboarding answers and marks onboarding complete.
  Future<UserProfile> completeOnboarding({
    List<String> goals = const [],
    List<String> interests = const [],
    ThemePreference theme = ThemePreference.system,
    int morningMinutes = 420,
    int eveningMinutes = 1260,
    String? displayName,
    String? timezone,
  }) async {
    final current = await get();
    return update(current.copyWith(
      goals: goals,
      interests: interests,
      preferredTheme: theme,
      morningMinutes: morningMinutes,
      eveningMinutes: eveningMinutes,
      displayName: displayName ?? current.displayName,
      timezone: timezone ?? current.timezone,
      onboardingCompleted: true,
    ));
  }

  /// Updates the stored IANA time zone (called by the platform on startup).
  Future<void> setTimezone(String timezone) async {
    final current = await get();
    if (current.timezone == timezone) return;
    await update(current.copyWith(timezone: timezone));
  }

  /// Records the linked account. Use `AppDatabase.reassignUser` to re-key
  /// existing rows.
  Future<UserProfile> linkAccount({required String uid, String? email, String? displayName}) async {
    await _db.transaction(() async {
      final current = await _ensure();
      await (_db.update(_db.userProfiles)..where((p) => p.id.equals(kLocalUserId))).write(UserProfilesCompanion(
            remoteUid: Value(uid),
            email: Value(email ?? current.email),
            displayName: Value(current.displayName ?? displayName),
            updatedAt: Value(_clock.nowMs()),
            dirty: const Value(true),
          ));
      await _sync.enqueue(_table, kLocalUserId);
    });
    return get();
  }

  /// Forgets the linked account on this device (sign-out); data stays local.
  Future<UserProfile> unlinkAccount() async {
    await (_db.update(_db.userProfiles)..where((p) => p.id.equals(kLocalUserId))).write(UserProfilesCompanion(
          remoteUid: const Value(null),
          email: const Value(null),
          updatedAt: Value(_clock.nowMs()),
        ));
    return get();
  }

  Future<UserProfileRow> _ensure() async {
    final existing =
        await (_db.select(_db.userProfiles)..where((p) => p.id.equals(kLocalUserId))).getSingleOrNull();
    if (existing != null) return existing;
    final now = _clock.nowMs();
    await _db.into(_db.userProfiles).insert(
          UserProfilesCompanion.insert(id: kLocalUserId, createdAt: now, updatedAt: now),
          mode: InsertMode.insertOrIgnore,
        );
    return (_db.select(_db.userProfiles)..where((p) => p.id.equals(kLocalUserId))).getSingle();
  }

  Future<void> _setPref(String key, String value) =>
      _db.into(_db.preferences).insertOnConflictUpdate(PreferencesCompanion.insert(key: key, value: value));

  static UserProfile _toProfile(UserProfileRow r) => UserProfile(
        id: r.id,
        remoteUid: r.remoteUid,
        displayName: r.displayName,
        email: r.email,
        createdAt: instant(r.createdAt),
        preferredTheme: ThemePreference.fromName(r.preferredTheme),
        timezone: r.timezone,
        onboardingCompleted: r.onboardingCompleted,
        goals: JsonColumns.decodeStringList(r.goals),
        interests: JsonColumns.decodeStringList(r.interests),
        morningMinutes: r.morningMinutes,
        eveningMinutes: r.eveningMinutes,
        accentKey: r.accentKey,
        updatedAt: instant(r.updatedAt),
      );
}
