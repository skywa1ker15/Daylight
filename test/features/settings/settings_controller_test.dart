import 'package:daylight/core/errors/app_exception.dart';
import 'package:daylight/core/services/service_providers.dart';
import 'package:daylight/features/settings/application/settings_controller.dart';
import 'package:daylight/features/settings/application/settings_format.dart';
import 'package:daylight/features/settings/application/settings_providers.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/services/fakes.dart';
import '../../shared/harness.dart';
import 'settings_test_app.dart';

void main() {
  late Harness h;
  late FakeNotificationService notifications;
  late FakeExportService export;
  late FakeCloudDataEraser eraser;

  setUp(() {
    h = Harness();
    notifications = FakeNotificationService();
    export = FakeExportService();
    eraser = FakeCloudDataEraser();
  });
  tearDown(() => h.dispose());

  ProviderContainer container({bool premium = false, FakeAuthService? auth}) {
    final c = ProviderContainer(overrides: [
      databaseProvider.overrideWithValue(h.db),
      clockProvider.overrideWithValue(h.clock),
      premiumProvider.overrideWithValue(premium),
      notificationServiceProvider.overrideWithValue(notifications),
      exportServiceProvider.overrideWithValue(export),
      cloudDataEraserProvider.overrideWithValue(eraser),
      if (auth != null) ...[
        cloudStatusProvider.overrideWithValue(const CloudStatus.configured()),
        authServiceProvider.overrideWithValue(auth),
        entitlementServiceProvider.overrideWithValue(FakeEntitlementService()),
      ],
    ]);
    addTearDown(c.dispose);
    return c;
  }

  const draft = HabitDraft(name: 'Read', icon: 'book', color: 0xFFE8912D);

  group('SettingsController', () {
    test('theme persists to preferences and the profile', () async {
      await h.profile.get();
      final c = container();
      await c.read(settingsControllerProvider).setTheme(ThemePreference.dark);
      expect(await h.prefs.getThemeMode(), ThemePreference.dark);
      expect((await h.profile.get()).preferredTheme, ThemePreference.dark);
    });

    test('Plus accents are blocked on the free plan', () async {
      final c = container();
      final settings = c.read(settingsControllerProvider);
      expect(settings.accentDecision('amber').allowed, isTrue);
      expect(settings.accentDecision('rose').blocked, isTrue);
      await expectLater(settings.setAccent('rose'), throwsA(isA<LimitReachedException>()));
      expect(await h.prefs.getAccentKey(), 'amber');
    });

    test('Plus accents work with Daylight Plus', () async {
      final c = container(premium: true);
      await c.read(settingsControllerProvider).setAccent('sage');
      expect(await h.prefs.getAccentKey(), 'sage');
    });

    test('export delegates to the export service', () async {
      final c = container();
      expect(await c.read(settingsControllerProvider).exportAllData(), ExportOutcome.shared);
      expect(export.jsonCalls, 1);
    });

    test('consent defaults off and can be granted', () async {
      final c = container();
      expect(await h.prefs.analyticsConsent(), isFalse);
      expect(await h.prefs.crashReportsConsent(), isFalse);
      await c.read(settingsControllerProvider).setAnalyticsConsent(true);
      await c.read(settingsControllerProvider).setCrashReportsConsent(true);
      expect(await h.prefs.analyticsConsent(), isTrue);
      expect(await h.prefs.crashReportsConsent(), isTrue);
    });

    test('wipe removes all local data, cancels reminders and signs out', () async {
      final auth = FakeAuthService(user: const AuthUser(uid: 'u1', email: 'a@b.c', providerIds: ['password']));
      await h.profile.completeOnboarding(displayName: 'Sam');
      await h.habits.create(draft, isPremium: false);
      await h.prefs.setThemeMode(ThemePreference.dark);
      await notifications.scheduleDaily('k', 't', 'b', 60);
      final c = container(auth: auth);

      await c.read(settingsControllerProvider).wipeDevice();

      expect(await h.habits.countActive(), 0);
      expect(notifications.scheduled, isEmpty);
      expect(auth.currentUser, isNull);
      expect(await h.prefs.getThemeMode(), ThemePreference.system);
      final profile = await h.profile.get();
      expect(profile.onboardingCompleted, isFalse);
      expect(profile.displayName, isNull);
    });
  });

  group('AccountController', () {
    test('sign out keeps local data and forgets the account', () async {
      final auth = FakeAuthService(user: const AuthUser(uid: 'u1', email: 'a@b.c', providerIds: ['password']));
      await h.profile.linkAccount(uid: 'u1', email: 'a@b.c');
      await h.habits.create(draft, isPremium: false);
      final c = container(auth: auth);

      await c.read(accountControllerProvider).signOut();

      expect(auth.currentUser, isNull);
      expect(await h.habits.countActive(), 1);
      final profile = await h.profile.get();
      expect(profile.remoteUid, isNull);
      expect(profile.email, isNull);
    });

    test('delete account needs a password for email accounts', () async {
      final auth = FakeAuthService(user: const AuthUser(uid: 'u1', email: 'a@b.c', providerIds: ['password']));
      final c = container(auth: auth);
      await expectLater(
        c.read(accountControllerProvider).deleteAccount(),
        throwsA(isA<AuthException>().having((e) => e.code, 'code', 'missing-password')),
      );
      expect(eraser.calls, 0);
      expect(auth.deleteCalls, 0);
    });

    test('delete account erases cloud data, deletes the account and keeps data as guest', () async {
      final auth = FakeAuthService(user: const AuthUser(uid: 'u1', email: 'a@b.c', providerIds: ['password']));
      await h.habits.create(draft, isPremium: false);
      await h.db.reassignUser('local', 'u1');
      await h.profile.linkAccount(uid: 'u1', email: 'a@b.c');
      final c = container(auth: auth);

      await c.read(accountControllerProvider).deleteAccount(password: 'pw');

      expect(eraser.calls, 1);
      expect(auth.deleteCalls, 1);
      expect(auth.currentUser, isNull);
      final habits = await h.db.select(h.db.habits).get();
      expect(habits.single.userId, 'local');
      final profile = await h.profile.get();
      expect(profile.isGuest, isTrue);
    });

    test('a cloud deletion failure leaves the account in place', () async {
      final auth = FakeAuthService(user: const AuthUser(uid: 'g', email: 'g@x.y', providerIds: ['google.com']));
      eraser.nextError = const AccountDeletionException('offline');
      final c = container(auth: auth);
      await expectLater(c.read(accountControllerProvider).deleteAccount(), throwsA(isA<AccountDeletionException>()));
      expect(auth.deleteCalls, 0);
      expect(auth.currentUser, isNotNull);
    });

    test('unavailable without Firebase', () async {
      final c = container();
      await expectLater(
        c.read(accountControllerProvider).deleteAccount(password: 'x'),
        throwsA(isA<AuthException>().having((e) => e.code, 'code', AuthErrorCodes.unavailable)),
      );
    });
  });

  group('SettingsFormat', () {
    test('initials', () {
      expect(SettingsFormat.initials('Ada Lovelace', null), 'AL');
      expect(SettingsFormat.initials('sam', null), 'SA');
      expect(SettingsFormat.initials(null, 'zed@example.com'), 'Z');
      expect(SettingsFormat.initials('  ', null), '');
    });

    test('relative times', () {
      final now = DateTime(2026, 3, 11, 12);
      expect(SettingsFormat.relative(now.subtract(const Duration(seconds: 10)), now), 'just now');
      expect(SettingsFormat.relative(now.subtract(const Duration(minutes: 5)), now), '5 min ago');
      expect(SettingsFormat.relative(now.subtract(const Duration(hours: 3)), now), '3 h ago');
      expect(SettingsFormat.relative(DateTime(2026, 3, 10, 8), now), 'yesterday');
      expect(SettingsFormat.relative(DateTime(2026, 3, 1, 8), now), 'on 1 Mar 2026');
    });
  });
}
