import 'package:daylight/core/database/app_database.dart';
import 'package:daylight/core/domain/limit_policy.dart';
import 'package:daylight/core/services/service_providers.dart';
import 'package:daylight/features/onboarding/application/onboarding_controller.dart';
import 'package:daylight/features/onboarding/application/onboarding_options.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/database/test_database.dart';
import '../../core/services/fakes.dart';

void main() {
  late AppDatabase db;
  late FakeNotificationService notifications;

  ProviderContainer make() {
    final c = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(FixedClock(DateTime(2026, 3, 11, 9))),
        notificationServiceProvider.overrideWithValue(notifications),
        entitlementServiceProvider.overrideWithValue(FakeEntitlementService()),
      ],
    );
    addTearDown(c.dispose);
    c.listen(onboardingControllerProvider, (_, _) {});
    return c;
  }

  setUp(() {
    db = newTestDatabase();
    notifications = FakeNotificationService();
  });
  tearDown(() => db.close());

  test('starts on welcome with profile defaults', () async {
    final c = make();
    final s = await c.read(onboardingControllerProvider.future);
    expect(s.page, OnboardingPage.welcome);
    expect(s.morningMinutes, 420);
    expect(s.eveningMinutes, 1260);
    expect(s.timesValid, isTrue);
  });

  test('answers and step are persisted and restored after a restart', () async {
    var c = make();
    await c.read(onboardingControllerProvider.future);
    final ctl = c.read(onboardingControllerProvider.notifier);
    ctl.toggleGoal('calm');
    ctl.toggleGoal('sleep');
    ctl.toggleInterest('fitness');
    ctl.toggleInterest('reading');
    await ctl.setTheme(ThemePreference.dark);
    ctl.setMorning(390);
    ctl.setEvening(1320);
    await ctl.goTo(OnboardingPage.times);

    final profile = await c.read(profileRepositoryProvider).get();
    expect(profile.goals, ['calm', 'sleep']);
    expect(profile.interests, ['fitness', 'reading']);
    expect(profile.preferredTheme, ThemePreference.dark);
    expect(profile.morningMinutes, 390);
    expect(profile.eveningMinutes, 1320);
    expect(profile.onboardingCompleted, isFalse);
    expect(await c.read(preferencesRepositoryProvider).getThemeMode(), ThemePreference.dark);
    expect(await c.read(preferencesRepositoryProvider).onboardingStep(), OnboardingPage.times.index);

    // "Restart": a fresh container over the same database resumes.
    c.dispose();
    c = make();
    final restored = await c.read(onboardingControllerProvider.future);
    expect(restored.page, OnboardingPage.times);
    expect(restored.goals, {'calm', 'sleep'});
    expect(restored.interests, {'fitness', 'reading'});
    expect(restored.theme, ThemePreference.dark);
    expect(restored.morningMinutes, 390);
  });

  test('evening before morning is invalid', () async {
    final c = make();
    await c.read(onboardingControllerProvider.future);
    c.read(onboardingControllerProvider.notifier).setEvening(300);
    expect(c.read(onboardingControllerProvider).requireValue.timesValid, isFalse);
  });

  test('starter suggestions follow interests and create real routines and habits once', () async {
    final c = make();
    await c.read(onboardingControllerProvider.future);
    final ctl = c.read(onboardingControllerProvider.notifier);
    ctl.toggleInterest('fitness');
    ctl.toggleInterest('study');
    await ctl.goTo(OnboardingPage.starter);
    var s = c.read(onboardingControllerProvider).requireValue;
    expect(s.selectedTemplates, {'workout', 'study'});
    expect(s.selectedHabits, {'move', 'study'});

    final result = await ctl.createStarter();
    expect(result.routines, 2);
    expect(result.habits, 2);
    final routines = await c.read(routineRepositoryProvider).watchAll().first;
    expect(routines.map((r) => r.templateKey).toSet(), {'workout', 'study'});
    final steps = await c.read(routineRepositoryProvider).getSteps(routines.first.id);
    expect(steps, isNotEmpty);
    final habits = await c.read(habitRepositoryProvider).watchActive().first;
    expect(habits.map((h) => h.name).toSet(), {'Move for 20 minutes', 'Focused study session'});

    // Calling again (e.g. after going back) never duplicates.
    s = c.read(onboardingControllerProvider).requireValue;
    expect(s.pendingTemplates, isEmpty);
    expect(s.pendingHabits, isEmpty);
    final again = await ctl.createStarter();
    expect(again.routines + again.habits, 0);
    expect((await c.read(routineRepositoryProvider).watchAll().first).length, 2);
  });

  test('habit selection respects the free limit', () async {
    final c = make();
    for (var i = 0; i < LimitPolicy.freeActiveHabits - 1; i++) {
      await c
          .read(habitRepositoryProvider)
          .create(HabitDraft(name: 'Habit $i', icon: 'check', color: 0xFFE8912D), isPremium: false);
    }
    c.invalidate(onboardingControllerProvider);
    await c.read(onboardingControllerProvider.future);
    final ctl = c.read(onboardingControllerProvider.notifier);
    for (final k in OnboardingOptions.interests) {
      ctl.toggleInterest(k.key);
    }
    await ctl.goTo(OnboardingPage.starter);
    final s = c.read(onboardingControllerProvider).requireValue;
    expect(s.selectedHabits.length, 1, reason: 'only one free slot left');
    final extra = OnboardingOptions.habitSuggestions(s.interests).firstWhere((h) => !s.selectedHabits.contains(h.id));
    final toggle = ctl.toggleHabit(extra.id);
    expect(toggle.blocked, isTrue);
    expect(toggle.limitMessage, contains('${LimitPolicy.freeActiveHabits}'));
  });

  test('notification permission: grant enables reminders, denial is respected', () async {
    var c = make();
    await c.read(onboardingControllerProvider.future);
    expect(await c.read(onboardingControllerProvider.notifier).requestNotifications(), isTrue);
    expect(await c.read(preferencesRepositoryProvider).notificationsEnabled(), isTrue);
    expect(c.read(onboardingControllerProvider).requireValue.notifications, NotificationChoice.granted);

    c.dispose();
    notifications.permission = NotificationPermission.denied;
    c = make();
    await c.read(onboardingControllerProvider.future);
    expect(await c.read(onboardingControllerProvider.notifier).requestNotifications(), isFalse);
    expect(await c.read(preferencesRepositoryProvider).notificationsEnabled(), isFalse);
    expect(c.read(onboardingControllerProvider).requireValue.notifications, NotificationChoice.denied);
  });

  test('finish completes onboarding with the answers', () async {
    final c = make();
    await c.read(onboardingControllerProvider.future);
    final ctl = c.read(onboardingControllerProvider.notifier);
    ctl.toggleInterest('better_sleep');
    ctl.toggleGoal('sleep');
    await ctl.finish();
    final p = await c.read(profileRepositoryProvider).get();
    expect(p.onboardingCompleted, isTrue);
    expect(p.interests, ['better_sleep']);
    expect(p.goals, ['sleep']);
  });

  test('finishAfterSignIn keeps an account profile that is already complete', () async {
    final c = make();
    await c.read(onboardingControllerProvider.future);
    final ctl = c.read(onboardingControllerProvider.notifier);
    // The user replaced this device's data with their account's: the
    // account profile is already complete and must not be overwritten.
    final profiles = c.read(profileRepositoryProvider);
    await profiles.update((await profiles.get()).copyWith(onboardingCompleted: true, goals: const ['learning']));
    ctl.toggleGoal('sleep');
    await ctl.finishAfterSignIn();
    expect((await profiles.get()).goals, ['learning']);
  });

  test('finishAfterSignIn saves answers when onboarding is not complete yet', () async {
    final c = make();
    await c.read(onboardingControllerProvider.future);
    final ctl = c.read(onboardingControllerProvider.notifier);
    ctl.toggleGoal('sleep');
    await ctl.finishAfterSignIn();
    final p = await c.read(profileRepositoryProvider).get();
    expect(p.onboardingCompleted, isTrue);
    expect(p.goals, ['sleep']);
  });

  test('suggestions', () {
    expect(OnboardingOptions.suggestedTemplateKeys(const []), {'morning', 'evening'});
    expect(OnboardingOptions.suggestedTemplateKeys(const ['better_sleep']), {'evening'});
    expect(OnboardingOptions.orderedTemplates(const ['fitness']).first.key, 'workout');
    expect(OnboardingOptions.habitSuggestions(const ['reading']).map((h) => h.id), ['water', 'read']);
  });
}
