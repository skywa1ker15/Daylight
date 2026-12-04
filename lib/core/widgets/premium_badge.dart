import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_text.dart';
import '../../app/theme/tokens.dart';

/// "Plus" marker for Daylight Plus features. Always gold (independent of the
/// user's accent) so premium reads consistently.
class PremiumBadge extends StatelessWidget {
  const PremiumBadge({super.key, this.compact = false, this.label = 'Plus'});

  /// Icon-only circle.
  final bool compact;
  final String label;

  static const LinearGradient gradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFE8912D), Color(0xFFF2C14E)],
  );

  @override
  Widget build(BuildContext context) {
    const fg = Color(0xFF2A1A05);
    return Semantics(
      label: 'Daylight Plus',
      excludeSemantics: true,
      child: Container(
        padding: compact
            ? const EdgeInsets.all(Space.xs)
            : const EdgeInsets.symmetric(horizontal: Space.sm, vertical: 3),
        decoration: BoxDecoration(
          gradient: gradient,
          borderRadius: BorderRadius.circular(Radii.pill),
          boxShadow: const [
            BoxShadow(color: Color(0x33E8912D), blurRadius: 10, offset: Offset(0, 3)),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.auto_awesome_rounded, size: compact ? 12 : 13, color: fg),
            if (!compact) ...[
              const SizedBox(width: 3),
              Text(label, style: AppText.overline.copyWith(color: fg, fontSize: 11, letterSpacing: 0.3)),
            ],
          ],
        ),
      ),
    );
  }
}
