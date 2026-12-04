/// Small, locale-independent date helpers for the settings screens.
abstract final class SettingsFormat {
  static const List<String> _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec', //
  ];

  /// `12 Mar 2026` (local time).
  static String date(DateTime value) {
    final d = value.toLocal();
    return '${d.day} ${_months[d.month - 1]} ${d.year}';
  }

  /// Human "time ago" relative to [now]: `just now`, `5 min ago`,
  /// `3 h ago`, `yesterday`, else the date.
  static String relative(DateTime value, DateTime now) {
    final diff = now.difference(value);
    if (diff.isNegative || diff.inSeconds < 60) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
    if (diff.inHours < 24) return '${diff.inHours} h ago';
    final a = value.toLocal();
    final b = now.toLocal();
    final days = DateTime(b.year, b.month, b.day).difference(DateTime(a.year, a.month, a.day)).inDays;
    if (days == 1) return 'yesterday';
    return 'on ${date(value)}';
  }

  /// Up to two initials from a name or email (`Ada Lovelace` → `AL`).
  static String initials(String? displayName, String? email) {
    String firstChars(String s, int n) => String.fromCharCodes(s.runes.take(n));
    final name = displayName?.trim() ?? '';
    if (name.isNotEmpty) {
      final parts = name.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
      if (parts.length == 1) return firstChars(parts.first, 2).toUpperCase();
      return (firstChars(parts.first, 1) + firstChars(parts.last, 1)).toUpperCase();
    }
    final mail = email?.trim() ?? '';
    if (mail.isNotEmpty) return firstChars(mail, 1).toUpperCase();
    return '';
  }
}
