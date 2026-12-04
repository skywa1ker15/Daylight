import 'package:flutter/services.dart';

/// Thin wrapper over [HapticFeedback] so feedback is consistent app-wide.
///
/// Feedback is skipped while [enabled] is false. `DaylightApp` keeps it in
/// sync with the platform reduced-motion / accessibility setting, and tests
/// may switch it off.
abstract final class Haptics {
  /// Global switch (synced with the platform "reduce motion" setting).
  static bool enabled = true;

  /// Taps on cards, toggles of secondary controls.
  static Future<void> light() => _run(HapticFeedback.lightImpact);

  /// Primary button presses, important toggles.
  static Future<void> medium() => _run(HapticFeedback.mediumImpact);

  /// Destructive confirmations.
  static Future<void> heavy() => _run(HapticFeedback.heavyImpact);

  /// Picker / tab / segment changes.
  static Future<void> selection() => _run(HapticFeedback.selectionClick);

  /// Completing a habit, routine or Daily Reset. Kept to a single firm
  /// impact (no timers) so it is safe to call from anywhere, tests included.
  static Future<void> success() => _run(HapticFeedback.mediumImpact);

  /// Validation problems / blocked actions.
  static Future<void> warning() => _run(HapticFeedback.vibrate);

  static Future<void> _run(Future<void> Function() effect) async {
    if (!enabled) return;
    try {
      await effect();
    } on PlatformException {
      // Devices without a vibrator: feedback is best-effort only.
    } on MissingPluginException {
      // Non-mobile hosts.
    }
  }
}
