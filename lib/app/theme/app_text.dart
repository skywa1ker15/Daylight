import 'package:flutter/widgets.dart';

/// Daylight typography scale.
///
/// Styles carry no colour so they inherit the ambient text colour from the
/// theme (`textPrimary`). Tint with `.copyWith(color: context.dl.textSecondary)`.
abstract final class AppText {
  static const String _text = 'Inter';
  static const String _display = 'InterDisplay';

  static const List<FontFeature> _tabular = [FontFeature.tabularFigures()];

  /// Hero numbers (progress %, streak counts on detail screens).
  static const TextStyle hero = TextStyle(
    fontFamily: _display,
    fontSize: 56,
    height: 1.0,
    fontWeight: FontWeight.w700,
    letterSpacing: -1.6,
    fontFeatures: _tabular,
  );

  /// Large screen titles ("Today", "Habits").
  static const TextStyle display = TextStyle(
    fontFamily: _display,
    fontSize: 34,
    height: 1.12,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.8,
  );

  /// Section / sheet titles.
  static const TextStyle title = TextStyle(
    fontFamily: _display,
    fontSize: 22,
    height: 1.2,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.4,
  );

  /// Card titles, list item primary text.
  static const TextStyle headline = TextStyle(
    fontFamily: _text,
    fontSize: 17,
    height: 1.3,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.2,
  );

  /// Default reading text.
  static const TextStyle body = TextStyle(
    fontFamily: _text,
    fontSize: 15,
    height: 1.45,
    fontWeight: FontWeight.w400,
    letterSpacing: -0.1,
  );

  /// Emphasised body text.
  static const TextStyle bodyStrong = TextStyle(
    fontFamily: _text,
    fontSize: 15,
    height: 1.45,
    fontWeight: FontWeight.w500,
    letterSpacing: -0.1,
  );

  /// Supporting text, metadata.
  static const TextStyle caption = TextStyle(
    fontFamily: _text,
    fontSize: 13,
    height: 1.35,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
  );

  /// Buttons, chips, tab labels.
  static const TextStyle label = TextStyle(
    fontFamily: _text,
    fontSize: 15,
    height: 1.2,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.1,
  );

  /// Small uppercase-friendly overline (section headers, badges).
  static const TextStyle overline = TextStyle(
    fontFamily: _text,
    fontSize: 12,
    height: 1.2,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.6,
  );

  /// Inline numbers that must not jitter while animating (tabular figures).
  static const TextStyle numeric = TextStyle(
    fontFamily: _display,
    fontSize: 22,
    height: 1.1,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.3,
    fontFeatures: _tabular,
  );
}
