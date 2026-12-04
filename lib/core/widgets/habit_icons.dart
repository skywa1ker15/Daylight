import 'package:material_ui/material_ui.dart';

/// Habit / routine icon catalogue. Persist the **key**, never code points.
const Map<String, IconData> kHabitIcons = {
  'sun': Icons.wb_sunny_rounded,
  'moon': Icons.dark_mode_rounded,
  'book': Icons.menu_book_rounded,
  'dumbbell': Icons.fitness_center_rounded,
  'water': Icons.water_drop_rounded,
  'bed': Icons.bed_rounded,
  'run': Icons.directions_run_rounded,
  'meditate': Icons.self_improvement_rounded,
  'journal': Icons.edit_note_rounded,
  'check': Icons.check_circle_rounded,
  'star': Icons.star_rounded,
  'heart': Icons.favorite_rounded,
  'leaf': Icons.eco_rounded,
  'focus': Icons.center_focus_strong_rounded,
  'coffee': Icons.local_cafe_rounded,
  'music': Icons.music_note_rounded,
  'code': Icons.code_rounded,
  'walk': Icons.directions_walk_rounded,
  'sleep': Icons.bedtime_rounded,
  'broom': Icons.cleaning_services_rounded,
  'target': Icons.track_changes_rounded,
  'timer': Icons.timer_rounded,
  'sparkle': Icons.auto_awesome_rounded,
  'brain': Icons.psychology_rounded,
};

/// Eight colour presets (ARGB ints, persisted as-is) that read well on both
/// the off-white and the midnight backgrounds.
const List<int> kHabitColors = [
  0xFFE8912D, // amber
  0xFFE5704F, // coral
  0xFFD8668C, // rose
  0xFF8C7AE0, // lavender
  0xFF3E8ED8, // ocean
  0xFF2FA59B, // teal
  0xFF66A874, // sage
  0xFF7D8796, // slate
];

/// Accessible names for [kHabitColors], index-aligned.
const List<String> kHabitColorNames = [
  'Amber',
  'Coral',
  'Rose',
  'Lavender',
  'Ocean',
  'Teal',
  'Sage',
  'Slate',
];

/// Icon lookup helpers.
abstract final class HabitIcons {
  static const String fallbackKey = 'check';
  static const String defaultKey = 'sun';

  static List<String> get keys => kHabitIcons.keys.toList(growable: false);

  /// Icon for a stored key; unknown/null keys fall back to a check mark.
  static IconData iconFor(String? key) => kHabitIcons[key] ?? kHabitIcons[fallbackKey]!;

  /// Readable name for semantics, e.g. 'dumbbell' → 'Dumbbell'.
  static String labelFor(String key) =>
      key.isEmpty ? key : key[0].toUpperCase() + key.substring(1);

  /// Default colour preset.
  static const int defaultColor = 0xFFE8912D;

  /// Name of a colour preset (falls back to "Custom colour").
  static String colorName(int argb) {
    final i = kHabitColors.indexOf(argb);
    return i < 0 ? 'Custom colour' : kHabitColorNames[i];
  }
}

/// Shorthand for [HabitIcons.iconFor].
IconData iconFor(String? key) => HabitIcons.iconFor(key);
