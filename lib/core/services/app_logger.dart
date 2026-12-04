import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';

/// Severity of a log entry.
enum LogLevel { debug, info, warning, error }

/// Receives error-level entries (used to forward to the crash reporter when
/// the user has opted in). Messages are already redacted.
typedef LogErrorSink = void Function(String message, Object? error, StackTrace? stackTrace);

/// The only logger in the app (no `print`).
///
/// * Writes through `dart:developer` `log` and **only in debug builds**.
/// * Every message and error description is passed through [redact], which
///   removes e-mail addresses, bearer/JWT tokens, Google purchase tokens and
///   other long opaque secrets, so nothing personal ends up in logs.
abstract final class AppLogger {
  static const String _name = 'daylight';

  /// Optional sink for errors (installed by the crash reporter when enabled).
  static LogErrorSink? errorSink;

  /// Whether entries are written. Defaults to debug builds only.
  static bool enabled = kDebugMode;

  static void debug(String message) => _log(LogLevel.debug, message);
  static void info(String message) => _log(LogLevel.info, message);
  static void warning(String message, [Object? error, StackTrace? stackTrace]) =>
      _log(LogLevel.warning, message, error, stackTrace);

  static void error(String message, [Object? error, StackTrace? stackTrace]) {
    _log(LogLevel.error, message, error, stackTrace);
    final sink = errorSink;
    if (sink != null) {
      try {
        sink(redact(message), error, stackTrace);
      } catch (_) {
        // A failing sink must never break the caller.
      }
    }
  }

  static void _log(LogLevel level, String message, [Object? error, StackTrace? stackTrace]) {
    if (!enabled) return;
    developer.log(
      redact(message),
      name: _name,
      level: switch (level) {
        LogLevel.debug => 500,
        LogLevel.info => 800,
        LogLevel.warning => 900,
        LogLevel.error => 1000,
      },
      error: error == null ? null : redact(error.toString()),
      stackTrace: stackTrace,
    );
  }

  static final RegExp _email = RegExp(r'[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}');
  static final RegExp _bearer = RegExp(r'(Bearer|Token|token|idToken|accessToken|purchaseToken)(\s*[:=]\s*|\s+)"?[^\s",}]+');
  static final RegExp _jwt = RegExp(r'eyJ[A-Za-z0-9_\-]+\.[A-Za-z0-9_\-]+\.[A-Za-z0-9_\-]*');
  // Play purchase tokens and other long opaque strings (base64url-ish, 40+ chars).
  static final RegExp _opaque = RegExp(r'[A-Za-z0-9_\-.]{40,}');

  /// Removes personal data and secrets from [input].
  static String redact(String input) {
    var out = input.replaceAll(_jwt, '<jwt>');
    out = out.replaceAllMapped(_bearer, (m) => '${m.group(1)}${m.group(2)}<redacted>');
    out = out.replaceAll(_email, '<email>');
    out = out.replaceAll(_opaque, '<redacted>');
    return out;
  }
}
