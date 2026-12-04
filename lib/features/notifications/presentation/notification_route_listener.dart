import 'dart:async';

import 'package:daylight/app/routes.dart';
import 'package:daylight/core/services/service_providers.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../application/reminder_sync.dart';

/// Placed in the app shell: keeps reminders in sync ([reminderSyncProvider])
/// and opens the screen a tapped notification points to — both while the
/// app is running (the stream behind [notificationTapsProvider]) and on a cold start from a
/// notification ([NotificationService.launchRoute]).
class NotificationRouteListener extends ConsumerStatefulWidget {
  const NotificationRouteListener({super.key, required this.child});

  final Widget child;

  /// The launch notification is handled once per process, even if the
  /// shell is rebuilt.
  static bool _launchHandled = false;

  @visibleForTesting
  static void resetLaunchHandling() => _launchHandled = false;

  /// Whether [route] is an in-app location we may navigate to.
  static bool isSafeRoute(String route) =>
      route.startsWith('/') && !route.startsWith('//') && !route.contains('://');

  @override
  ConsumerState<NotificationRouteListener> createState() => _NotificationRouteListenerState();
}

class _NotificationRouteListenerState extends ConsumerState<NotificationRouteListener> {
  StreamSubscription<String>? _taps;

  @override
  void initState() {
    super.initState();
    // Subscribed to the same stream that backs [notificationTapsProvider]
    // directly, so tapping the same notification twice navigates twice
    // (a provider would de-duplicate equal consecutive values).
    _taps = ref.read(notificationServiceProvider).taps.listen(_open);
    if (!NotificationRouteListener._launchHandled) {
      NotificationRouteListener._launchHandled = true;
      unawaited(_openLaunchRoute());
    }
  }

  Future<void> _openLaunchRoute() async {
    String? route;
    try {
      route = await ref.read(notificationServiceProvider).launchRoute();
    } catch (_) {
      route = null;
    }
    if (route != null) _open(route);
  }

  void _open(String route) {
    if (!mounted || !NotificationRouteListener.isSafeRoute(route)) return;
    final router = GoRouter.maybeOf(context);
    if (router == null) return;
    final path = Uri.parse(route).path;
    if (Routes.tabs.contains(path)) {
      router.go(route);
    } else {
      router.push(route);
    }
  }

  @override
  void dispose() {
    unawaited(_taps?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(reminderSyncProvider);
    return widget.child;
  }
}
