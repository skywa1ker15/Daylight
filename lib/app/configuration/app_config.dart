/// Build-time configuration supplied with `--dart-define` (ARCHITECTURE §10).
///
/// Nothing here is a secret: Firebase client options identify the project and
/// are protected by Firestore rules / App Check, not by obscurity. Server
/// credentials (service accounts, Play Developer API) never reach the client.
///
/// Example:
/// ```
/// flutter run \
///   --dart-define=FIREBASE_API_KEY=... \
///   --dart-define=FIREBASE_APP_ID=1:123:android:abc \
///   --dart-define=FIREBASE_MESSAGING_SENDER_ID=123 \
///   --dart-define=FIREBASE_PROJECT_ID=daylight-prod \
///   --dart-define=FIREBASE_STORAGE_BUCKET=daylight-prod.firebasestorage.app \
///   --dart-define=GOOGLE_SERVER_CLIENT_ID=123-xyz.apps.googleusercontent.com
/// ```
/// or `--dart-define-from-file=config/daylight.json`.
class AppConfig {
  const AppConfig({
    this.firebaseApiKey = '',
    this.firebaseAppId = '',
    this.firebaseMessagingSenderId = '',
    this.firebaseProjectId = '',
    this.firebaseStorageBucket = '',
    this.googleServerClientId = '',
    this.playSubscriptionId = defaultPlaySubscriptionId,
    this.playBasePlanId = defaultPlayBasePlanId,
    this.functionsRegion = defaultFunctionsRegion,
    this.privacyUrl = '',
    this.termsUrl = '',
  });

  /// Reads the compile-time environment. `String.fromEnvironment` must be
  /// called with constant keys, so every key is listed explicitly.
  factory AppConfig.fromEnvironment() => AppConfig.fromMap(const {
        'FIREBASE_API_KEY': String.fromEnvironment('FIREBASE_API_KEY'),
        'FIREBASE_APP_ID': String.fromEnvironment('FIREBASE_APP_ID'),
        'FIREBASE_MESSAGING_SENDER_ID': String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID'),
        'FIREBASE_PROJECT_ID': String.fromEnvironment('FIREBASE_PROJECT_ID'),
        'FIREBASE_STORAGE_BUCKET': String.fromEnvironment('FIREBASE_STORAGE_BUCKET'),
        'GOOGLE_SERVER_CLIENT_ID': String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID'),
        'PLAY_SUBSCRIPTION_ID': String.fromEnvironment('PLAY_SUBSCRIPTION_ID'),
        'PLAY_BASE_PLAN_ID': String.fromEnvironment('PLAY_BASE_PLAN_ID'),
        'FUNCTIONS_REGION': String.fromEnvironment('FUNCTIONS_REGION'),
        'PRIVACY_URL': String.fromEnvironment('PRIVACY_URL'),
        'TERMS_URL': String.fromEnvironment('TERMS_URL'),
      });

  /// Parses a key/value map (used by [AppConfig.fromEnvironment] and tests).
  /// Values are trimmed; blank values fall back to defaults.
  factory AppConfig.fromMap(Map<String, String?> env) {
    String read(String key, [String fallback = '']) {
      final v = env[key]?.trim();
      return (v == null || v.isEmpty) ? fallback : v;
    }

    return AppConfig(
      firebaseApiKey: read('FIREBASE_API_KEY'),
      firebaseAppId: read('FIREBASE_APP_ID'),
      firebaseMessagingSenderId: read('FIREBASE_MESSAGING_SENDER_ID'),
      firebaseProjectId: read('FIREBASE_PROJECT_ID'),
      firebaseStorageBucket: read('FIREBASE_STORAGE_BUCKET'),
      googleServerClientId: read('GOOGLE_SERVER_CLIENT_ID'),
      playSubscriptionId: read('PLAY_SUBSCRIPTION_ID', defaultPlaySubscriptionId),
      playBasePlanId: read('PLAY_BASE_PLAN_ID', defaultPlayBasePlanId),
      functionsRegion: read('FUNCTIONS_REGION', defaultFunctionsRegion),
      privacyUrl: read('PRIVACY_URL'),
      termsUrl: read('TERMS_URL'),
    );
  }

  static const String defaultPlaySubscriptionId = 'daylight_plus';
  static const String defaultPlayBasePlanId = 'monthly';
  static const String defaultFunctionsRegion = 'us-central1';

  /// Android package name registered in Firebase and Play Console.
  static const String androidPackageName = 'app.daylight.daylight';

  final String firebaseApiKey;
  final String firebaseAppId;
  final String firebaseMessagingSenderId;
  final String firebaseProjectId;
  final String firebaseStorageBucket;

  /// OAuth *Web* client id of the Firebase project, required by Credential
  /// Manager to mint an ID token Firebase Auth accepts.
  final String googleServerClientId;
  final String playSubscriptionId;
  final String playBasePlanId;

  /// Region of the callable Cloud Functions (must match `functions/`).
  final String functionsRegion;
  final String privacyUrl;
  final String termsUrl;

  /// Names of the required Firebase values that are missing.
  List<String> get missingFirebaseKeys => [
        if (firebaseApiKey.isEmpty) 'FIREBASE_API_KEY',
        if (firebaseAppId.isEmpty) 'FIREBASE_APP_ID',
        if (firebaseMessagingSenderId.isEmpty) 'FIREBASE_MESSAGING_SENDER_ID',
        if (firebaseProjectId.isEmpty) 'FIREBASE_PROJECT_ID',
      ];

  /// True when every value needed to initialise Firebase is present.
  /// (The storage bucket is optional: the app stores no files in Storage.)
  bool get isFirebaseConfigured => missingFirebaseKeys.isEmpty;

  /// Google sign-in additionally needs the web server client id.
  bool get isGoogleSignInConfigured => isFirebaseConfigured && googleServerClientId.isNotEmpty;

  bool get hasPrivacyUrl => _isHttpUrl(privacyUrl);
  bool get hasTermsUrl => _isHttpUrl(termsUrl);

  static bool _isHttpUrl(String value) {
    final uri = Uri.tryParse(value);
    return uri != null && (uri.scheme == 'https' || uri.scheme == 'http') && uri.host.isNotEmpty;
  }

  /// Safe summary for diagnostics: reports presence, never values.
  @override
  String toString() => 'AppConfig(firebase: ${isFirebaseConfigured ? 'configured' : 'missing $missingFirebaseKeys'}, '
      'googleSignIn: $isGoogleSignInConfigured, product: $playSubscriptionId/$playBasePlanId)';
}
