import 'package:daylight/app/routes.dart';
import 'package:daylight/app/theme/theme.dart';
import 'package:daylight/core/database/app_database.dart';
import 'package:daylight/core/services/service_providers.dart';
import 'package:daylight/core/sync/sync_engine.dart';
import 'package:daylight/core/utilities/haptics.dart';
import 'package:daylight/features/authentication/presentation/auth_screen.dart';
import 'package:daylight/features/onboarding/application/onboarding_options.dart';
import 'package:daylight/features/onboarding/presentation/onboarding_screen.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/database/test_database.dart';
import '../../core/services/fakes.dart';

void main() {
  late AppDatabase db;
  late FakeNotificationService notifications;
  late FakeAuthService auth;
  late ProviderContainer container;

  setUp(() {
    Haptics.enabled = false;
    db = newTestDatabase();
    addTearDown(db.close);
    notifications = FakeNotificationService();
    auth = FakeAuthService(isAvailable: false, isGoogleSignInAvailable: false);
  });

  ProviderContainer makeContainer() {
    final c = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(FixedClock(DateTime(2026, 3, 11, 9))),
        notificationServiceProvider.overrideWithValue(notifications),
        authServiceProvider.overrideWithValue(auth),
        entitlementServiceProvider.overrideWithValue(FakeEntitlementService()),
      ],
    );
    return c;
  }

  Future<void> pump(WidgetTester tester, Widget app) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    container = makeContainer();
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: app));
    await settle(tester);
  }

  Future<void> teardown(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    container.dispose();
    // Drift closes cancelled stream queries on a zero-length timer.
    await tester.pump(const Duration(milliseconds: 1));
  }

  Widget themedApp({Widget home = const OnboardingScreen()}) => Consumer(
    builder: (context, ref, _) => MaterialApp(
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ref.watch(themeModeProvider).value ?? ThemeMode.system,
      home: home,
    ),
  );

  Future<void> tapText(WidgetTester tester, String text) async {
    final f = find.text(text);
    if (f.evaluate().isEmpty) {
      await tester.dragUntilVisible(f, find.byType(ListView).hitTestable().first, const Offset(0, -200));
    }
    await tester.ensureVisible(f.first);
    await tester.pumpAndSettle();
    await tester.tap(f.first);
    await settle(tester);
  }

  Future<void> setStep(WidgetTester tester, OnboardingPage page) => tester.runAsync(
    () => db
        .into(db.preferences)
        .insertOnConflictUpdate(
          PreferencesCompanion.insert(key: PreferenceKeys.onboardingStep, value: '${page.index}'),
        ),
  );

  Future<T> db_<T>(WidgetTester tester, Future<T> Function() body) async => (await tester.runAsync(body)) as T;

  testWidgets('guest path: full flow persists answers, creates starter items and completes', (tester) async {
    await pump(tester, themedApp());

    expect(find.text('Welcome to Daylight'), findsOneWidget);
    expect(find.text('Make today count.'), findsOneWidget);
    expect(find.bySemanticsLabel('Step 1 of 9'), findsOneWidget);
    await tapText(tester, 'Get started');

    expect(find.text('Daily Reset'), findsOneWidget);
    await tapText(tester, 'Continue');

    // Goals.
    await tapText(tester, 'Feel calmer, less rushed');
    await tapText(tester, 'Sleep better');
    await tapText(tester, 'Continue');

    // Interests.
    await tapText(tester, 'Fitness');
    await tapText(tester, 'Reading');
    await tapText(tester, 'Continue');

    // Theme applies live.
    expect(Theme.of(tester.element(find.text('Dark'))).brightness, Brightness.light);
    await tapText(tester, 'Dark');
    expect(Theme.of(tester.element(find.text('Dark'))).brightness, Brightness.dark);
    await tapText(tester, 'Continue');

    // Times.
    expect(find.text('Morning'), findsOneWidget);
    expect(find.text('7:00 AM'), findsOneWidget);
    expect(find.text('9:00 PM'), findsOneWidget);
    await tapText(tester, 'Continue');

    // Starter: suggestions based on interests.
    expect(find.text('Build your first routine'), findsOneWidget);
    expect(find.text('Suggested'), findsNWidgets(2)); // workout (fitness) + evening (reading)
    await tapText(tester, 'Morning'); // add a non-suggested template too
    await tapText(tester, 'Add to my day');
    expect(find.text('A little nudge at the right time'), findsOneWidget);

    // Notifications: value first, then the permission request.
    await tapText(tester, 'Turn on reminders');
    expect(find.textContaining('Reminders are on'), findsOneWidget);
    await tapText(tester, 'Continue');

    // Account: cloud accounts aren't configured in this build, so there is
    // no dead-end "Create an account" button.
    expect(find.text('Keep your progress safe'), findsOneWidget);
    expect(find.text('Create an account'), findsNothing);
    await tapText(tester, 'Start using Daylight');

    final profile = await db_(tester, () => container.read(profileRepositoryProvider).get());
    expect(profile.onboardingCompleted, isTrue);
    expect(profile.goals, ['calm', 'sleep']);
    expect(profile.interests, ['fitness', 'reading']);
    expect(profile.preferredTheme, ThemePreference.dark);
    expect(profile.isGuest, isTrue);

    final routines = await db_(tester, () => container.read(routineRepositoryProvider).watchAll().first);
    expect(routines.map((r) => r.templateKey).toSet(), {'workout', 'evening', 'morning'});
    final habits = await db_(tester, () => container.read(habitRepositoryProvider).watchActive().first);
    expect(habits.map((h) => h.name).toSet(), {'Move for 20 minutes', 'Read 10 pages'});
    expect(await db_(tester, () => container.read(preferencesRepositoryProvider).notificationsEnabled()), isTrue);

    await teardown(tester);
  });

  testWidgets('resumes on the saved step after a restart and back returns', (tester) async {
    await setStep(tester, OnboardingPage.interests);
    await pump(tester, themedApp());
    expect(find.text('What are you focusing on?'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_back_ios_new_rounded));
    await tester.pump();
    await settle(tester);
    expect(find.text('What would you like more of?'), findsOneWidget);
    await teardown(tester);
  });

  testWidgets('notification denial is respected', (tester) async {
    notifications.permission = NotificationPermission.denied;
    await setStep(tester, OnboardingPage.notifications);
    await pump(tester, themedApp());
    await tapText(tester, 'Turn on reminders');
    expect(find.textContaining('reminders stay off'), findsOneWidget);
    expect(find.text('Turn on reminders'), findsNothing);
    expect(await db_(tester, () => container.read(preferencesRepositoryProvider).notificationsEnabled()), isFalse);
    await teardown(tester);
  });

  testWidgets('guest path with accounts available: "Continue without an account" completes', (tester) async {
    auth = FakeAuthService();
    await setStep(tester, OnboardingPage.account);
    await pump(tester, themedApp());
    expect(find.text('Create an account'), findsOneWidget);
    await tapText(tester, 'Continue without an account');
    final profile = await db_(tester, () => container.read(profileRepositoryProvider).get());
    expect(profile.onboardingCompleted, isTrue);
    expect(profile.isGuest, isTrue);
    await teardown(tester);
  });

  testWidgets('selecting habits past the free limit explains it and offers Daylight Plus', (tester) async {
    // Four active habits already: only one more fits the free plan.
    await tester.runAsync(() async {
      final clock = FixedClock(DateTime(2026, 3, 11, 9));
      final sync = SyncEngine(db, null, clock, autoSync: false);
      final repo = HabitRepository(db, clock, sync);
      for (final n in ['A', 'B', 'C', 'D']) {
        await repo.create(HabitDraft(name: n, icon: 'water', color: 0xFFE8912D), isPremium: false);
      }
      sync.dispose();
    });
    await setStep(tester, OnboardingPage.starter);
    await pump(tester, themedApp());
    // One habit was pre-selected (capacity 1); selecting another is refused.
    await tapText(tester, 'Drink a glass of water');
    expect(find.textContaining('Archive a habit or upgrade'), findsOneWidget);
    expect(find.text('See Plus'), findsOneWidget);
    await teardown(tester);
  });

  testWidgets('"Create an account" opens auth and completes onboarding after sign-in', (tester) async {
    auth = FakeAuthService();
    await setStep(tester, OnboardingPage.account);
    final router = GoRouter(
      initialLocation: Routes.onboarding,
      routes: [
        GoRoute(path: Routes.onboarding, builder: (_, _) => const OnboardingScreen()),
        GoRoute(path: Routes.auth, builder: (_, _) => const AuthScreen()),
      ],
    );
    addTearDown(router.dispose);
    await pump(tester, MaterialApp.router(theme: AppTheme.light(), darkTheme: AppTheme.dark(), routerConfig: router));
    await tapText(tester, 'Create an account');
    expect(find.byType(AuthScreen), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('auth-email')).first, 'me@example.com');
    await tester.enterText(find.byKey(const ValueKey('auth-password')).first, 'secret123');
    await tester.tap(find.widgetWithText(GestureDetector, 'Sign in').last);
    await settle(tester);
    await settle(tester);
    expect(find.byType(AuthScreen), findsNothing);

    final profile = await db_(tester, () => container.read(profileRepositoryProvider).get());
    expect(profile.onboardingCompleted, isTrue);
    expect(profile.isGuest, isFalse);
    expect(profile.email, 'me@example.com');
    await teardown(tester);
  });
}

/// Lets real database I/O complete between frames.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pumpAndSettle();
  }
}
