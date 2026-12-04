/// Static choices offered during onboarding (product spec §5) and the rules
/// that turn the user's interests into starter suggestions.
library;

import 'package:daylight/core/domain/routine_templates.dart';
import 'package:daylight/core/widgets/habit_icons.dart';
import 'package:material_ui/material_ui.dart';

/// One selectable option (goal or interest). [key] is what gets persisted.
class OnboardingOption {
  const OnboardingOption(this.key, this.label, this.icon);

  final String key;
  final String label;
  final IconData icon;
}

/// The onboarding pages, in order. The index is persisted as
/// `onboarding_step` so a restart resumes where the user left off.
enum OnboardingPage {
  welcome,
  concept,
  goals,
  interests,
  theme,
  times,
  starter,
  notifications,
  account;

  static OnboardingPage fromIndex(int index) => OnboardingPage.values[index.clamp(0, OnboardingPage.values.length - 1)];
}

abstract final class OnboardingOptions {
  static const List<OnboardingOption> goals = [
    OnboardingOption('consistency', 'Build consistent habits', Icons.repeat_rounded),
    OnboardingOption('productivity', 'Get more done', Icons.bolt_rounded),
    OnboardingOption('calm', 'Feel calmer, less rushed', Icons.spa_rounded),
    OnboardingOption('health', 'Look after my health', Icons.favorite_rounded),
    OnboardingOption('sleep', 'Sleep better', Icons.bedtime_rounded),
    OnboardingOption('learning', 'Keep learning', Icons.school_rounded),
    OnboardingOption('reflection', 'Reflect on my days', Icons.auto_stories_rounded),
    OnboardingOption('organisation', 'Stay organised', Icons.checklist_rounded),
  ];

  /// Interests listed in the product spec.
  static const List<OnboardingOption> interests = [
    OnboardingOption('productivity', 'Productivity', Icons.track_changes_rounded),
    OnboardingOption('fitness', 'Fitness', Icons.fitness_center_rounded),
    OnboardingOption('reading', 'Reading', Icons.menu_book_rounded),
    OnboardingOption('study', 'Study', Icons.school_rounded),
    OnboardingOption('personal_growth', 'Personal growth', Icons.self_improvement_rounded),
    OnboardingOption('better_sleep', 'Better sleep', Icons.bedtime_rounded),
    OnboardingOption('general_organisation', 'General organisation', Icons.checklist_rounded),
  ];

  static const Map<String, List<String>> _templatesByInterest = {
    'productivity': ['morning'],
    'fitness': ['workout'],
    'reading': ['evening'],
    'study': ['study'],
    'personal_growth': ['morning', 'evening'],
    'better_sleep': ['evening'],
    'general_organisation': ['morning', 'evening'],
  };

  /// Template keys suggested for [interests] (morning + evening when none).
  static Set<String> suggestedTemplateKeys(Iterable<String> interests) {
    final keys = <String>{for (final i in interests) ...?_templatesByInterest[i]};
    return keys.isEmpty ? {'morning', 'evening'} : keys;
  }

  /// All templates with the suggested ones first.
  static List<RoutineTemplate> orderedTemplates(Iterable<String> interests) {
    final suggested = suggestedTemplateKeys(interests);
    return [
      ...kRoutineTemplates.where((t) => suggested.contains(t.key)),
      ...kRoutineTemplates.where((t) => !suggested.contains(t.key)),
    ];
  }

  static const List<HabitSuggestion> habits = [
    HabitSuggestion('water', 'Drink a glass of water', 'water', 5),
    HabitSuggestion('plan', 'Plan tomorrow', 'target', 0, interest: 'productivity'),
    HabitSuggestion('move', 'Move for 20 minutes', 'run', 4, interest: 'fitness'),
    HabitSuggestion('read', 'Read 10 pages', 'book', 6, interest: 'reading'),
    HabitSuggestion('study', 'Focused study session', 'focus', 7, interest: 'study'),
    HabitSuggestion('journal', 'Journal for 5 minutes', 'journal', 2, interest: 'personal_growth'),
    HabitSuggestion('meditate', 'Meditate', 'meditate', 3, interest: 'personal_growth'),
    HabitSuggestion('screens', 'Screens off before bed', 'bed', 7, interest: 'better_sleep'),
    HabitSuggestion('tidy', 'Tidy up for 10 minutes', 'broom', 1, interest: 'general_organisation'),
  ];

  static HabitSuggestion? habitById(String id) {
    for (final h in habits) {
      if (h.id == id) return h;
    }
    return null;
  }

  /// Habit suggestions relevant to [interests] (always including water).
  static List<HabitSuggestion> habitSuggestions(Iterable<String> interests) {
    final set = interests.toSet();
    if (set.isEmpty) {
      return habits.where((h) => const {'water', 'plan', 'read'}.contains(h.id)).toList();
    }
    return habits.where((h) => h.interest == null || set.contains(h.interest)).toList();
  }

  /// Habits pre-selected for [interests]: up to three interest-matched ones.
  static Set<String> defaultHabitSelection(Iterable<String> interests) {
    final matched = habitSuggestions(interests).where((h) => h.interest != null).map((h) => h.id).take(3).toSet();
    return matched.isEmpty ? {'water'} : matched;
  }
}

/// A starter habit offered during onboarding. [colorIndex] indexes
/// [kHabitColors]; [icon] is a [kHabitIcons] key.
class HabitSuggestion {
  const HabitSuggestion(this.id, this.name, this.icon, this.colorIndex, {this.interest});

  final String id;
  final String name;
  final String icon;
  final int colorIndex;
  final String? interest;

  int get color => kHabitColors[colorIndex % kHabitColors.length];
}
