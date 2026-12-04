import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/utilities/motion.dart';
import '../core/widgets/glass_nav_bar.dart';
import '../features/notifications/presentation/notification_route_listener.dart';

/// Hosts the five primary tabs (one navigator per tab, state preserved by
/// `StatefulShellRoute.indexedStack`) under the floating [GlassNavBar].
///
/// Android back: on any tab other than Today, back returns to Today; on
/// Today it exits the app. Re-tapping the active tab pops it to its root.
class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with SingleTickerProviderStateMixin {
  late final AnimationController _fade = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
    value: 1,
  );
  late final Animation<double> _opacity = Tween<double>(begin: 0.35, end: 1).animate(
    CurvedAnimation(parent: _fade, curve: Motion.standard),
  );

  @override
  void didUpdateWidget(AppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.navigationShell.currentIndex != widget.navigationShell.currentIndex &&
        !Motion.isReduced(context)) {
      _fade.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  void _goBranch(int index) {
    widget.navigationShell.goBranch(
      index,
      initialLocation: index == widget.navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    final index = widget.navigationShell.currentIndex;
    // Keeps reminders in sync and opens routes from tapped notifications.
    return NotificationRouteListener(child: PopScope(
      canPop: index == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && index != 0) _goBranch(0);
      },
      child: Scaffold(
        extendBody: true,
        backgroundColor: const Color(0x00000000),
        body: FadeTransition(opacity: _opacity, child: widget.navigationShell),
        bottomNavigationBar: GlassNavBar(currentIndex: index, onTap: _goBranch),
      ),
    ));
  }
}
