import 'dart:convert';

/// Helpers for TEXT columns that hold JSON lists / maps.
abstract final class JsonColumns {
  static List<String> decodeStringList(String? raw) {
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return List.unmodifiable(decoded.whereType<String>());
      }
    } on FormatException {
      // Corrupted value: treat as empty rather than crashing the UI.
    }
    return const [];
  }

  static String encodeStringList(Iterable<String> values) => jsonEncode(values.toList());

  static Map<String, String> decodeStringMap(String? raw) {
    if (raw == null || raw.isEmpty) return const {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return Map.unmodifiable({
          for (final e in decoded.entries)
            if (e.key is String && e.value is String) e.key as String: e.value as String,
        });
      }
    } on FormatException {
      // Corrupted value: treat as empty.
    }
    return const {};
  }

  static String encodeStringMap(Map<String, String> values) => jsonEncode(values);
}
