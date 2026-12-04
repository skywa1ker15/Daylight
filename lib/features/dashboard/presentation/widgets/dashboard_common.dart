import 'package:daylight/core/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// Fades and lifts its child in once, delayed by [index] for a gentle
/// top-to-bottom stagger. Shows the child immediately under reduced motion.
class StaggeredEntrance extends StatefulWidget {
  const StaggeredEntrance({super.key, required this.index, required this.child});

  final int index;
  final Widget child;

  static const Duration step = Duration(milliseconds: 70);

  @override
  State<StaggeredEntrance> createState() => _StaggeredEntranceState();
}

class _StaggeredEntranceState extends State<StaggeredEntrance> with SingleTickerProviderStateMixin {
  late final int _delayMs = StaggeredEntrance.step.inMilliseconds * widget.index.clamp(0, 8);
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: Motion.slowBase + Duration(milliseconds: _delayMs + 150),
  );
  late final Animation<double> _t = CurvedAnimation(
    parent: _controller,
    curve: Interval(_delayMs / _controller.duration!.inMilliseconds, 1, curve: Motion.emphasizedCurve),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (Motion.isReduced(context)) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _t,
      builder: (context, child) => Opacity(
        opacity: _t.value.clamp(0.0, 1.0),
        child: Transform.translate(offset: Offset(0, 18 * (1 - _t.value)), child: child),
      ),
      child: widget.child,
    );
  }
}

/// A soft call-to-action card used inside sections ("Add your first habit").
class InlinePrompt extends StatelessWidget {
  const InlinePrompt({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String message;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return GlassCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.md + 2),
      child: Row(
        children: [
          TileIcon(icon: icon, size: 40),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppText.bodyStrong.copyWith(color: dl.textPrimary)),
                const SizedBox(height: Space.xxs),
                Text(message, style: AppText.caption.copyWith(color: dl.textSecondary)),
              ],
            ),
          ),
          Icon(Icons.add_rounded, color: dl.accent, size: 22),
        ],
      ),
    );
  }
}

/// A quiet, card-less line for calm states ("No habits scheduled today").
class QuietNote extends StatelessWidget {
  const QuietNote({super.key, required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.xs, vertical: Space.sm),
      child: Row(
        children: [
          Icon(icon, size: 18, color: dl.textTertiary),
          const SizedBox(width: Space.sm),
          Expanded(child: Text(text, style: AppText.body.copyWith(color: dl.textSecondary))),
        ],
      ),
    );
  }
}

/// Small rounded status label ("Reviewed", "Done").
class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.label, required this.color, this.icon});

  final String label;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Space.sm + 2, vertical: Space.xs),
      decoration: BoxDecoration(
        color: color.withValues(alpha: dl.isDark ? 0.20 : 0.13),
        borderRadius: BorderRadius.circular(Radii.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 15, color: color),
            const SizedBox(width: Space.xs),
          ],
          Text(label, style: AppText.label.copyWith(color: color)),
        ],
      ),
    );
  }
}

/// Inline error card with a retry action for a dashboard section.
class SectionError extends StatelessWidget {
  const SectionError({super.key, required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return GlassCard(
      child: Row(
        children: [
          Icon(Icons.error_rounded, color: dl.danger, size: 22),
          const SizedBox(width: Space.md),
          Expanded(child: Text(message, style: AppText.body.copyWith(color: dl.textSecondary))),
          DaylightButton.ghost(label: 'Retry', onPressed: onRetry, size: DaylightButtonSize.compact),
        ],
      ),
    );
  }
}

/// Placeholder rows while a section loads.
class SectionLoading extends StatelessWidget {
  const SectionLoading({super.key, this.rows = 2});

  final int rows;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return Semantics(
      label: 'Loading',
      child: Column(
        children: [
          for (var i = 0; i < rows; i++)
            Padding(
              padding: EdgeInsets.only(bottom: i == rows - 1 ? 0 : Space.sm),
              child: GlassCard(
                height: 64,
                padding: EdgeInsets.zero,
                child: Center(
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: Space.lg),
                    height: 10,
                    decoration: BoxDecoration(
                      color: dl.textTertiary.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(Radii.pill),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
