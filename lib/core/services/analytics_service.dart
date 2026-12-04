import 'package:firebase_analytics/firebase_analytics.dart';

import 'app_logger.dart';

/// Product analytics. A no-op unless Firebase is configured **and** the user
/// granted `analytics_consent`. Never sends personal data: event parameters
/// are restricted to numbers, booleans and short enum-like strings.
abstract interface class AnalyticsService {
  bool get isActive;
  Future<void> setConsent(bool granted);
  Future<void> logEvent(String name, [Map<String, Object?> parameters = const {}]);
  Future<void> logScreen(String screenName);
}

class NoopAnalyticsService implements AnalyticsService {
  const NoopAnalyticsService();
  @override
  bool get isActive => false;
  @override
  Future<void> setConsent(bool granted) async {}
  @override
  Future<void> logEvent(String name, [Map<String, Object?> parameters = const {}]) async {}
  @override
  Future<void> logScreen(String screenName) async {}
}

/// Strips anything that could identify a person from analytics parameters.
abstract final class AnalyticsSanitizer {
  static final RegExp _name = RegExp(r'^[a-zA-Z][a-zA-Z0-9_]{0,39}$');
  static final RegExp _safeValue = RegExp(r'^[a-zA-Z0-9_\-./]{0,36}$');
  static const Set<String> _blockedKeys = {
    'email', 'name', 'display_name', 'uid', 'user_id', 'token', 'purchase_token', 'title', 'note', 'text', 'answer',
  };

  static bool isValidName(String name) => _name.hasMatch(name) && !name.startsWith('firebase_') && !name.startsWith('google_');

  static Map<String, Object> sanitize(Map<String, Object?> input) {
    final out = <String, Object>{};
    input.forEach((key, value) {
      if (!isValidName(key) || _blockedKeys.contains(key.toLowerCase())) return;
      switch (value) {
        case num n:
          out[key] = n;
        case bool b:
          out[key] = b ? 1 : 0;
        case String s when _safeValue.hasMatch(s) && !s.contains('@'):
          out[key] = s;
        default:
          break;
      }
    });
    return out;
  }
}

class FirebaseAnalyticsService implements AnalyticsService {
  FirebaseAnalyticsService({FirebaseAnalytics? analytics, this._consent = false})
      : _analytics = analytics ?? FirebaseAnalytics.instance;

  final FirebaseAnalytics _analytics;
  bool _consent;

  @override
  bool get isActive => _consent;

  @override
  Future<void> setConsent(bool granted) async {
    _consent = granted;
    try {
      await _analytics.setAnalyticsCollectionEnabled(granted);
      if (!granted) await _analytics.resetAnalyticsData();
    } catch (e) {
      AppLogger.warning('Updating analytics consent failed.', e);
    }
  }

  @override
  Future<void> logEvent(String name, [Map<String, Object?> parameters = const {}]) async {
    if (!_consent || !AnalyticsSanitizer.isValidName(name)) return;
    try {
      await _analytics.logEvent(name: name, parameters: AnalyticsSanitizer.sanitize(parameters));
    } catch (e) {
      AppLogger.debug('Analytics event dropped: $e');
    }
  }

  @override
  Future<void> logScreen(String screenName) async {
    if (!_consent) return;
    try {
      await _analytics.logScreenView(screenName: screenName);
    } catch (e) {
      AppLogger.debug('Analytics screen dropped: $e');
    }
  }
}
