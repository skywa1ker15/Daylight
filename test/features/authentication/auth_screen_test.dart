import 'package:daylight/app/routes.dart';
import 'package:daylight/app/theme/theme.dart';
import 'package:daylight/core/database/app_database.dart';
import 'package:daylight/core/services/service_providers.dart';
import 'package:daylight/core/utilities/haptics.dart';
import 'package:daylight/features/authentication/application/auth_controller.dart';
import 'package:daylight/features/authentication/presentation/auth_screen.dart';
import 'package:daylight/shared/providers.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/database/test_database.dart';
import '../../core/services/fakes.dart';

void main() {
  late AppDatabase db;
  late ProviderContainer container;
  late GoRouter router;
  bool? popResult;

  setUp(() {
    Haptics.enabled = false;
    db = newTestDatabase();
    addTearDown(db.close);
    popResult = null;
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pumpAndSettle();
    }
  }

  Future<void> pump(WidgetTester tester, FakeAuthService auth, {AccountLinkService? linkService}) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(FixedClock(DateTime(2026, 3, 11, 9))),
        authServiceProvider.overrideWithValue(auth),
        entitlementServiceProvider.overrideWithValue(FakeEntitlementService()),
        if (linkService != null) accountLinkServiceProvider.overrideWithValue(linkService),
      ],
    );
    router = GoRouter(
      initialLocation: '/home',
      routes: [
        GoRoute(
          path: '/home',
          builder: (context, _) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () async => popResult = await context.push<bool>(Routes.auth),
                child: const Text('open'),
              ),
            ),
          ),
        ),
        GoRoute(path: Routes.auth, builder: (_, _) => const AuthScreen()),
      ],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
      ),
    );
    await settle(tester);
    await tester.tap(find.text('open'));
    await settle(tester);
  }

  Future<void> teardown(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    router.dispose();
    container.dispose();
    // Drift closes cancelled stream queries on a zero-length timer.
    await tester.pump(const Duration(milliseconds: 1));
  }

  Finder button(String label) => find.widgetWithText(GestureDetector, label).last;

  testWidgets('auth unavailable shows an honest state and a way back', (tester) async {
    await pump(tester, FakeAuthService(isAvailable: false, isGoogleSignInAvailable: false));
    expect(find.text('Cloud accounts are not configured in this build'), findsOneWidget);
    expect(find.byKey(const ValueKey('auth-email')), findsNothing);
    await tester.ensureVisible(find.text('Continue on this device'));
    await tester.tap(find.text('Continue on this device'));
    await settle(tester);
    expect(find.byType(AuthScreen), findsNothing);
    expect(popResult, isFalse);
    await teardown(tester);
  });

  testWidgets('validation messages; Google button only when available', (tester) async {
    await pump(tester, FakeAuthService(isGoogleSignInAvailable: false));
    expect(find.text('Continue with Google'), findsNothing);

    await tester.tap(button('Sign in'));
    await settle(tester);
    expect(find.text('Please enter your email address.'), findsOneWidget);
    expect(find.text('Please enter your password.'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('auth-email')), 'not-an-email');
    await tester.pumpAndSettle();
    expect(find.text('That email address doesn\'t look right.'), findsOneWidget);

    // Register: password length and confirmation.
    await tester.tap(find.text('Create account').first);
    await settle(tester);
    await tester.enterText(find.byKey(const ValueKey('auth-email')), 'a@b.co');
    await tester.enterText(find.byKey(const ValueKey('auth-password')), 'short');
    await tester.enterText(find.byKey(const ValueKey('auth-confirm')), 'different');
    await tester.tap(button('Create account'));
    await settle(tester);
    expect(find.text('Use at least 8 characters.'), findsOneWidget);
    expect(find.text('The passwords don\'t match.'), findsOneWidget);
    expect(container.read(currentUserProvider), isNull);
    await teardown(tester);
  });

  testWidgets('shows AuthException messages, then signs in, links data and pops', (tester) async {
    final auth = FakeAuthService();
    await pump(tester, auth);
    expect(find.text('Continue with Google'), findsOneWidget);

    auth.nextError = const AuthException('invalid-credential', 'Email or password is incorrect.');
    await tester.enterText(find.byKey(const ValueKey('auth-email')), 'me@example.com');
    await tester.enterText(find.byKey(const ValueKey('auth-password')), 'secret123');
    await tester.tap(button('Sign in'));
    await settle(tester);
    expect(find.text('Email or password is incorrect.'), findsOneWidget);
    expect(find.byType(AuthScreen), findsOneWidget);

    await tester.tap(button('Sign in'));
    await settle(tester);
    await settle(tester);
    expect(find.byType(AuthScreen), findsNothing);
    expect(popResult, isTrue);
    final profile = await tester.runAsync(() => container.read(profileRepositoryProvider).get());
    expect(profile!.remoteUid, isNotNull);
    expect(profile.email, 'me@example.com');
    await teardown(tester);
  });

  testWidgets('password reset sends a link and confirms', (tester) async {
    await pump(tester, FakeAuthService());
    await tester.tap(find.text('Forgot password?'));
    await settle(tester);
    expect(find.text('Reset password'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('auth-email')), 'me@example.com');
    await tester.tap(button('Send reset link'));
    await settle(tester);
    expect(find.textContaining('a reset link is on its way'), findsOneWidget);
    await teardown(tester);
  });

  testWidgets('data belonging to another account asks before replacing; keep signs out', (tester) async {
    final auth = FakeAuthService();
    await pump(tester, auth);
    // This device holds data linked to a different account.
    await tester.runAsync(() async {
      await container.read(profileRepositoryProvider).get();
      await container
          .read(habitRepositoryProvider)
          .create(const HabitDraft(name: 'Walk', icon: 'walk', color: 0xFFE8912D), isPremium: false);
      await (db.update(db.userProfiles)).write(const UserProfilesCompanion(remoteUid: Value('someone-else')));
    });

    await tester.enterText(find.byKey(const ValueKey('auth-email')), 'me@example.com');
    await tester.enterText(find.byKey(const ValueKey('auth-password')), 'secret123');
    await tester.tap(button('Sign in'));
    await settle(tester);
    await settle(tester);
    expect(find.text('This device has another account\'s data'), findsOneWidget);

    await tester.tap(find.text('Sign out and keep this device\'s data'));
    await settle(tester);
    expect(container.read(currentUserProvider), isNull);
    expect(find.byType(AuthScreen), findsOneWidget);
    final habits = await tester.runAsync(() => container.read(habitRepositoryProvider).watchActive().first);
    expect(habits!.single.name, 'Walk');
    await teardown(tester);
  });

  testWidgets('a link that never completes signs out again and explains', (tester) async {
    final auth = FakeAuthService();
    await pump(tester, auth, linkService: _ThrowingLinkService());
    await tester.enterText(find.byKey(const ValueKey('auth-email')), 'me@example.com');
    await tester.enterText(find.byKey(const ValueKey('auth-password')), 'secret123');
    await tester.tap(button('Sign in'));
    await settle(tester);
    await tester.pump(AuthController.linkTimeout + const Duration(seconds: 1));
    await settle(tester);
    expect(find.byType(AuthScreen), findsOneWidget);
    expect(find.text(AuthController.linkFailedMessage), findsOneWidget);
    expect(container.read(currentUserProvider), isNull);
    expect(popResult, isNull);
    await teardown(tester);
  });

  testWidgets('replacing data is confirmed; a failure asks again instead of leaving a half-switch', (tester) async {
    final auth = FakeAuthService();
    final link = _ThrowingLinkService(outcome: AccountLinkOutcome.belongsToAnotherAccount);
    await pump(tester, auth, linkService: link);
    await tester.enterText(find.byKey(const ValueKey('auth-email')), 'me@example.com');
    await tester.enterText(find.byKey(const ValueKey('auth-password')), 'secret123');
    await tester.tap(button('Sign in'));
    await settle(tester);
    expect(find.text('This device has another account\'s data'), findsOneWidget);

    await tester.tap(find.text('Use my account\'s data'));
    await settle(tester);
    expect(find.text('Replace data on this device?'), findsOneWidget);
    await tester.tap(find.text('Replace'));
    await settle(tester);
    expect(link.replaceCalls, 1);
    // Failed: the choice is offered again and the user is still signed in.
    expect(find.text('This device has another account\'s data'), findsOneWidget);
    expect(container.read(currentUserProvider), isNotNull);

    await tester.tap(find.text('Sign out and keep this device\'s data'));
    await settle(tester);
    expect(container.read(currentUserProvider), isNull);
    expect(find.byType(AuthScreen), findsOneWidget);
    await teardown(tester);
  });

  group('AuthValidators', () {
    test('email', () {
      expect(AuthValidators.email(''), isNotNull);
      expect(AuthValidators.email('x@y'), isNotNull);
      expect(AuthValidators.email(' me@example.com '), isNull);
    });
    test('password and confirmation', () {
      expect(AuthValidators.password('', registering: false), isNotNull);
      expect(AuthValidators.password('abc', registering: false), isNull);
      expect(AuthValidators.password('abc', registering: true), isNotNull);
      expect(AuthValidators.password('abcdefgh', registering: true), isNull);
      expect(AuthValidators.confirmPassword('abc', 'abd'), isNotNull);
      expect(AuthValidators.confirmPassword('abc', 'abc'), isNull);
      expect(AuthValidators.displayName('x' * 61), isNotNull);
    });
  });
}

/// Linking that fails: [linkAfterSignIn] throws unless [outcome] is set;
/// [replaceLocalDataWithAccount] always throws.
class _ThrowingLinkService implements AccountLinkService {
  _ThrowingLinkService({this.outcome});

  final AccountLinkOutcome? outcome;
  int replaceCalls = 0;

  @override
  Future<AccountLinkOutcome> linkAfterSignIn(String uid) async {
    final o = outcome;
    if (o == null) throw StateError('link failed');
    return o;
  }

  @override
  Future<void> replaceLocalDataWithAccount(String uid) async {
    replaceCalls++;
    throw StateError('replace failed');
  }

  @override
  Future<void> handleSignOut({required bool removeLocalData}) async {}
}
