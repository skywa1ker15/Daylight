import 'package:daylight/app/theme/theme.dart';
import 'package:daylight/core/database/app_database.dart';
import 'package:daylight/core/services/service_providers.dart';
import 'package:daylight/core/utilities/haptics.dart';
import 'package:daylight/features/onboarding/application/onboarding_options.dart';
import 'package:daylight/features/onboarding/presentation/onboarding_screen.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/database/test_database.dart';
import '../../core/services/fakes.dart';

/// Overflow smoke test: every onboarding page on a 360x640 screen, dark
/// theme, 1.3x text.
void main() {
  setUp(() => Haptics.enabled = false);

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pumpAndSettle();
    }
  }

  for (final page in OnboardingPage.values) {
    testWidgets('${page.name} fits 360x640, dark, text x1.3', (tester) async {
      tester.view.physicalSize = const Size(720, 1280);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final db = newTestDatabase();
      addTearDown(db.close);
      await tester.runAsync(
        () => db
            .into(db.preferences)
            .insertOnConflictUpdate(PreferencesCompanion.insert(key: PreferenceKeys.onboardingStep, value: '${page.index}')),
      );
      final container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(FixedClock(DateTime(2026, 3, 11, 9))),
          notificationServiceProvider.overrideWithValue(FakeNotificationService()),
          authServiceProvider.overrideWithValue(FakeAuthService()),
          entitlementServiceProvider.overrideWithValue(FakeEntitlementService()),
        ],
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.light(),
            darkTheme: AppTheme.dark(),
            themeMode: ThemeMode.dark,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.3)),
              child: child!,
            ),
            home: const OnboardingScreen(),
          ),
        ),
      );
      await settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.bySemanticsLabel('Step ${page.index + 1} of ${OnboardingPage.values.length}'), findsOneWidget);
      expect(Theme.of(tester.element(find.byType(OnboardingScreen))).brightness, Brightness.dark);

      if (page == OnboardingPage.times) {
        // The wheel time picker sheet also fits.
        await tester.scrollUntilVisible(find.text('Morning'), 100, scrollable: find.descendant(of: find.byType(ListView).hitTestable().first, matching: find.byType(Scrollable)).first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Morning'));
        await settle(tester);
        expect(find.text('Done'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('Done'));
        await settle(tester);
      }
      if (page == OnboardingPage.starter) {
        // Scroll through the whole page.
        await tester.drag(find.byType(ListView).hitTestable().first, const Offset(0, -2000));
        await settle(tester);
        expect(tester.takeException(), isNull);
      }

      await tester.pumpWidget(const SizedBox());
      container.dispose();
      await tester.pump(const Duration(milliseconds: 1));
    });
  }
}
