/// Built-in routine templates (product spec §8). Templates are editable
/// starting points: creating one copies the steps into a normal routine.
library;

import 'schedule.dart';

/// When a routine is usually done. Persisted by [name].
enum RoutineTimeOfDay {
  morning,
  afternoon,
  evening,
  anytime;

  static RoutineTimeOfDay fromName(String? name) =>
      RoutineTimeOfDay.values.firstWhere((t) => t.name == name, orElse: () => RoutineTimeOfDay.anytime);

  String get label => switch (this) {
        RoutineTimeOfDay.morning => 'Morning',
        RoutineTimeOfDay.afternoon => 'Afternoon',
        RoutineTimeOfDay.evening => 'Evening',
        RoutineTimeOfDay.anytime => 'Anytime',
      };
}

class RoutineTemplateStep {
  const RoutineTemplateStep(this.title, {this.description, this.durationMinutes});

  final String title;
  final String? description;
  final int? durationMinutes;
}

class RoutineTemplate {
  const RoutineTemplate({
    required this.key,
    required this.name,
    required this.description,
    required this.icon,
    required this.color,
    required this.timeOfDay,
    required this.steps,
    this.schedule = const HabitSchedule.daily(),
  });

  /// Stable key persisted as `routines.templateKey`.
  final String key;
  final String name;
  final String description;

  /// Icon key (mapped to an `Icons.*_rounded` glyph by the design system).
  final String icon;

  /// ARGB colour.
  final int color;
  final RoutineTimeOfDay timeOfDay;
  final HabitSchedule schedule;
  final List<RoutineTemplateStep> steps;

  int get totalMinutes => steps.fold(0, (sum, s) => sum + (s.durationMinutes ?? 0));
}

/// Icon keys the design system maps to `Icons.*_rounded`.
const List<String> kIconKeys = [
  'sun', 'moon', 'book', 'dumbbell', 'water', 'bed', 'run', 'meditate', 'journal', 'check', 'star', 'heart', //
  'leaf', 'focus', 'coffee', 'music', 'code', 'walk', 'sleep', 'broom', 'target', 'timer', 'sparkle', 'brain',
];

const RoutineTemplate kMorningTemplate = RoutineTemplate(
  key: 'morning',
  name: 'Morning',
  description: 'Start the day calm, hydrated and with a plan.',
  icon: 'sun',
  color: 0xFFF2A93B,
  timeOfDay: RoutineTimeOfDay.morning,
  steps: [
    RoutineTemplateStep('Wake up', description: 'Get up with your first alarm.', durationMinutes: 1),
    RoutineTemplateStep('Drink water', description: 'A full glass to rehydrate.', durationMinutes: 1),
    RoutineTemplateStep('Stretch', description: 'Loosen up for a few minutes.', durationMinutes: 5),
    RoutineTemplateStep('Make the bed', durationMinutes: 2),
    RoutineTemplateStep('Read', description: 'A few pages of something good.', durationMinutes: 10),
    RoutineTemplateStep('Plan the day', description: 'Pick your top priorities.', durationMinutes: 5),
  ],
);

const RoutineTemplate kEveningTemplate = RoutineTemplate(
  key: 'evening',
  name: 'Evening',
  description: 'Wind down and set tomorrow up for success.',
  icon: 'moon',
  color: 0xFF7B6CF6,
  timeOfDay: RoutineTimeOfDay.evening,
  steps: [
    RoutineTemplateStep('Prepare for tomorrow', description: 'Lay out what you need.', durationMinutes: 5),
    RoutineTemplateStep('Tidy the room', durationMinutes: 5),
    RoutineTemplateStep('Journal', description: 'Write down a few thoughts.', durationMinutes: 5),
    RoutineTemplateStep('Read', durationMinutes: 15),
    RoutineTemplateStep('Prepare for sleep', description: 'Screens away, lights low.', durationMinutes: 5),
  ],
);

const RoutineTemplate kStudyTemplate = RoutineTemplate(
  key: 'study',
  name: 'Study',
  description: 'A focused session with a clear goal and a short break.',
  icon: 'book',
  color: 0xFF4C8DF6,
  timeOfDay: RoutineTimeOfDay.anytime,
  steps: [
    RoutineTemplateStep('Set a goal', description: 'Decide what done looks like.', durationMinutes: 2),
    RoutineTemplateStep('Prepare workspace', description: 'Clear the desk, silence notifications.', durationMinutes: 3),
    RoutineTemplateStep('Focus session', description: 'Deep work, one task.', durationMinutes: 25),
    RoutineTemplateStep('Short break', description: 'Stand up and move.', durationMinutes: 5),
    RoutineTemplateStep('Review progress', description: 'Note what you finished.', durationMinutes: 3),
  ],
);

const RoutineTemplate kWorkoutTemplate = RoutineTemplate(
  key: 'workout',
  name: 'Workout',
  description: 'Warm up, train and track how it went.',
  icon: 'dumbbell',
  color: 0xFFEF6A4C,
  timeOfDay: RoutineTimeOfDay.anytime,
  steps: [
    RoutineTemplateStep('Warm up', description: 'Get your heart rate up gently.', durationMinutes: 5),
    RoutineTemplateStep('Main workout', durationMinutes: 30),
    RoutineTemplateStep('Cool down', description: 'Stretch and breathe.', durationMinutes: 5),
    RoutineTemplateStep('Record progress', description: 'Log what you did.', durationMinutes: 2),
  ],
);

/// All built-in templates, in display order.
const List<RoutineTemplate> kRoutineTemplates = [
  kMorningTemplate,
  kEveningTemplate,
  kStudyTemplate,
  kWorkoutTemplate,
];

/// Looks up a template by its key.
RoutineTemplate? routineTemplateByKey(String? key) {
  for (final t in kRoutineTemplates) {
    if (t.key == key) return t;
  }
  return null;
}
