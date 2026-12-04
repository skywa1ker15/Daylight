import 'package:daylight/core/domain/limit_policy.dart';
import 'package:daylight/core/domain/routine_templates.dart';
import 'package:daylight/core/errors/app_exception.dart';
import 'package:daylight/core/services/service_providers.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'onboarding_options.dart';

/// Whether the user has answered the notification prompt.
enum NotificationChoice { undecided, granted, denied, skipped }

class OnboardingState {
  const OnboardingState({
    required this.page,
    this.goals = const {},
    this.interests = const {},
    this.theme = ThemePreference.system,
    this.morningMinutes = 420,
    this.eveningMinutes = 1260,
    this.selectedTemplates = const {},
    this.createdTemplates = const {},
    this.selectedHabits = const {},
    this.existingHabitNames = const {},
    this.activeHabitCount = 0,
    this.starterSeeded = false,
    this.notifications = NotificationChoice.undecided,
  });

  final OnboardingPage page;
  final Set<String> goals;
  final Set<String> interests;
  final ThemePreference theme;
  final int morningMinutes;
  final int eveningMinutes;

  /// Template keys the user wants to add.
  final Set<String> selectedTemplates;

  /// Template keys that already exist as routines (never created twice).
  final Set<String> createdTemplates;

  /// [HabitSuggestion.id]s the user wants to add.
  final Set<String> selectedHabits;

  /// Lower-cased names of the user's active habits (avoids duplicates).
  final Set<String> existingHabitNames;
  final int activeHabitCount;

  /// Suggestions were derived from the interests (done once per visit).
  final bool starterSeeded;
  final NotificationChoice notifications;

  /// Evening must come after morning.
  bool get timesValid => eveningMinutes > morningMinutes;

  bool habitExists(HabitSuggestion h) => existingHabitNames.contains(h.name.toLowerCase());

  /// Selected templates / habits that still need creating.
  Set<String> get pendingTemplates => selectedTemplates.difference(createdTemplates);
  List<HabitSuggestion> get pendingHabits => [
    for (final id in selectedHabits)
      if (OnboardingOptions.habitById(id) case final h? when !habitExists(h)) h,
  ];

  OnboardingState copyWith({
    OnboardingPage? page,
    Set<String>? goals,
    Set<String>? interests,
    ThemePreference? theme,
    int? morningMinutes,
    int? eveningMinutes,
    Set<String>? selectedTemplates,
    Set<String>? createdTemplates,
    Set<String>? selectedHabits,
    Set<String>? existingHabitNames,
    int? activeHabitCount,
    bool? starterSeeded,
    NotificationChoice? notifications,
  }) => OnboardingState(
    page: page ?? this.page,
    goals: goals ?? this.goals,
    interests: interests ?? this.interests,
    theme: theme ?? this.theme,
    morningMinutes: morningMinutes ?? this.morningMinutes,
    eveningMinutes: eveningMinutes ?? this.eveningMinutes,
    selectedTemplates: selectedTemplates ?? this.selectedTemplates,
    createdTemplates: createdTemplates ?? this.createdTemplates,
    selectedHabits: selectedHabits ?? this.selectedHabits,
    existingHabitNames: existingHabitNames ?? this.existingHabitNames,
    activeHabitCount: activeHabitCount ?? this.activeHabitCount,
    starterSeeded: starterSeeded ?? this.starterSeeded,
    notifications: notifications ?? this.notifications,
  );
}

/// Result of creating the starter routines and habits.
class StarterResult {
  const StarterResult({required this.routines, required this.habits, this.limitMessage});

  final int routines;
  final int habits;

  /// Set when the free habit limit stopped some habits from being created.
  final String? limitMessage;
}

/// Habit toggle outcome; [limitMessage] is set when the free plan is full.
class HabitToggle {
  const HabitToggle.ok() : limitMessage = null;
  const HabitToggle.blocked(String this.limitMessage);

  final String? limitMessage;
  bool get blocked => limitMessage != null;
}

final onboardingControllerProvider = AsyncNotifierProvider<OnboardingController, OnboardingState>(
  OnboardingController.new,
);

/// Drives the onboarding flow and persists every answer so that a restart
/// resumes on the same page with the same selections.
class OnboardingController extends AsyncNotifier<OnboardingState> {
  ProfileRepository get _profile => ref.read(profileRepositoryProvider);
  PreferencesRepository get _prefs => ref.read(preferencesRepositoryProvider);

  OnboardingState get _s => state.requireValue;

  @override
  Future<OnboardingState> build() async {
    final profile = await _profile.get();
    final step = await _prefs.onboardingStep();
    final theme = await _prefs.getThemeMode();
    var s = OnboardingState(
      page: OnboardingPage.fromIndex(step),
      goals: profile.goals.toSet(),
      interests: profile.interests.toSet(),
      theme: theme,
      morningMinutes: profile.morningMinutes,
      eveningMinutes: profile.eveningMinutes,
    );
    s = await _withExisting(s);
    if (s.page.index >= OnboardingPage.starter.index) s = _seed(s);
    return s;
  }

  Future<OnboardingState> _withExisting(OnboardingState s) async {
    final routines = await ref.read(routineRepositoryProvider).watchAll().first;
    final habits = await ref.read(habitRepositoryProvider).watchActive().first;
    return s.copyWith(
      createdTemplates: {for (final r in routines) ?r.templateKey},
      existingHabitNames: {for (final h in habits) h.name.toLowerCase()},
      activeHabitCount: habits.length,
    );
  }

  OnboardingState _seed(OnboardingState s) {
    if (s.starterSeeded) return s;
    final templates = OnboardingOptions.suggestedTemplateKeys(s.interests).difference(s.createdTemplates);
    final remaining = _habitCapacity(s);
    final habits = OnboardingOptions.defaultHabitSelection(s.interests)
        .where((id) => !s.habitExists(OnboardingOptions.habitById(id)!))
        .take(remaining)
        .toSet();
    return s.copyWith(selectedTemplates: templates, selectedHabits: habits, starterSeeded: true);
  }

  bool get _isPremium => ref.read(premiumProvider);

  int _habitCapacity(OnboardingState s) =>
      _isPremium ? 1 << 20 : (LimitPolicy.freeActiveHabits - s.activeHabitCount).clamp(0, LimitPolicy.freeActiveHabits);

  // ------------------------------------------------------------- navigation

  /// Persists the answers and moves to [page].
  Future<void> goTo(OnboardingPage page) async {
    var s = _s.copyWith(page: page);
    if (page == OnboardingPage.starter) s = _seed(await _withExisting(s));
    state = AsyncData(s);
    await _persist(s);
  }

  Future<void> next() => goTo(OnboardingPage.fromIndex(_s.page.index + 1));

  Future<void> back() async {
    if (_s.page.index == 0) return;
    await goTo(OnboardingPage.fromIndex(_s.page.index - 1));
  }

  Future<void> _persist(OnboardingState s) async {
    final profile = await _profile.get();
    await _profile.update(
      profile.copyWith(
        goals: _ordered(s.goals, OnboardingOptions.goals),
        interests: _ordered(s.interests, OnboardingOptions.interests),
        preferredTheme: s.theme,
        morningMinutes: s.morningMinutes,
        eveningMinutes: s.eveningMinutes,
      ),
    );
    await _prefs.setOnboardingStep(s.page.index);
  }

  static List<String> _ordered(Set<String> keys, List<OnboardingOption> options) => [
    for (final o in options)
      if (keys.contains(o.key)) o.key,
  ];

  // ---------------------------------------------------------------- answers

  void toggleGoal(String key) => state = AsyncData(_s.copyWith(goals: _toggle(_s.goals, key)));

  void toggleInterest(String key) => state = AsyncData(
    _s.copyWith(
      interests: _toggle(_s.interests, key),
      // Interests changed: suggestions are re-derived on the starter page.
      starterSeeded: false,
    ),
  );

  /// Applies the theme immediately (live preview) and saves it.
  Future<void> setTheme(ThemePreference theme) async {
    state = AsyncData(_s.copyWith(theme: theme));
    await _prefs.setThemeMode(theme);
  }

  void setMorning(int minutes) => state = AsyncData(_s.copyWith(morningMinutes: minutes % 1440));

  void setEvening(int minutes) => state = AsyncData(_s.copyWith(eveningMinutes: minutes % 1440));

  void toggleTemplate(String key) {
    if (_s.createdTemplates.contains(key)) return;
    state = AsyncData(_s.copyWith(selectedTemplates: _toggle(_s.selectedTemplates, key)));
  }

  /// Selecting more habits than the free plan allows is refused with the
  /// limit explanation.
  HabitToggle toggleHabit(String id) {
    final s = _s;
    final h = OnboardingOptions.habitById(id);
    if (h == null || s.habitExists(h)) return const HabitToggle.ok();
    if (!s.selectedHabits.contains(id)) {
      final decision = LimitPolicy.canAddActiveHabit(
        activeCount: s.activeHabitCount + s.pendingHabits.length,
        isPremium: _isPremium,
      );
      if (decision.blocked) return HabitToggle.blocked(decision.message!);
    }
    state = AsyncData(s.copyWith(selectedHabits: _toggle(s.selectedHabits, id)));
    return const HabitToggle.ok();
  }

  static Set<String> _toggle(Set<String> set, String key) =>
      set.contains(key) ? ({...set}..remove(key)) : {...set, key};

  // ---------------------------------------------------------------- starter

  /// Creates the selected template routines and starter habits for real.
  /// Already-created items are skipped, so this is safe to call again.
  Future<StarterResult> createStarter() async {
    final routinesRepo = ref.read(routineRepositoryProvider);
    final habitsRepo = ref.read(habitRepositoryProvider);
    var s = _s;
    var routines = 0;
    var habits = 0;
    String? limitMessage;
    for (final t in kRoutineTemplates) {
      if (!s.pendingTemplates.contains(t.key)) continue;
      await routinesRepo.createFromTemplate(t);
      routines++;
      s = s.copyWith(createdTemplates: {...s.createdTemplates, t.key});
      state = AsyncData(s);
    }
    for (final h in s.pendingHabits) {
      try {
        await habitsRepo.create(
          HabitDraft(name: h.name, icon: h.icon, color: h.color),
          isPremium: _isPremium,
        );
      } on LimitReachedException catch (e) {
        limitMessage = e.userMessage;
        break;
      }
      habits++;
      s = s.copyWith(
        existingHabitNames: {...s.existingHabitNames, h.name.toLowerCase()},
        activeHabitCount: s.activeHabitCount + 1,
      );
      state = AsyncData(s);
    }
    return StarterResult(routines: routines, habits: habits, limitMessage: limitMessage);
  }

  // ---------------------------------------------------------- notifications

  /// Asks the OS for notification permission (after the value was
  /// explained) and records the answer. A denial is respected: reminders
  /// stay off and we do not ask again during onboarding.
  Future<bool> requestNotifications() async {
    var granted = false;
    try {
      granted = await ref.read(notificationServiceProvider).requestPermission();
    } catch (e, st) {
      AppLogger.warning('Notification permission request failed.', e, st);
    }
    await _prefs.setNotificationsEnabled(granted);
    state = AsyncData(_s.copyWith(notifications: granted ? NotificationChoice.granted : NotificationChoice.denied));
    return granted;
  }

  void skipNotifications() => state = AsyncData(_s.copyWith(notifications: NotificationChoice.skipped));

  // ----------------------------------------------------------------- finish

  /// Finishes after a sign-in. When the user chose to replace this device's
  /// data with their account's, the account profile already marks
  /// onboarding complete and must not be overwritten with local answers.
  Future<void> finishAfterSignIn() async {
    final profile = await _profile.get();
    if (profile.onboardingCompleted) return;
    await finish();
  }

  /// Saves every answer and marks onboarding complete; the router then
  /// moves to Today.
  Future<void> finish() async {
    final s = _s;
    await _prefs.setOnboardingStep(OnboardingPage.account.index);
    await _profile.completeOnboarding(
      goals: _ordered(s.goals, OnboardingOptions.goals),
      interests: _ordered(s.interests, OnboardingOptions.interests),
      theme: s.theme,
      morningMinutes: s.morningMinutes,
      eveningMinutes: s.eveningMinutes,
    );
  }
}
