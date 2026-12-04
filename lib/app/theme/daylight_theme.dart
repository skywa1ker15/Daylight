import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

import 'accent_palette.dart';

/// Daylight-specific design tokens that Material's [ColorScheme] cannot
/// express (glass surfaces, ambient fields, text tiers).
///
/// Read it with `context.dl`.
@immutable
class DaylightTheme extends ThemeExtension<DaylightTheme> {
  const DaylightTheme({
    required this.brightness,
    required this.background,
    required this.glassFill,
    required this.glassFillStrong,
    required this.glassBorder,
    required this.glassHighlight,
    required this.shadow,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.accent,
    required this.accentSecondary,
    required this.accentSoft,
    required this.onAccent,
    required this.accentGradient,
    required this.success,
    required this.danger,
    required this.warning,
    required this.divider,
    required this.blurSigma,
    required this.scrim,
    required this.ambient,
  });

  factory DaylightTheme.light(AccentPalette palette) {
    final accent = palette.primary;
    return DaylightTheme(
      brightness: Brightness.light,
      background: const Color(0xFFF6F4F0),
      glassFill: const Color(0xB8FFFFFF),
      glassFillStrong: const Color(0xD9FFFFFF),
      glassBorder: const Color(0x121C1C1E),
      glassHighlight: const Color(0xB3FFFFFF),
      shadow: const Color(0x1A6B5640),
      textPrimary: const Color(0xFF1C1C1E),
      textSecondary: const Color(0xFF6B6760),
      textTertiary: const Color(0xFFA29D95),
      accent: accent,
      accentSecondary: palette.secondary,
      accentSoft: accent.withValues(alpha: 0.14),
      onAccent: const Color(0xFFFFFFFF),
      accentGradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [accent, palette.secondary],
      ),
      success: const Color(0xFF3A9E6A),
      danger: const Color(0xFFD9474F),
      warning: const Color(0xFFDB9A2E),
      divider: const Color(0x141C1C1E),
      blurSigma: 24,
      scrim: const Color(0x2E1C1C1E),
      ambient: [
        accent.withValues(alpha: 0.20),
        palette.secondary.withValues(alpha: 0.18),
        const Color(0xFFF2C6B6).withValues(alpha: 0.30),
      ],
    );
  }

  factory DaylightTheme.dark(AccentPalette palette) {
    final accent = palette.primaryOnDark;
    return DaylightTheme(
      brightness: Brightness.dark,
      background: const Color(0xFF0A0A0C),
      glassFill: const Color(0xA61A1A1F),
      glassFillStrong: const Color(0xCC1C1C21),
      glassBorder: const Color(0x17FFFFFF),
      glassHighlight: const Color(0x0FFFFFFF),
      shadow: const Color(0x73000000),
      textPrimary: const Color(0xFFF5F5F7),
      textSecondary: const Color(0xFFA1A1A8),
      textTertiary: const Color(0xFF6B6B73),
      accent: accent,
      accentSecondary: palette.secondaryOnDark,
      accentSoft: accent.withValues(alpha: 0.18),
      onAccent: const Color(0xFF1A1206),
      accentGradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [accent, palette.secondaryOnDark],
      ),
      success: const Color(0xFF4CC38A),
      danger: const Color(0xFFFF6369),
      warning: const Color(0xFFF1B24A),
      divider: const Color(0x14FFFFFF),
      blurSigma: 28,
      scrim: const Color(0x8C000000),
      ambient: [
        accent.withValues(alpha: 0.16),
        palette.secondaryOnDark.withValues(alpha: 0.09),
        const Color(0xFF6E4B8C).withValues(alpha: 0.10),
      ],
    );
  }

  final Brightness brightness;

  /// Page background painted behind everything (under the ambient fields).
  final Color background;

  /// Translucent fill for non-blurred glass (list cards).
  final Color glassFill;

  /// Denser fill for blurred glass (nav bar, sheets, hero cards) so text stays
  /// readable whatever scrolls underneath.
  final Color glassFillStrong;

  /// Fine hairline border for glass surfaces.
  final Color glassBorder;

  /// Top reflection tint blended into glass fills.
  final Color glassHighlight;

  /// Soft shadow colour (warm grey in light mode).
  final Color shadow;

  final Color textPrimary;
  final Color textSecondary;
  final Color textTertiary;

  final Color accent;
  final Color accentSecondary;

  /// Accent at low opacity for selected backgrounds, chips, indicators.
  final Color accentSoft;

  /// Foreground on top of a solid accent fill.
  final Color onAccent;

  /// Subtle two-stop accent gradient (rings, primary buttons).
  final LinearGradient accentGradient;

  final Color success;
  final Color danger;
  final Color warning;
  final Color divider;

  /// Backdrop blur sigma for frosted surfaces.
  final double blurSigma;

  /// Modal barrier colour.
  final Color scrim;

  /// Three soft colour fields painted by `AmbientBackground`.
  final List<Color> ambient;

  bool get isDark => brightness == Brightness.dark;

  @override
  DaylightTheme copyWith({
    Brightness? brightness,
    Color? background,
    Color? glassFill,
    Color? glassFillStrong,
    Color? glassBorder,
    Color? glassHighlight,
    Color? shadow,
    Color? textPrimary,
    Color? textSecondary,
    Color? textTertiary,
    Color? accent,
    Color? accentSecondary,
    Color? accentSoft,
    Color? onAccent,
    LinearGradient? accentGradient,
    Color? success,
    Color? danger,
    Color? warning,
    Color? divider,
    double? blurSigma,
    Color? scrim,
    List<Color>? ambient,
  }) {
    return DaylightTheme(
      brightness: brightness ?? this.brightness,
      background: background ?? this.background,
      glassFill: glassFill ?? this.glassFill,
      glassFillStrong: glassFillStrong ?? this.glassFillStrong,
      glassBorder: glassBorder ?? this.glassBorder,
      glassHighlight: glassHighlight ?? this.glassHighlight,
      shadow: shadow ?? this.shadow,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textTertiary: textTertiary ?? this.textTertiary,
      accent: accent ?? this.accent,
      accentSecondary: accentSecondary ?? this.accentSecondary,
      accentSoft: accentSoft ?? this.accentSoft,
      onAccent: onAccent ?? this.onAccent,
      accentGradient: accentGradient ?? this.accentGradient,
      success: success ?? this.success,
      danger: danger ?? this.danger,
      warning: warning ?? this.warning,
      divider: divider ?? this.divider,
      blurSigma: blurSigma ?? this.blurSigma,
      scrim: scrim ?? this.scrim,
      ambient: ambient ?? this.ambient,
    );
  }

  @override
  DaylightTheme lerp(covariant DaylightTheme? other, double t) {
    if (other == null) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    final ambientLength =
        ambient.length < other.ambient.length ? ambient.length : other.ambient.length;
    return DaylightTheme(
      brightness: t < 0.5 ? brightness : other.brightness,
      background: c(background, other.background),
      glassFill: c(glassFill, other.glassFill),
      glassFillStrong: c(glassFillStrong, other.glassFillStrong),
      glassBorder: c(glassBorder, other.glassBorder),
      glassHighlight: c(glassHighlight, other.glassHighlight),
      shadow: c(shadow, other.shadow),
      textPrimary: c(textPrimary, other.textPrimary),
      textSecondary: c(textSecondary, other.textSecondary),
      textTertiary: c(textTertiary, other.textTertiary),
      accent: c(accent, other.accent),
      accentSecondary: c(accentSecondary, other.accentSecondary),
      accentSoft: c(accentSoft, other.accentSoft),
      onAccent: c(onAccent, other.onAccent),
      accentGradient: LinearGradient.lerp(accentGradient, other.accentGradient, t)!,
      success: c(success, other.success),
      danger: c(danger, other.danger),
      warning: c(warning, other.warning),
      divider: c(divider, other.divider),
      blurSigma: lerpDouble(blurSigma, other.blurSigma, t)!,
      scrim: c(scrim, other.scrim),
      ambient: [
        for (var i = 0; i < ambientLength; i++) c(ambient[i], other.ambient[i]),
      ],
    );
  }
}

/// `context.dl` — shorthand access to the [DaylightTheme] extension.
extension DaylightThemeContext on BuildContext {
  DaylightTheme get dl =>
      Theme.of(this).extension<DaylightTheme>() ??
      (Theme.of(this).brightness == Brightness.dark
          ? DaylightTheme.dark(AccentPalette.amber)
          : DaylightTheme.light(AccentPalette.amber));
}
