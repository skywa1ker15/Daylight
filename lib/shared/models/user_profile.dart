import 'copy_sentinel.dart';

/// Theme preference persisted as `system` | `light` | `dark`.
enum ThemePreference {
  system,
  light,
  dark;

  static ThemePreference fromName(String? name) =>
      ThemePreference.values.firstWhere((t) => t.name == name, orElse: () => ThemePreference.system);
}

class UserProfile {
  const UserProfile({
    required this.id,
    required this.createdAt,
    required this.updatedAt,
    this.remoteUid,
    this.displayName,
    this.email,
    this.preferredTheme = ThemePreference.system,
    this.timezone = 'UTC',
    this.onboardingCompleted = false,
    this.goals = const [],
    this.interests = const [],
    this.morningMinutes = 420,
    this.eveningMinutes = 1260,
    this.accentKey = 'amber',
  });

  /// Always `'local'` (singleton row).
  final String id;

  /// Firebase uid once an account is linked.
  final String? remoteUid;
  final String? displayName;
  final String? email;
  final DateTime createdAt;
  final ThemePreference preferredTheme;

  /// IANA time-zone name (e.g. `Africa/Johannesburg`).
  final String timezone;
  final bool onboardingCompleted;
  final List<String> goals;
  final List<String> interests;

  /// Preferred morning time, minutes after local midnight.
  final int morningMinutes;

  /// Preferred evening time, minutes after local midnight.
  final int eveningMinutes;
  final String accentKey;
  final DateTime updatedAt;

  bool get isGuest => remoteUid == null;

  /// The user id new rows are owned by.
  String get ownerId => remoteUid ?? 'local';

  UserProfile copyWith({
    Object? remoteUid = unset,
    Object? displayName = unset,
    Object? email = unset,
    ThemePreference? preferredTheme,
    String? timezone,
    bool? onboardingCompleted,
    List<String>? goals,
    List<String>? interests,
    int? morningMinutes,
    int? eveningMinutes,
    String? accentKey,
    DateTime? updatedAt,
  }) =>
      UserProfile(
        id: id,
        createdAt: createdAt,
        remoteUid: pick(remoteUid, this.remoteUid),
        displayName: pick(displayName, this.displayName),
        email: pick(email, this.email),
        preferredTheme: preferredTheme ?? this.preferredTheme,
        timezone: timezone ?? this.timezone,
        onboardingCompleted: onboardingCompleted ?? this.onboardingCompleted,
        goals: goals ?? this.goals,
        interests: interests ?? this.interests,
        morningMinutes: morningMinutes ?? this.morningMinutes,
        eveningMinutes: eveningMinutes ?? this.eveningMinutes,
        accentKey: accentKey ?? this.accentKey,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  @override
  String toString() => 'UserProfile($id, onboarded: $onboardingCompleted)';
}
