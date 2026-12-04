import 'dart:async';

import 'package:daylight/core/services/service_providers.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'notification_settings_controller.dart';

/// Keeps scheduled reminders in step with the user's data while the app runs.
///
/// Builds on the platform [reminderSchedulerProvider] (which reschedules,
/// debounced, whenever habits, routines, reminder preferences, reminder
/// times, today's open habits, the date or the premium status change) and
/// adds what it doesn't cover:
///
/// * the profile's time zone changing,
/// * the app returning to the foreground (the user may have changed the
///   notification permission or the device clock / zone in system settings),
/// * cancelling the Daylight Plus streak guard **immediately** when the last
///   open habit of the day is completed (no waiting for the debounce).
///
/// Activated by `NotificationRouteListener` in the app shell.
final reminderSyncProvider = Provider<ReminderSync>((ref) {
  ref.watch(reminderSchedulerProvider);
  final sync = ReminderSync(ref.watch(notificationServiceProvider));
  ref.onDispose(sync.dispose);

  ref.listen<String?>(profileProvider.select((p) => p.value?.timezone), (prev, next) {
    if (prev != null && next != null && prev != next) sync.scheduleSoon();
  });

  ref.listen<int?>(
    todayHabitStatusProvider.select((s) => s.value?.where((h) => h.isDue && !h.isDone).length),
    (prev, next) {
      if (next == 0 && prev != null && prev > 0) unawaited(sync.cancelStreakGuard());
    },
  );

  final lifecycle = AppLifecycleListener(
    onResume: () {
      unawaited(ref.read(notificationPermissionViewProvider.notifier).refresh());
      sync.scheduleSoon();
    },
  );
  ref.onDispose(lifecycle.dispose);
  return sync;
});

class ReminderSync {
  ReminderSync(this._service, {this.debounce = const Duration(milliseconds: 600)});

  final NotificationService _service;
  final Duration debounce;
  Timer? _timer;

  /// Debounced full reschedule.
  void scheduleSoon() {
    _timer?.cancel();
    _timer = Timer(debounce, () => unawaited(_service.rescheduleAll()));
  }

  /// Removes today's streak guard nudge (all habits are done).
  Future<void> cancelStreakGuard() async {
    try {
      await _service.cancel(ReminderPlanBuilder.streakGuardKey);
    } catch (e, st) {
      AppLogger.warning('Cancelling the streak guard failed.', e, st);
    }
  }

  void dispose() => _timer?.cancel();
}
