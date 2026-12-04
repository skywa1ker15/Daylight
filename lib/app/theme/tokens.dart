/// Spacing, radius and stroke tokens for the Daylight design system.
///
/// Every padding, gap and corner radius in the app should come from these
/// scales so screens share one rhythm.
library;

/// 4-pt based spacing scale.
abstract final class Space {
  static const double xxs = 2;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double xxxl = 32;
  static const double huge = 48;

  /// Horizontal inset used by every screen's main content column.
  static const double screen = 20;
}

/// Corner radius scale (continuous-looking rounded rectangles).
abstract final class Radii {
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 22;
  static const double xl = 28;

  /// Fully rounded pill.
  static const double pill = 999;
}

/// Hairline stroke widths for glass borders and dividers.
abstract final class Strokes {
  static const double hairline = 0.5;
  static const double fine = 0.75;
  static const double regular = 1;
}
