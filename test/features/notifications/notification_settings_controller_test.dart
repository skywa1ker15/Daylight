import 'package:daylight/core/errors/app_exception.dart';
import 'package:daylight/core/services/service_providers.dart';
import 'package:daylight/features/notifications/application/notification_settings_controller.dart';
import 'package:daylight/features/notifications/application/reminder_sync.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/services/fakes.dart';
import '../../shared/harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Harness h;
  late FakeNotificationService notifications;

  setUp(() {
    h = Harness();
    notifications = FakeNotificationService();
  });
  tearDown(() => h.dispose());

  ProviderContainer container({bool premium = false}) {
    final c = ProviderContainer(overrides: [
      databaseProvider.overrideWithValue(h.db),
      clockProvider.overrideWithValue(h.clock),
      notificationServiceProvider.overrideWithValue(notifications),
      premiumProvider.overrideWithValue(premium),
    ]);
    addTearDown(c.dispose);
    return c;
  }

  group('NotificationSettingsController', () {
    test('settings stream reflects defaults and persisted changes', () async {
      final c = container();
      final sub = c.listen(notificationSettingsProvider, (_, _) {});
      addTearDown(sub.close);
      var s = await c.read(notificationSettingsProvider.future);
      expect(s.enabled, isFalse);
      expect(s.morning, isTrue);
      expect(s.streakGuard, isFalse);

      await c.read(notificationSettingsControllerProvider).setMorning(false);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      s = c.read(notificationSettingsProvider).value!;
      expect(s.morning, isFalse);
    });

    test('each toggle persists and reschedules immediately', () async {
      final c = container();
      final ctrl = c.read(notificationSettingsControllerProvider);
      await ctrl.setEvening(false);
      await ctrl.setHabitReminders(false);
      await ctrl.setRoutineReminders(false);
      expect(await h.prefs.eveningReminderEnabled(), isFalse);
      expect(await h.prefs.habitRemindersEnabled(), isFalse);
      expect(await h.prefs.routineRemindersEnabled(), isFalse);
      expect(notifications.rescheduleAllCalls, 3);
    });

    test('enabling with permission granted persists and reschedules', () async {
      final c = container();
      expect(await c.read(notificationSettingsControllerProvider).setEnabled(true), MasterToggleResult.enabled);
      expect(await h.prefs.notificationsEnabled(), isTrue);
      expect(notifications.rescheduleAllCalls, 1);
    });

    test('enabling while permission is denied asks, and stays off when refused', () async {
      notifications.permission = NotificationPermission.denied;
      final c = container();
      final result = await c.read(notificationSettingsControllerProvider).setEnabled(true);
      expect(result, MasterToggleResult.permissionDenied);
      expect(await h.prefs.notificationsEnabled(), isFalse);
      expect(notifications.rescheduleAllCalls, 0);
      final view = c.read(notificationPermissionViewProvider).value!;
      expect(view.needsSystemSettings, isTrue);
    });

    test('turning reminders off persists and reschedules (cancels)', () async {
      await h.prefs.setNotificationsEnabled(true);
      final c = container();
      expect(await c.read(notificationSettingsControllerProvider).setEnabled(false), MasterToggleResult.disabled);
      expect(await h.prefs.notificationsEnabled(), isFalse);
      expect(notifications.rescheduleAllCalls, 1);
    });

    test('streak guard is Plus-only', () async {
      final free = container();
      await expectLater(
        free.read(notificationSettingsControllerProvider).setStreakGuard(true),
        throwsA(isA<PremiumRequiredException>()),
      );
      expect(await h.prefs.streakGuardEnabled(), isFalse);
      expect(notifications.rescheduleAllCalls, 0);

      final plus = container(premium: true);
      await plus.read(notificationSettingsControllerProvider).setStreakGuard(true);
      expect(await h.prefs.streakGuardEnabled(), isTrue);
      expect(notifications.rescheduleAllCalls, 1);
    });

    test('reminder times are validated and saved to the profile', () async {
      final c = container();
      final ctrl = c.read(notificationSettingsControllerProvider);
      await ctrl.setMorningTime(6 * 60 + 30);
      await ctrl.setEveningTime(21 * 60 + 15);
      final profile = await h.profile.get();
      expect(profile.morningMinutes, 390);
      expect(profile.eveningMinutes, 1275);
      expect(notifications.rescheduleAllCalls, 2);
      await expectLater(ctrl.setMorningTime(24 * 60), throwsA(isA<ValidationException>()));
      await expectLater(ctrl.setEveningTime(-1), throwsA(isA<ValidationException>()));
    });
  });

  group('reminder sync', () {
    test('reschedules (debounced) when habits change', () async {
      final c = container();
      c.listen(reminderSyncProvider, (_, _) {});
      await Future<void>.delayed(const Duration(milliseconds: 900));
      final baseline = notifications.rescheduleAllCalls;
      expect(baseline, greaterThanOrEqualTo(1));

      await h.habits.create(
        const HabitDraft(name: 'Read', icon: 'book', color: 0xFF5B8DEF, reminderMinutes: 480),
        isPremium: false,
      );
      await h.habits.create(const HabitDraft(name: 'Walk', icon: 'moon', color: 0xFF5B8DEF), isPremium: false);
      await Future<void>.delayed(const Duration(milliseconds: 900));
      // Two quick changes collapse into one reschedule.
      expect(notifications.rescheduleAllCalls, baseline + 1);
    });

    test('reschedules when reminder preferences change', () async {
      final c = container();
      c.listen(reminderSyncProvider, (_, _) {});
      await Future<void>.delayed(const Duration(milliseconds: 900));
      final baseline = notifications.rescheduleAllCalls;
      await h.prefs.setNotificationsEnabled(true);
      await Future<void>.delayed(const Duration(milliseconds: 900));
      expect(notifications.rescheduleAllCalls, greaterThan(baseline));
    });

    test('cancels the streak guard as soon as the last open habit is done', () async {
      final habit =
          await h.habits.create(const HabitDraft(name: 'Read', icon: 'book', color: 0xFF5B8DEF), isPremium: false);
      final c = container(premium: true);
      c.listen(reminderSyncProvider, (_, _) {});
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await notifications.scheduleDaily('daily:streak_guard', 'Keep your streaks going', '1 open', 1200);
      expect(notifications.scheduled.containsKey('daily:streak_guard'), isTrue);

      await h.habits.complete(habit.id, h.today);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(notifications.scheduled.containsKey('daily:streak_guard'), isFalse);
    });
  });
}
