import 'package:daylight/app/routes.dart';
import 'package:daylight/core/services/service_providers.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:daylight/features/settings/legal_content.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/services/fakes.dart';
import '../../shared/harness.dart';
import 'settings_test_app.dart';

void main() {
  late Harness h;
  late SettingsTestApp app;

  setUp(() {
    h = Harness();
    app = SettingsTestApp(h);
  });
  tearDown(() => h.dispose());

  group('Appearance', () {
    testSettings('theme switching persists and survives a reopen', (tester) async {
      await app.db(tester, h.profile.get); // the app always has a profile row
      await app.pump(tester, location: Routes.appearanceSettings);
      expect(find.text('Appearance'), findsOneWidget);

      await app.tap(tester, find.text('Dark'));
      expect(await app.db(tester, h.prefs.getThemeMode), ThemePreference.dark);
      final profile = await app.db(tester, h.profile.get);
      expect(profile.preferredTheme, ThemePreference.dark);

      // Reopen: the stored value drives the selection.
      await tester.pumpWidget(const SizedBox.shrink());
      await app.pump(tester, location: Routes.appearanceSettings);
      await app.tap(tester, find.text('Light'));
      expect(await app.db(tester, h.prefs.getThemeMode), ThemePreference.light);
    });

    testSettings('premium accents are locked on the free plan', (tester) async {
      await app.pump(tester, location: Routes.appearanceSettings);
      expect(find.byType(PremiumBadge), findsNWidgets(5));

      await app.tap(tester, find.text('Ocean'));
      expect(find.text('Ocean is a Plus accent'), findsOneWidget);
      expect(find.text('Extra accent colours are part of Daylight Plus.'), findsOneWidget);
      expect(await app.db(tester, h.prefs.getAccentKey), 'amber');

      await app.tap(tester, find.text('See Daylight Plus'));
      expect(find.text('stub:${Routes.premium}'), findsOneWidget);
    });

    testSettings('premium users can pick any accent', (tester) async {
      await app.pump(tester, location: Routes.appearanceSettings, premium: true);
      expect(find.byType(PremiumBadge), findsNothing);
      await app.tap(tester, find.text('Violet'));
      expect(await app.db(tester, h.prefs.getAccentKey), 'violet');
    });

    testSettings('renders in dark mode', (tester) async {
      await app.pump(tester, location: Routes.appearanceSettings, mode: ThemeMode.dark);
      expect(find.text('Morning stretch'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Data & privacy', () {
    testSettings('export invokes the export service', (tester) async {
      await app.pump(tester, location: Routes.dataPrivacy);
      await app.tap(tester, find.text('Export all my data'));
      expect(app.export.jsonCalls, 1);
      expect(find.text('Your data export is ready.'), findsOneWidget);
    });

    testSettings('consent toggles default off and persist', (tester) async {
      await app.pump(tester, location: Routes.dataPrivacy);
      final switches = tester.widgetList<DaylightSwitchTile>(find.byType(DaylightSwitchTile)).toList();
      expect(switches.every((s) => !s.value), isTrue);

      await app.tap(tester, find.text('Share usage analytics'));
      expect(await app.db(tester, h.prefs.analyticsConsent), isTrue);
      expect(await app.db(tester, h.prefs.crashReportsConsent), isFalse);

      await app.tap(tester, find.text('Send crash reports'));
      expect(await app.db(tester, h.prefs.crashReportsConsent), isTrue);
    });

    testSettings('wipe asks twice; cancelling keeps data', (tester) async {
      await app.db(tester, () => h.habits.create(
            const HabitDraft(name: 'Read', icon: 'book', color: 0xFFE8912D),
            isPremium: false,
          ));
      await app.pump(tester, location: Routes.dataPrivacy);

      await app.tap(tester, find.text('Delete all data on this device'));
      expect(find.text('Delete all data on this device?'), findsOneWidget);
      await app.tap(tester, find.text('Continue'));
      expect(find.text('This can\'t be undone'), findsOneWidget);
      await app.tap(tester, find.text('Cancel'));

      expect(await app.db(tester, h.habits.countActive), 1);
      expect(find.text('stub:${Routes.onboarding}'), findsNothing);
    });

    testSettings('wipe deletes everything, cancels reminders and returns to onboarding', (tester) async {
      await app.db(tester, () async {
        await h.profile.completeOnboarding(displayName: 'Sam');
        await h.prefs.setAnalyticsConsent(true);
        await h.habits.create(const HabitDraft(name: 'Read', icon: 'book', color: 0xFFE8912D), isPremium: false);
      });
      await app.notifications.scheduleDaily('morning', 'Morning', 'Plan your day', 420);
      await app.pump(tester, location: Routes.dataPrivacy);

      await app.tap(tester, find.text('Delete all data on this device'));
      await app.tap(tester, find.text('Continue'));
      await app.tap(tester, find.text('Delete everything'));

      expect(find.text('stub:${Routes.onboarding}'), findsOneWidget);
      expect(await app.db(tester, h.habits.countActive), 0);
      expect(app.notifications.scheduled, isEmpty);
      final profile = await app.db(tester, h.profile.get);
      expect(profile.onboardingCompleted, isFalse);
      expect(profile.displayName, isNull);
      expect(await app.db(tester, h.prefs.analyticsConsent), isFalse);
    });
  });

  group('Account', () {
    testSettings('shows an honest unavailable state without Firebase', (tester) async {
      await app.pump(tester, location: Routes.account);
      expect(find.text('Accounts aren\'t available'), findsOneWidget);
      expect(find.text('Sign in'), findsNothing);
      expect(find.text('Delete account'), findsNothing);
    });

    testSettings('signed out offers sign in and create account', (tester) async {
      await app.pump(tester, location: Routes.account, auth: FakeAuthService());
      expect(find.text('You\'re using Daylight as a guest'), findsOneWidget);
      await app.tap(tester, find.text('Create account'));
      expect(find.text('stub:${Routes.auth}'), findsOneWidget);
    });

    testSettings('sign out asks first and keeps local data', (tester) async {
      final auth = FakeAuthService(
          user: const AuthUser(uid: 'u1', email: 'sam@example.com', providerIds: ['password']));
      await app.db(tester, () => h.habits.create(
            const HabitDraft(name: 'Read', icon: 'book', color: 0xFFE8912D),
            isPremium: false,
          ));
      await app.pump(tester, location: Routes.account, auth: auth);
      expect(find.text('sam@example.com'), findsOneWidget);

      await app.tap(tester, find.widgetWithText(DaylightButton, 'Sign out'));
      expect(find.text('Sign out?'), findsOneWidget);
      await app.tap(tester, find.text('Cancel'));
      expect(auth.currentUser, isNotNull);

      await app.tap(tester, find.widgetWithText(DaylightButton, 'Sign out'));
      await app.tap(tester, find.widgetWithText(DaylightButton, 'Sign out').last);
      expect(auth.currentUser, isNull);
      expect(find.text('You\'re using Daylight as a guest'), findsOneWidget);
      expect(await app.db(tester, h.habits.countActive), 1);
    });

    testSettings('delete account requires password, then deletes cloud data and account', (tester) async {
      final auth = FakeAuthService(
          user: const AuthUser(uid: 'u1', email: 'sam@example.com', providerIds: ['password']));
      await app.pump(tester, location: Routes.account, auth: auth);

      await app.tap(tester, find.text('Delete account'));
      expect(find.text('Delete your account?'), findsOneWidget);
      await app.tap(tester, find.text('Continue'));
      expect(find.text('Confirm account deletion'), findsOneWidget);

      await app.tap(tester, find.text('Delete my account'));
      expect(find.text('Enter your password to confirm it\'s you.'), findsOneWidget);
      expect(auth.deleteCalls, 0);

      await tester.enterText(find.byType(TextField), 'secret-pass');
      await app.tap(tester, find.text('Delete my account'));
      expect(app.eraser.calls, 1);
      expect(auth.deleteCalls, 1);
      expect(find.text('Your account was deleted.'), findsOneWidget);
      expect(find.text('You\'re using Daylight as a guest'), findsOneWidget);
    });

    testSettings('requires-recent-login is explained', (tester) async {
      final auth = FakeAuthService(
          user: const AuthUser(uid: 'g1', email: 'g@example.com', providerIds: ['google.com']));
      auth.nextError = const AuthException(AuthErrorCodes.requiresRecentLogin, 'Sign in again.');
      await app.pump(tester, location: Routes.account, auth: auth);
      await app.tap(tester, find.text('Delete account'));
      await app.tap(tester, find.text('Continue'));
      await app.tap(tester, find.text('Delete my account'));
      expect(find.textContaining('please sign out, sign in again'), findsOneWidget);
      expect(auth.currentUser, isNotNull);
    });
  });

  group('Legal & about', () {
    testSettings('privacy policy is bundled; no web link without a URL', (tester) async {
      await app.pump(tester, location: Routes.privacy);
      expect(find.text(LegalContent.privacy.title), findsOneWidget);
      expect(find.text('Open web version'), findsNothing);
    });

    testSettings('terms offer the web version when configured', (tester) async {
      await app.pump(tester,
          location: Routes.terms, config: const AppConfig(termsUrl: 'https://example.com/terms'));
      expect(find.text(LegalContent.terms.title), findsOneWidget);
      await app.tap(tester, find.text('Open web version'));
      expect(app.launched, [Uri.parse('https://example.com/terms')]);
    });

    testSettings('about shows version and opens licences', (tester) async {
      await app.pump(tester, location: Routes.about);
      expect(find.text('Version 1.2.3 (45)'), findsOneWidget);
      await app.tap(tester, find.text('Open-source licences'));
      expect(find.byType(LicensePage), findsOneWidget);
    });
  });

  test('legal text makes no compliance claims and marks publisher placeholders', () {
    final all = [LegalContent.privacy, LegalContent.terms]
        .expand((d) => [d.summary, for (final s in d.sections) ...[...s.paragraphs, ...s.bullets]])
        .join('\n')
        .toLowerCase();
    for (final claim in ['gdpr compliant', 'hipaa', 'soc 2', 'iso 27001', 'certified']) {
      expect(all.contains(claim), isFalse, reason: claim);
    }
    expect(all.contains(LegalContent.publisherPlaceholder.toLowerCase()), isTrue);
    expect(all.contains('no ads') || all.contains('don\'t show advertising'), isTrue);
  });
}
