import 'dart:async';

import 'package:firebase_core/firebase_core.dart';

import '../../app/configuration/app_config.dart';
import 'app_logger.dart';

/// Whether cloud features (auth, sync, verified billing) can be used.
sealed class CloudStatus {
  const CloudStatus();

  const factory CloudStatus.configured() = CloudConfigured;
  const factory CloudStatus.unavailable(String reason) = CloudUnavailable;

  bool get isConfigured => this is CloudConfigured;

  /// User-facing explanation when unavailable, null when configured.
  String? get reason => switch (this) {
        CloudConfigured() => null,
        CloudUnavailable(:final reason) => reason,
      };
}

final class CloudConfigured extends CloudStatus {
  const CloudConfigured();
  @override
  bool operator ==(Object other) => other is CloudConfigured;
  @override
  int get hashCode => (CloudConfigured).hashCode;
  @override
  String toString() => 'CloudStatus.configured';
}

final class CloudUnavailable extends CloudStatus {
  const CloudUnavailable(this.reason);
  @override
  final String reason;
  @override
  bool operator ==(Object other) => other is CloudUnavailable && other.reason == reason;
  @override
  int get hashCode => Object.hash(CloudUnavailable, reason);
  @override
  String toString() => 'CloudStatus.unavailable($reason)';
}

/// Initialises Firebase from [AppConfig] (no google-services.json needed).
abstract interface class FirebaseBootstrap {
  Future<CloudStatus> initialize();
}

class DefaultFirebaseBootstrap implements FirebaseBootstrap {
  DefaultFirebaseBootstrap(this._config, {Future<FirebaseApp> Function(FirebaseOptions options)? initializeApp})
      : _initializeApp = initializeApp ?? ((o) => Firebase.initializeApp(options: o));

  final AppConfig _config;
  final Future<FirebaseApp> Function(FirebaseOptions options) _initializeApp;

  static const String notConfiguredReason =
      'Cloud features are not set up in this build. Your data stays on this device.';
  static const String failedReason = 'Cloud services could not be started. Your data stays on this device.';

  /// Options built from dart-defines, or null when incomplete.
  static FirebaseOptions? optionsFor(AppConfig config) {
    if (!config.isFirebaseConfigured) return null;
    return FirebaseOptions(
      apiKey: config.firebaseApiKey,
      appId: config.firebaseAppId,
      messagingSenderId: config.firebaseMessagingSenderId,
      projectId: config.firebaseProjectId,
      storageBucket: config.firebaseStorageBucket.isEmpty ? null : config.firebaseStorageBucket,
    );
  }

  @override
  Future<CloudStatus> initialize() async {
    final options = optionsFor(_config);
    if (options == null) {
      AppLogger.info('Firebase not configured (missing ${_config.missingFirebaseKeys.join(', ')}); local-only mode.');
      return const CloudStatus.unavailable(notConfiguredReason);
    }
    try {
      await _initializeApp(options).timeout(const Duration(seconds: 15));
      return const CloudStatus.configured();
    } catch (e, st) {
      AppLogger.warning('Firebase initialisation failed; continuing local-only.', e, st);
      return const CloudStatus.unavailable(failedReason);
    }
  }
}
