import 'package:daylight/app/configuration/app_config.dart';
import 'package:daylight/core/services/firebase_bootstrap.dart';
import 'package:flutter_test/flutter_test.dart';

const _full = {
  'FIREBASE_API_KEY': 'key',
  'FIREBASE_APP_ID': '1:123:android:abc',
  'FIREBASE_MESSAGING_SENDER_ID': '123',
  'FIREBASE_PROJECT_ID': 'daylight-test',
  'FIREBASE_STORAGE_BUCKET': 'daylight-test.firebasestorage.app',
  'GOOGLE_SERVER_CLIENT_ID': '123-web.apps.googleusercontent.com',
};

void main() {
  group('AppConfig.fromMap', () {
    test('empty environment → defaults, Firebase not configured', () {
      final c = AppConfig.fromMap(const {});
      expect(c.isFirebaseConfigured, isFalse);
      expect(c.isGoogleSignInConfigured, isFalse);
      expect(c.playSubscriptionId, 'daylight_plus');
      expect(c.playBasePlanId, 'monthly');
      expect(c.functionsRegion, 'us-central1');
      expect(c.missingFirebaseKeys, [
        'FIREBASE_API_KEY',
        'FIREBASE_APP_ID',
        'FIREBASE_MESSAGING_SENDER_ID',
        'FIREBASE_PROJECT_ID',
      ]);
    });

    test('all Firebase values → configured; storage bucket optional', () {
      expect(AppConfig.fromMap(_full).isFirebaseConfigured, isTrue);
      expect(AppConfig.fromMap(_full).isGoogleSignInConfigured, isTrue);
      final noBucket = Map.of(_full)..remove('FIREBASE_STORAGE_BUCKET');
      expect(AppConfig.fromMap(noBucket).isFirebaseConfigured, isTrue);
    });

    test('one missing value → not configured and named', () {
      final m = Map.of(_full)..['FIREBASE_PROJECT_ID'] = '  ';
      final c = AppConfig.fromMap(m);
      expect(c.isFirebaseConfigured, isFalse);
      expect(c.missingFirebaseKeys, ['FIREBASE_PROJECT_ID']);
    });

    test('Google sign-in needs the server client id', () {
      final m = Map.of(_full)..remove('GOOGLE_SERVER_CLIENT_ID');
      final c = AppConfig.fromMap(m);
      expect(c.isFirebaseConfigured, isTrue);
      expect(c.isGoogleSignInConfigured, isFalse);
    });

    test('values are trimmed and product ids overridable', () {
      final c = AppConfig.fromMap(const {
        'PLAY_SUBSCRIPTION_ID': ' plus_test ',
        'PLAY_BASE_PLAN_ID': 'yearly',
        'FUNCTIONS_REGION': 'europe-west1',
      });
      expect(c.playSubscriptionId, 'plus_test');
      expect(c.playBasePlanId, 'yearly');
      expect(c.functionsRegion, 'europe-west1');
    });

    test('legal URLs must be http(s) with a host', () {
      expect(AppConfig.fromMap(const {'PRIVACY_URL': 'https://daylight.app/privacy'}).hasPrivacyUrl, isTrue);
      expect(AppConfig.fromMap(const {'PRIVACY_URL': 'daylight.app/privacy'}).hasPrivacyUrl, isFalse);
      expect(AppConfig.fromMap(const {'TERMS_URL': 'javascript:alert(1)'}).hasTermsUrl, isFalse);
    });

    test('toString never leaks values', () {
      final s = AppConfig.fromMap(_full).toString();
      expect(s, isNot(contains('key')));
      expect(s, isNot(contains('daylight-test')));
    });
  });

  group('FirebaseBootstrap', () {
    test('missing config → unavailable without touching Firebase', () async {
      var called = false;
      final status = await DefaultFirebaseBootstrap(AppConfig.fromMap(const {}), initializeApp: (_) async {
        called = true;
        throw StateError('should not be called');
      }).initialize();
      expect(called, isFalse);
      expect(status.isConfigured, isFalse);
      expect(status.reason, DefaultFirebaseBootstrap.notConfiguredReason);
    });

    test('options are built from dart-defines', () {
      final o = DefaultFirebaseBootstrap.optionsFor(AppConfig.fromMap(_full))!;
      expect(o.projectId, 'daylight-test');
      expect(o.appId, '1:123:android:abc');
      expect(o.messagingSenderId, '123');
      expect(o.storageBucket, 'daylight-test.firebasestorage.app');
    });

    test('initialisation failure → unavailable (app keeps running)', () async {
      final status = await DefaultFirebaseBootstrap(AppConfig.fromMap(_full), initializeApp: (_) async {
        throw Exception('boom');
      }).initialize();
      expect(status, const CloudStatus.unavailable(DefaultFirebaseBootstrap.failedReason));
    });
  });
}
