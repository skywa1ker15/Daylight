import 'package:daylight/app/theme/theme.dart';
import 'package:daylight/core/services/service_providers.dart';
import 'package:daylight/core/utilities/haptics.dart';
import 'package:daylight/features/authentication/presentation/auth_screen.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/database/test_database.dart';
import '../../core/services/fakes.dart';

/// Overflow smoke test for the auth screen's states on a 360x640 screen,
/// dark theme, 1.3x text.
void main() {
  setUp(() => Haptics.enabled = false);

  Future<void> run(WidgetTester tester, FakeAuthService auth, Future<void> Function() body) async {
    tester.view.physicalSize = const Size(720, 1280);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final db = newTestDatabase();
    addTearDown(db.close);
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(FixedClock(DateTime(2026, 3, 11, 9))),
        authServiceProvider.overrideWithValue(auth),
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
          home: const AuthScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(Theme.of(tester.element(find.byType(AuthScreen))).brightness, Brightness.dark);
    await body();
    await tester.pumpWidget(const SizedBox());
    container.dispose();
    await tester.pump(const Duration(milliseconds: 1));
  }

  testWidgets('sign in, register and reset forms fit', (tester) async {
    await run(tester, FakeAuthService(), () async {
      await tester.tap(find.text('Create account').first);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('auth-confirm')), findsOneWidget);
      expect(tester.takeException(), isNull);
      // Validation messages on the small screen.
      await tester.drag(find.byType(ListView), const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(find.text('Create account'), findsWidgets);
      await tester.tap(find.text('Create account').last);
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, 1000));
      await tester.pumpAndSettle();
      expect(find.text('Please enter your email address.'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Sign in').first);
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -300));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Forgot password?'));
      await tester.tap(find.text('Forgot password?'));
      await tester.pumpAndSettle();
      expect(find.text('Send reset link'), findsOneWidget);
      expect(tester.takeException(), isNull);
      // Google sign-in is offered on the sign-in form.
      await tester.tap(find.text('Back to sign in'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -1000));
      await tester.pumpAndSettle();
      expect(find.text('Continue with Google'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('unavailable state fits', (tester) async {
    await run(tester, FakeAuthService(isAvailable: false, isGoogleSignInAvailable: false), () async {
      expect(find.text('Cloud accounts are not configured in this build'), findsOneWidget);
      await tester.ensureVisible(find.text('Continue on this device'));
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('signed-in state fits', (tester) async {
    await run(tester, FakeAuthService(user: const AuthUser(uid: 'u1', email: 'someone.with.a.long.address@example.com')), () async {
      expect(find.text('You\'re signed in'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
