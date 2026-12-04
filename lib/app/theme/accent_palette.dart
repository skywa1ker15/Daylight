import 'package:flutter/widgets.dart';

/// A selectable accent colour. `amber` is the free default; the rest are
/// Daylight Plus accents (see ARCHITECTURE §12).
@immutable
class AccentPalette {
  const AccentPalette._({
    required this.key,
    required this.name,
    required this.primary,
    required this.secondary,
    required this.isPremium,
  });

  /// Persisted key (`accent_key` preference / `UserProfile.accentKey`).
  final String key;

  /// Human readable name for pickers.
  final String name;

  /// Main accent colour (buttons, active states, rings).
  final Color primary;

  /// Companion colour used as the second stop of the subtle accent gradient.
  final Color secondary;

  /// Whether choosing this accent requires Daylight Plus.
  final bool isPremium;

  static const String defaultKey = 'amber';

  static const AccentPalette amber = AccentPalette._(
    key: 'amber',
    name: 'Amber',
    primary: Color(0xFFE8912D),
    secondary: Color(0xFFF2B94B),
    isPremium: false,
  );
  static const AccentPalette sunset = AccentPalette._(
    key: 'sunset',
    name: 'Sunset',
    primary: Color(0xFFEB6A3D),
    secondary: Color(0xFFF4A261),
    isPremium: true,
  );
  static const AccentPalette rose = AccentPalette._(
    key: 'rose',
    name: 'Rose',
    primary: Color(0xFFE0607E),
    secondary: Color(0xFFF09AA9),
    isPremium: true,
  );
  static const AccentPalette ocean = AccentPalette._(
    key: 'ocean',
    name: 'Ocean',
    primary: Color(0xFF2F7FD6),
    secondary: Color(0xFF5DB4E5),
    isPremium: true,
  );
  static const AccentPalette sage = AccentPalette._(
    key: 'sage',
    name: 'Sage',
    primary: Color(0xFF4F9A73),
    secondary: Color(0xFF8DC29C),
    isPremium: true,
  );
  static const AccentPalette violet = AccentPalette._(
    key: 'violet',
    name: 'Violet',
    primary: Color(0xFF7B5CE0),
    secondary: Color(0xFFAD8CF0),
    isPremium: true,
  );

  /// All accents in picker order.
  static const List<AccentPalette> all = [amber, sunset, rose, ocean, sage, violet];

  /// Resolves a persisted key; unknown or null keys fall back to [amber].
  static AccentPalette of(String? key) {
    for (final palette in all) {
      if (palette.key == key) return palette;
    }
    return amber;
  }

  /// Accent tuned for dark surfaces (slightly lifted so it glows on black).
  Color get primaryOnDark => Color.lerp(primary, const Color(0xFFFFFFFF), 0.1)!;
  Color get secondaryOnDark => Color.lerp(secondary, const Color(0xFFFFFFFF), 0.06)!;

  @override
  bool operator ==(Object other) => other is AccentPalette && other.key == key;

  @override
  int get hashCode => key.hashCode;
}
