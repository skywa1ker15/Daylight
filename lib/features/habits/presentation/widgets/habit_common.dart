import 'package:daylight/core/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// Placeholder cards while habit data loads.
class HabitListSkeleton extends StatelessWidget {
  const HabitListSkeleton({super.key, this.count = 3, this.height = 68});

  final int count;
  final double height;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return Semantics(
      label: 'Loading habits',
      child: Column(
        children: [
          for (var i = 0; i < count; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.sm),
              child: GlassCard(
                height: height,
                padding: const EdgeInsets.symmetric(horizontal: Space.lg),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(color: dl.divider, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: Space.md),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 120,
                            height: 12,
                            decoration: BoxDecoration(color: dl.divider, borderRadius: BorderRadius.circular(6)),
                          ),
                          const SizedBox(height: Space.sm),
                          Container(
                            width: 72,
                            height: 10,
                            decoration: BoxDecoration(color: dl.divider, borderRadius: BorderRadius.circular(5)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Friendly error card with a retry action.
class HabitErrorCard extends StatelessWidget {
  const HabitErrorCard({super.key, required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.cloud_off_rounded, color: dl.warning, size: 22),
              const SizedBox(width: Space.sm),
              Expanded(child: Text(message, style: AppText.bodyStrong.copyWith(color: dl.textPrimary))),
            ],
          ),
          const SizedBox(height: Space.md),
          DaylightButton.secondary(
            label: 'Try again',
            icon: Icons.refresh_rounded,
            expand: false,
            size: DaylightButtonSize.compact,
            onPressed: onRetry,
          ),
        ],
      ),
    );
  }
}
