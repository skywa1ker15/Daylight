import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_text.dart';
import '../../app/theme/daylight_theme.dart';
import '../../app/theme/tokens.dart';
import '../utilities/haptics.dart';
import '../utilities/motion.dart';
import 'glass_card.dart';

/// One destination of the [GlassNavBar].
@immutable
class GlassNavDestination {
  const GlassNavDestination({required this.icon, required this.label, this.selectedIcon});

  final IconData icon;
  final IconData? selectedIcon;
  final String label;
}

/// The five primary tabs, in shell branch order.
const List<GlassNavDestination> kDaylightDestinations = [
  GlassNavDestination(icon: Icons.wb_sunny_rounded, label: 'Today'),
  GlassNavDestination(icon: Icons.task_alt_rounded, label: 'Habits'),
  GlassNavDestination(icon: Icons.event_repeat_rounded, label: 'Routines'),
  GlassNavDestination(icon: Icons.insights_rounded, label: 'Insights'),
  GlassNavDestination(icon: Icons.person_rounded, label: 'Profile'),
];

/// Height of the floating pill (excluding its outer margin / safe area).
const double kGlassNavBarHeight = 64;

/// Floating, frosted pill navigation bar with a sliding active indicator.
///
/// Use as `Scaffold.bottomNavigationBar` with `extendBody: true`; scrollable
/// content then receives the bar's height as bottom padding automatically.
class GlassNavBar extends StatelessWidget {
  const GlassNavBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
    this.destinations = kDaylightDestinations,
  });

  final int currentIndex;

  /// Called for every tap, including on the current tab (re-tap lets the
  /// shell pop that tab to its root).
  final ValueChanged<int> onTap;
  final List<GlassNavDestination> destinations;

  /// Total vertical space the bar occupies at the bottom of the screen.
  static double occupiedHeight(BuildContext context) {
    final bottom = MediaQuery.viewPaddingOf(context).bottom;
    return kGlassNavBarHeight + Space.sm + (bottom > Space.md ? bottom : Space.md);
  }

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final motion = Motion.of(context);
    final safeBottom = MediaQuery.viewPaddingOf(context).bottom;
    final radius = BorderRadius.circular(kGlassNavBarHeight / 2);
    final count = destinations.length;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        Space.xl,
        Space.sm,
        Space.xl,
        safeBottom > Space.md ? safeBottom : Space.md,
      ),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Container(
            height: kGlassNavBarHeight,
            decoration: BoxDecoration(
              borderRadius: radius,
              boxShadow: GlassStyle.shadow(dl, elevation: 1.3),
            ),
            child: ClipRRect(
              borderRadius: radius,
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: dl.blurSigma, sigmaY: dl.blurSigma),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: GlassStyle.fill(dl, strong: true),
                    borderRadius: radius,
                    border: GlassStyle.border(dl),
                  ),
                  child: Semantics(
                    container: true,
                    explicitChildNodes: true,
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final itemWidth = constraints.maxWidth / count;
                        final index = currentIndex.clamp(0, count - 1);
                        return Stack(
                          children: [
                            AnimatedPositioned(
                              key: const ValueKey('glass-nav-indicator'),
                              duration: motion.medium,
                              curve: Motion.spring,
                              left: index * itemWidth + 6,
                              top: 6,
                              bottom: 6,
                              width: itemWidth - 12,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: dl.accentSoft,
                                  borderRadius: BorderRadius.circular(kGlassNavBarHeight / 2 - 6),
                                ),
                              ),
                            ),
                            Row(
                              children: [
                                for (var i = 0; i < count; i++)
                                  SizedBox(
                                    width: itemWidth,
                                    child: _NavItem(
                                      destination: destinations[i],
                                      selected: i == index,
                                      onTap: () {
                                        if (i != index) Haptics.selection();
                                        onTap(i);
                                      },
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({required this.destination, required this.selected, required this.onTap});

  final GlassNavDestination destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final motion = Motion.of(context);
    final color = selected ? dl.accent : dl.textSecondary;
    return Semantics(
      button: true,
      selected: selected,
      label: destination.label,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedScale(
              scale: selected ? 1.08 : 1,
              duration: motion.medium,
              curve: Motion.spring,
              child: TweenAnimationBuilder<Color?>(
                tween: ColorTween(end: color),
                duration: motion.fast,
                builder: (context, c, _) => Icon(
                  selected ? (destination.selectedIcon ?? destination.icon) : destination.icon,
                  size: 22,
                  color: c,
                ),
              ),
            ),
            const SizedBox(height: 3),
            AnimatedDefaultTextStyle(
              duration: motion.fast,
              style: AppText.overline.copyWith(
                fontSize: 10.5,
                letterSpacing: 0.1,
                color: color,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              ),
              child: Text(destination.label, maxLines: 1, overflow: TextOverflow.fade, softWrap: false),
            ),
          ],
        ),
      ),
    );
  }
}
