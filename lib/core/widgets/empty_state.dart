import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_text.dart';
import '../../app/theme/daylight_theme.dart';
import '../../app/theme/tokens.dart';
import '../utilities/motion.dart';
import 'daylight_button.dart';
import 'glass_card.dart';

/// Friendly empty / zero-data state: icon in a soft glass circle, title,
/// message and an optional call to action. Gently rises in on first show.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.compact = false,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  /// Smaller layout for use inside cards.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final motion = Motion.of(context);
    final circle = compact ? 56.0 : 76.0;

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: circle,
          height: circle,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: GlassStyle.fill(dl, strong: true, tint: dl.accent),
            border: GlassStyle.border(dl),
            boxShadow: [
              BoxShadow(
                color: dl.accent.withValues(alpha: 0.18),
                blurRadius: 30,
                spreadRadius: -4,
              ),
            ],
          ),
          child: Icon(icon, size: circle * 0.42, color: dl.accent),
        ),
        SizedBox(height: compact ? Space.md : Space.xl),
        Text(
          title,
          textAlign: TextAlign.center,
          style: (compact ? AppText.headline : AppText.title).copyWith(color: dl.textPrimary),
        ),
        const SizedBox(height: Space.sm),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Text(
            message,
            textAlign: TextAlign.center,
            style: AppText.body.copyWith(color: dl.textSecondary),
          ),
        ),
        if (actionLabel != null && onAction != null) ...[
          SizedBox(height: compact ? Space.lg : Space.xxl),
          DaylightButton(
            label: actionLabel!,
            onPressed: onAction,
            expand: false,
            size: compact ? DaylightButtonSize.compact : DaylightButtonSize.regular,
          ),
        ],
      ],
    );

    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: Space.xxl,
        vertical: compact ? Space.lg : Space.xxxl,
      ),
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: motion.slow,
        curve: Motion.emphasizedCurve,
        builder: (context, t, child) => Opacity(
          opacity: t,
          child: Transform.translate(offset: Offset(0, 12 * (1 - t)), child: child),
        ),
        child: Center(child: content),
      ),
    );
  }
}
