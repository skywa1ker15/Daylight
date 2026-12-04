import 'dart:async';

import 'package:daylight/app/routes.dart';
import 'package:daylight/core/services/service_providers.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:daylight/features/notifications/application/notification_settings_controller.dart';
import 'package:daylight/features/notifications/presentation/notification_route_listener.dart';
import 'package:daylight/features/notifications/presentation/notification_settings_screen.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/services/fakes.dart';
import '../../shared/harness.dart';

class _App {
  _App(this.h);
  final Harness h;
  final FakeNotificationService notifications = FakeNotificationService();
  int settingsOpened = 0;
  bool settingsOpenResult = true;
  late GoRouter router;

  Future<void> pump(
    WidgetTester tester, {
    bool premium = false,
    ThemeMode mode = ThemeMode.light,
    Widget Function(Widget child)? wrapShell,
    String initial = Routes.notificationSettings,
  }) async {
    Haptics.enabled = false;
    tester.view.physicalSize = const Size(1170, 7000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    Widget stub(GoRouterState s) => Scaffold(body: Center(child: Text('stub:${s.uri.path}')));
    router = GoRouter(
      initialLocation: initial,
      routes: [
        GoRoute(
          path: Routes.today,
          builder: (_, s) => wrapShell == null ? stub(s) : wrapShell(stub(s)),
        ),
        GoRoute(path: Routes.notificationSettings, builder: (_, _) => const NotificationSettingsScreen()),
        GoRoute(path: Routes.premium, builder: (_, s) => stub(s)),
        GoRoute(path: Routes.dailyReset, builder: (_, s) => stub(s)),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(h.db),
          clockProvider.overrideWithValue(h.clock),
          notificationServiceProvider.overrideWithValue(notifications),
          premiumProvider.overrideWithValue(premium),
          openSystemNotificationSettingsProvider.overrideWithValue(() async {
            settingsOpened++;
            return settingsOpenResult;
          }),
        ],
        child: MaterialApp.router(
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: mode,
          routerConfig: router,
          builder: (context, child) => AmbientBackground(child: child!),
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 15)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle();
  }

  Future<T> db<T>(WidgetTester tester, Future<T> Function() body) async => (await tester.runAsync(body)) as T;
}

Finder _switchIn(String title) =>
    find.descendant(of: find.widgetWithText(DaylightSwitchTile, title), matching: find.byType(Switch));

/// Unmounts the tree inside the test so drift's stream-cache timers (started
/// when providers cancel their queries) run before invariants are checked.
void appTest(String name, Future<void> Function(WidgetTester tester) body) {
  testWidgets(name, (tester) async {
    await body(tester);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 10));
  });
}

void main() {
  late Harness h;
  setUp(() => h = Harness());
  tearDown(() => h.dispose());

  appTest('master switch turns reminders on and reschedules', (tester) async {
    final app = _App(h);
    await app.pump(tester);
    expect(find.text('Notifications are allowed on this device'), findsOneWidget);

    await tester.tap(_switchIn('Allow reminders'));
    await app.settle(tester);
    expect(await app.db(tester, h.prefs.notificationsEnabled), isTrue);
    expect(app.notifications.rescheduleAllCalls, 1);
  });

  appTest('sub-toggles are disabled while reminders are off', (tester) async {
    final app = _App(h);
    await app.pump(tester);
    final morning = tester.widget<DaylightSwitchTile>(find.widgetWithText(DaylightSwitchTile, 'Morning reminder'));
    expect(morning.onChanged, isNull);
  });

  appTest('toggles persist and trigger rescheduling', (tester) async {
    await h.prefs.setNotificationsEnabled(true);
    final app = _App(h);
    await app.pump(tester);

    await tester.tap(_switchIn('Morning reminder'));
    await app.settle(tester);
    await tester.tap(_switchIn('Daily Reset reminder'));
    await app.settle(tester);
    await tester.tap(_switchIn('Habit reminders'));
    await app.settle(tester);
    await tester.tap(_switchIn('Routine reminders'));
    await app.settle(tester);

    expect(await app.db(tester, h.prefs.morningReminderEnabled), isFalse);
    expect(await app.db(tester, h.prefs.eveningReminderEnabled), isFalse);
    expect(await app.db(tester, h.prefs.habitRemindersEnabled), isFalse);
    expect(await app.db(tester, h.prefs.routineRemindersEnabled), isFalse);
    expect(app.notifications.rescheduleAllCalls, 4);
  });

  appTest('morning time defaults to the profile and can be changed', (tester) async {
    await h.prefs.setNotificationsEnabled(true);
    final app = _App(h);
    await app.pump(tester);
    expect(find.text('7:00 AM'), findsOneWidget);
    expect(find.text('9:00 PM'), findsOneWidget);

    await tester.tap(find.text('Morning time'));
    await app.settle(tester);
    expect(find.text('Save · 7:00 AM'), findsOneWidget);
    // Scroll the hour wheel down one item (7 → 8).
    await tester.drag(find.text('7').last, const Offset(0, -44));
    await app.settle(tester);
    await tester.tap(find.text('Save · 8:00 AM'));
    await app.settle(tester);

    expect((await app.db(tester, h.profile.get)).morningMinutes, 480);
    expect(find.text('8:00 AM'), findsOneWidget);
    expect(app.notifications.rescheduleAllCalls, 1);
  });

  appTest('streak guard is locked for free users and offers Plus', (tester) async {
    await h.prefs.setNotificationsEnabled(true);
    final app = _App(h);
    await app.pump(tester);

    final tile = tester.widget<DaylightSwitchTile>(find.widgetWithText(DaylightSwitchTile, 'Streak guard'));
    expect(tile.locked, isTrue);
    expect(find.textContaining('cancelled automatically'), findsOneWidget);

    await tester.tap(find.widgetWithText(DaylightSwitchTile, 'Streak guard'));
    await app.settle(tester);
    expect(find.text('Streak guard is a Plus feature'), findsOneWidget);
    await tester.tap(find.text('See Daylight Plus'));
    await app.settle(tester);
    expect(find.text('stub:/premium'), findsOneWidget);
    expect(await app.db(tester, h.prefs.streakGuardEnabled), isFalse);
  });

  appTest('Plus members can turn on the streak guard', (tester) async {
    await h.prefs.setNotificationsEnabled(true);
    final app = _App(h);
    await app.pump(tester, premium: true);
    await tester.tap(_switchIn('Streak guard'));
    await app.settle(tester);
    expect(await app.db(tester, h.prefs.streakGuardEnabled), isTrue);
    expect(app.notifications.rescheduleAllCalls, 1);
  });

  appTest('denied permission: allow, then system settings guidance', (tester) async {
    final app = _App(h);
    app.notifications.permission = NotificationPermission.denied;
    await app.pump(tester);

    expect(find.text('Notifications are blocked'), findsOneWidget);
    await tester.tap(find.text('Allow notifications'));
    await app.settle(tester);

    // The request was refused: only system settings can help now.
    expect(find.text('Notifications are turned off for Daylight'), findsOneWidget);
    await tester.tap(find.text('Open system settings'));
    await app.settle(tester);
    expect(app.settingsOpened, 1);

    await tester.tap(find.text('How to turn them on'));
    await app.settle(tester);
    expect(find.text('Turn on notifications'), findsOneWidget);

    app.notifications.permission = NotificationPermission.granted;
    await tester.tap(find.text('I\'ve turned them on'));
    await app.settle(tester);
    expect(find.text('Notifications are allowed on this device'), findsOneWidget);
  });

  appTest('enabling reminders with blocked permission keeps them off', (tester) async {
    final app = _App(h);
    app.notifications.permission = NotificationPermission.denied;
    await app.pump(tester);
    await tester.tap(_switchIn('Allow reminders'));
    await app.settle(tester);
    expect(await app.db(tester, h.prefs.notificationsEnabled), isFalse);
    expect(find.textContaining('Notifications are blocked for Daylight'), findsOneWidget);
  });

  appTest('renders in dark mode', (tester) async {
    final app = _App(h);
    await app.pump(tester, mode: ThemeMode.dark);
    expect(find.text('Allow reminders'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  appTest('notification taps open their route', (tester) async {
    NotificationRouteListener.resetLaunchHandling();
    final app = _App(h);
    await app.pump(
      tester,
      initial: Routes.today,
      wrapShell: (child) => NotificationRouteListener(child: child),
    );
    expect(find.text('stub:/today'), findsOneWidget);

    app.notifications.tapController.add(Routes.dailyReset);
    await app.settle(tester);
    expect(find.text('stub:/daily-reset'), findsOneWidget);

    // Unsafe payloads are ignored.
    expect(NotificationRouteListener.isSafeRoute('https://evil.example'), isFalse);
    expect(NotificationRouteListener.isSafeRoute('//evil.example'), isFalse);
    // Let the reminder sync debounce run before the tree is torn down.
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 700)));
    unawaited(Future<void>.value());
  });
}
