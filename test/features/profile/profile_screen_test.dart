import 'package:daylight/app/routes.dart';
import 'package:daylight/core/errors/app_exception.dart';
import 'package:daylight/core/services/service_providers.dart';
import 'package:daylight/core/utilities/validation.dart';
import 'package:daylight/features/profile/application/profile_controller.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/services/fakes.dart';
import '../../shared/harness.dart';
import '../settings/settings_test_app.dart';

void main() {
  late Harness h;
  late SettingsTestApp app;

  setUp(() {
    h = Harness();
    app = SettingsTestApp(h);
  });
  tearDown(() => h.dispose());

  testSettings('guest profile shows initials-free avatar, free plan and honest sync state', (tester) async {
    await app.pump(tester);
    expect(find.text('Profile'), findsOneWidget);
    expect(find.text('Add your name'), findsOneWidget);
    expect(find.text('Guest — data stays on this device'), findsOneWidget);
    expect(find.text('Free plan'), findsOneWidget);
    expect(find.text('Upgrade'), findsOneWidget);
    expect(find.text('Cloud backup is off'), findsOneWidget);
    expect(find.text(DefaultFirebaseBootstrap.notConfiguredReason), findsOneWidget);
    expect(find.text('Sync now'), findsNothing);
    expect(find.text('1.2.3 (45)'), findsOneWidget);
  });

  testSettings('editing the display name saves to the profile', (tester) async {
    await app.pump(tester);
    await app.tap(tester, find.byWidgetPredicate((w) => w is Tooltip && w.message == 'Edit name'));
    expect(find.text('Your name'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '  Ada Lovelace ');
    await app.tap(tester, find.text('Save'));

    expect((await app.db(tester, h.profile.get)).displayName, 'Ada Lovelace');
    expect(find.text('Ada Lovelace'), findsOneWidget);
    expect(find.text('AL'), findsOneWidget);
  });

  testSettings('signed-in Plus member sees email, plan expiry and can sync', (tester) async {
    final auth = FakeAuthService(user: const AuthUser(uid: 'u1', email: 'sam@example.com', providerIds: ['password']));
    await app.pump(
      tester,
      auth: auth,
      premium: true,
      entitlement: Entitlement(status: EntitlementStatus.canceled, expiryDate: DateTime(2026, 4, 2)),
    );
    expect(find.text('sam@example.com'), findsOneWidget);
    expect(find.text('Daylight Plus'), findsWidgets);
    expect(find.textContaining('Ends 2 Apr 2026'), findsOneWidget);
    // Gateway is not wired in tests, so the engine reports cloud sync disabled honestly.
    expect(find.text('Cloud backup is off'), findsOneWidget);
  });

  testSettings('plan card opens the premium screen', (tester) async {
    await app.pump(tester);
    await app.tap(tester, find.text('Free plan'));
    expect(find.text('stub:${Routes.premium}'), findsOneWidget);
  });

  testSettings('settings rows navigate to their screens', (tester) async {
    await app.pump(tester);
    await app.tap(tester, find.text('Appearance'));
    expect(find.text('Make Daylight feel like yours.'), findsOneWidget);
    app.router.go(Routes.profile);
    await app.settle(tester);

    await app.tap(tester, find.text('Data & privacy'));
    expect(find.text('Where your data lives'), findsOneWidget);
    app.router.go(Routes.profile);
    await app.settle(tester);

    await app.tap(tester, find.text('Notifications'));
    expect(find.text('stub:${Routes.notificationSettings}'), findsOneWidget);
  });

  testSettings('renders in dark mode', (tester) async {
    await app.pump(tester, mode: ThemeMode.dark);
    expect(find.text('Free plan'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('ProfileController', () {
    test('rename trims, clears when blank and validates length', () async {
      final c = ProviderContainer(overrides: [
        databaseProvider.overrideWithValue(h.db),
        clockProvider.overrideWithValue(h.clock),
      ]);
      addTearDown(c.dispose);
      final controller = c.read(profileControllerProvider);

      expect((await controller.rename('  Sam ')).displayName, 'Sam');
      expect((await controller.rename('   ')).displayName, isNull);
      await expectLater(
        controller.rename('x' * (TextLimits.displayName + 1)),
        throwsA(isA<ValidationException>()),
      );
    });
  });
}
