import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';

import 'app_logger.dart';

/// Crash reporting. A no-op unless Firebase is configured **and** the user
/// granted `crash_reports_consent`. Reports carry no user identifier, and
/// error descriptions are redacted with [AppLogger.redact].
abstract interface class CrashReporter {
  bool get isActive;
  Future<void> setConsent(bool granted);
  Future<void> recordError(Object error, StackTrace? stackTrace, {String? reason, bool fatal = false});
}

class NoopCrashReporter implements CrashReporter {
  const NoopCrashReporter();
  @override
  bool get isActive => false;
  @override
  Future<void> setConsent(bool granted) async {}
  @override
  Future<void> recordError(Object error, StackTrace? stackTrace, {String? reason, bool fatal = false}) async {}
}

/// An error whose description was redacted before leaving the device.
class RedactedError implements Exception {
  RedactedError(Object original)
      : type = original.runtimeType.toString(),
        description = AppLogger.redact(original.toString());
  final String type;
  final String description;
  @override
  String toString() => '$type: $description';
}

class FirebaseCrashReporter implements CrashReporter {
  FirebaseCrashReporter({FirebaseCrashlytics? crashlytics, this._consent = false})
      : _crashlytics = crashlytics ?? FirebaseCrashlytics.instance;

  final FirebaseCrashlytics _crashlytics;
  bool _consent;

  @override
  bool get isActive => _consent && !kDebugMode;

  @override
  Future<void> setConsent(bool granted) async {
    _consent = granted;
    try {
      await _crashlytics.setCrashlyticsCollectionEnabled(granted && !kDebugMode);
      if (!granted) await _crashlytics.deleteUnsentReports();
    } catch (e) {
      AppLogger.debug('Updating crash consent failed: $e');
    }
    AppLogger.errorSink = isActive ? (message, error, stack) => recordError(error ?? message, stack, reason: message) : null;
  }

  @override
  Future<void> recordError(Object error, StackTrace? stackTrace, {String? reason, bool fatal = false}) async {
    if (!isActive) return;
    try {
      await _crashlytics.recordError(
        RedactedError(error),
        stackTrace,
        reason: reason == null ? null : AppLogger.redact(reason),
        fatal: fatal,
        printDetails: false,
      );
    } catch (_) {
      // Never let crash reporting crash the app.
    }
  }
}

/// Routes uncaught framework and platform errors to [reporter()] (which may
/// be a no-op). Call once at startup; [reporter] is read lazily so consent
/// changes take effect immediately.
void installErrorHooks(CrashReporter Function() reporter) {
  final previous = FlutterError.onError;
  FlutterError.onError = (details) {
    if (previous != null) {
      previous(details);
    } else {
      FlutterError.presentError(details);
    }
    AppLogger.warning('Flutter error: ${details.exceptionAsString()}', null, details.stack);
    reporter().recordError(details.exception, details.stack, reason: details.context?.toDescription(), fatal: false);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    AppLogger.warning('Uncaught platform error.', error, stack);
    reporter().recordError(error, stack, fatal: true);
    return true;
  };
}
