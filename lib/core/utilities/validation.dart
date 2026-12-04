import '../errors/app_exception.dart';

/// Maximum lengths for user-entered text.
abstract final class TextLimits {
  static const int name = 60;
  static const int description = 280;
  static const int taskTitle = 120;
  static const int stepTitle = 120;
  static const int reflection = 2000;
  static const int displayName = 60;
}

/// Input validation helpers. All of them throw [ValidationException].
abstract final class Validate {
  /// Trims [value] and ensures it is non-empty and at most [max] characters.
  static String requiredText(String value, {required String field, required int max, String? label}) {
    final trimmed = value.trim();
    final what = label ?? _label(field);
    if (trimmed.isEmpty) {
      throw ValidationException(field, '$what can\'t be empty.');
    }
    if (trimmed.characters > max) {
      throw ValidationException(field, '$what must be $max characters or fewer.');
    }
    return trimmed;
  }

  /// Trims [value]; returns null when empty. Ensures at most [max] characters.
  static String? optionalText(String? value, {required String field, required int max, String? label}) {
    if (value == null) return null;
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.characters > max) {
      throw ValidationException(field, '${label ?? _label(field)} must be $max characters or fewer.');
    }
    return trimmed;
  }

  /// Validates minutes after midnight (0..1439).
  static int? minutesOfDay(int? minutes, {required String field}) {
    if (minutes == null) return null;
    if (minutes < 0 || minutes > 1439) {
      throw ValidationException(field, 'Please choose a valid time.');
    }
    return minutes;
  }

  static String _label(String field) => switch (field) {
        'name' => 'Name',
        'title' => 'Title',
        'description' => 'Description',
        'displayName' => 'Display name',
        _ => field.isEmpty ? 'Value' : '${field[0].toUpperCase()}${field.substring(1)}',
      };
}

extension on String {
  /// Number of user-perceived characters (approximated by Unicode code points,
  /// so emoji and accented letters count once).
  int get characters => runes.length;
}
