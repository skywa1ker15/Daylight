import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/utilities/haptics.dart';
import '../core/widgets/ambient_background.dart';
import 'theme/app_theme.dart';

/// Wraps every route (via `MaterialApp.builder`): paints the ambient
/// background, styles the system bars for the active brightness, clamps
/// extreme text scaling and syncs haptics with reduced motion.
class DaylightAppFrame extends StatelessWidget {
  const DaylightAppFrame({super.key, required this.child});

  /// Text scale bounds: large enough for accessibility, small enough that
  /// glass cards and the nav bar keep their layout.
  static const double minTextScale = 0.85;
  static const double maxTextScale = 1.35;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    Haptics.enabled = !(MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    final brightness = Theme.of(context).brightness;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppTheme.overlayStyleFor(brightness),
      child: MediaQuery.withClampedTextScaling(
        minScaleFactor: minTextScale,
        maxScaleFactor: maxTextScale,
        child: AmbientBackground(child: child),
      ),
    );
  }
}
