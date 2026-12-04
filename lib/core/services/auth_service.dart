import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter/services.dart' show PlatformException;
import 'package:google_sign_in/google_sign_in.dart';

import 'app_logger.dart';

/// The signed-in account (a thin, Firebase-independent view).
class AuthUser {
  const AuthUser({
    required this.uid,
    this.email,
    this.displayName,
    this.providerIds = const [],
    this.emailVerified = false,
  });

  final String uid;
  final String? email;
  final String? displayName;

  /// e.g. `password`, `google.com`.
  final List<String> providerIds;
  final bool emailVerified;

  bool get usesPassword => providerIds.contains('password');
  bool get usesGoogle => providerIds.contains('google.com');

  @override
  bool operator ==(Object other) =>
      other is AuthUser &&
      other.uid == uid &&
      other.email == email &&
      other.displayName == displayName &&
      other.emailVerified == emailVerified &&
      _listEq(other.providerIds, providerIds);

  @override
  int get hashCode => Object.hash(uid, email, displayName, emailVerified, Object.hashAll(providerIds));

  @override
  String toString() => 'AuthUser(providers: $providerIds)';

  static bool _listEq(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// Authentication failure with a message that is safe to show.
class AuthException implements Exception {
  const AuthException(this.code, this.userMessage);

  /// Stable code (Firebase code or one of the `AuthErrorCodes`).
  final String code;
  final String userMessage;

  bool get isCancelled => code == AuthErrorCodes.cancelled;
  bool get requiresRecentLogin => code == AuthErrorCodes.requiresRecentLogin;

  @override
  String toString() => 'AuthException($code)';
}

abstract final class AuthErrorCodes {
  static const String unavailable = 'unavailable';
  static const String googleUnavailable = 'google-unavailable';
  static const String cancelled = 'cancelled';
  static const String requiresRecentLogin = 'requires-recent-login';
  static const String noUser = 'no-current-user';
  static const String unknown = 'unknown';
}

/// Maps Firebase / Google sign-in errors to friendly [AuthException]s.
AuthException mapAuthError(Object error) {
  if (error is AuthException) return error;
  if (error is fb.FirebaseAuthException) {
    final code = error.code;
    final message = switch (code) {
      'invalid-email' => 'That email address doesn\'t look right.',
      'user-disabled' => 'This account has been disabled.',
      'user-not-found' || 'wrong-password' || 'invalid-credential' || 'INVALID_LOGIN_CREDENTIALS' =>
        'Email or password is incorrect.',
      'email-already-in-use' => 'An account already exists for that email. Try signing in instead.',
      'weak-password' => 'Choose a stronger password (at least 8 characters).',
      'operation-not-allowed' => 'This sign-in method isn\'t enabled for Daylight yet.',
      'too-many-requests' => 'Too many attempts. Please wait a moment and try again.',
      'network-request-failed' => 'You appear to be offline. Check your connection and try again.',
      'requires-recent-login' => 'For your security, please sign in again to continue.',
      'account-exists-with-different-credential' =>
        'An account already exists with this email using a different sign-in method.',
      'credential-already-in-use' => 'This sign-in is already linked to another account.',
      'user-mismatch' => 'Please sign in with the same account you\'re deleting.',
      'missing-email' => 'Please enter your email address.',
      'missing-password' => 'Please enter your password.',
      'expired-action-code' || 'invalid-action-code' => 'That link has expired. Please request a new one.',
      _ => 'Something went wrong signing in. Please try again.',
    };
    return AuthException(code == 'INVALID_LOGIN_CREDENTIALS' ? 'invalid-credential' : code, message);
  }
  if (error is GoogleSignInException) {
    return switch (error.code) {
      GoogleSignInExceptionCode.canceled =>
        const AuthException(AuthErrorCodes.cancelled, 'Google sign-in was cancelled.'),
      GoogleSignInExceptionCode.interrupted =>
        const AuthException(AuthErrorCodes.cancelled, 'Google sign-in was interrupted. Please try again.'),
      GoogleSignInExceptionCode.clientConfigurationError ||
      GoogleSignInExceptionCode.providerConfigurationError =>
        const AuthException(AuthErrorCodes.googleUnavailable, 'Google sign-in isn\'t configured for this build.'),
      GoogleSignInExceptionCode.uiUnavailable =>
        const AuthException(AuthErrorCodes.unknown, 'Google sign-in couldn\'t be shown. Please try again.'),
      _ => const AuthException(AuthErrorCodes.unknown, 'Google sign-in failed. Please try again.'),
    };
  }
  if (error is PlatformException && error.code == 'network_error') {
    return const AuthException('network-request-failed', 'You appear to be offline. Check your connection and try again.');
  }
  if (error is TimeoutException) {
    return const AuthException('network-request-failed', 'This is taking too long. Check your connection and try again.');
  }
  return const AuthException(AuthErrorCodes.unknown, 'Something went wrong. Please try again.');
}

/// Account authentication (ARCHITECTURE §10).
abstract interface class AuthService {
  /// False when Firebase is not configured for this build.
  bool get isAvailable;

  /// Google sign-in additionally needs `GOOGLE_SERVER_CLIENT_ID`.
  bool get isGoogleSignInAvailable;

  /// Current user first, then every change. Emits null for guests.
  Stream<AuthUser?> get authState;
  AuthUser? get currentUser;

  Future<AuthUser> signInWithEmail(String email, String password);
  Future<AuthUser> registerWithEmail(String email, String password, {String? displayName});
  Future<void> sendPasswordReset(String email);
  Future<AuthUser> signInWithGoogle();
  Future<void> signOut();

  /// Deletes the Firebase account. If Firebase requires a recent login,
  /// re-authenticates with [password] (email accounts) or an interactive
  /// Google prompt (Google accounts) and retries once; otherwise throws an
  /// [AuthException] with code `requires-recent-login`.
  Future<void> deleteAccount({String? password});
}

/// Used when Firebase is not configured: honest, never pretends to sign in.
class UnavailableAuthService implements AuthService {
  const UnavailableAuthService([this.reason = 'Accounts aren\'t available in this build. Daylight works fully on this device.']);

  final String reason;

  AuthException get _error => AuthException(AuthErrorCodes.unavailable, reason);

  @override
  bool get isAvailable => false;
  @override
  bool get isGoogleSignInAvailable => false;
  @override
  Stream<AuthUser?> get authState => Stream<AuthUser?>.value(null);
  @override
  AuthUser? get currentUser => null;
  @override
  Future<AuthUser> signInWithEmail(String email, String password) => Future.error(_error);
  @override
  Future<AuthUser> registerWithEmail(String email, String password, {String? displayName}) => Future.error(_error);
  @override
  Future<void> sendPasswordReset(String email) => Future.error(_error);
  @override
  Future<AuthUser> signInWithGoogle() => Future.error(_error);
  @override
  Future<void> signOut() async {}
  @override
  Future<void> deleteAccount({String? password}) => Future.error(_error);
}

/// Firebase Auth implementation (email/password + Google via Credential Manager).
class FirebaseAuthService implements AuthService {
  FirebaseAuthService({
    fb.FirebaseAuth? auth,
    GoogleSignIn? googleSignIn,
    String googleServerClientId = '',
  })  : _auth = auth ?? fb.FirebaseAuth.instance,
        _google = googleSignIn ?? GoogleSignIn.instance,
        _serverClientId = googleServerClientId;

  final fb.FirebaseAuth _auth;
  final GoogleSignIn _google;
  final String _serverClientId;
  Future<void>? _googleInit;

  static const Duration _timeout = Duration(seconds: 30);

  static AuthUser? toAuthUser(fb.User? u) => u == null
      ? null
      : AuthUser(
          uid: u.uid,
          email: u.email,
          displayName: u.displayName,
          emailVerified: u.emailVerified,
          providerIds: [for (final p in u.providerData) p.providerId],
        );

  @override
  bool get isAvailable => true;

  @override
  bool get isGoogleSignInAvailable => _serverClientId.isNotEmpty;

  @override
  Stream<AuthUser?> get authState => _auth.userChanges().map(toAuthUser);

  @override
  AuthUser? get currentUser => toAuthUser(_auth.currentUser);

  Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body().timeout(_timeout);
    } catch (e, st) {
      final mapped = mapAuthError(e);
      if (!mapped.isCancelled) AppLogger.warning('Auth operation failed (${mapped.code}).', null, st);
      throw mapped;
    }
  }

  static String _normalizeEmail(String email) => email.trim();

  @override
  Future<AuthUser> signInWithEmail(String email, String password) => _guard(() async {
        final cred = await _auth.signInWithEmailAndPassword(email: _normalizeEmail(email), password: password);
        return toAuthUser(cred.user)!;
      });

  @override
  Future<AuthUser> registerWithEmail(String email, String password, {String? displayName}) => _guard(() async {
        final cred = await _auth.createUserWithEmailAndPassword(email: _normalizeEmail(email), password: password);
        final user = cred.user!;
        final name = displayName?.trim();
        if (name != null && name.isNotEmpty) {
          await user.updateDisplayName(name);
          await user.reload();
        }
        return toAuthUser(_auth.currentUser ?? user)!;
      });

  @override
  Future<void> sendPasswordReset(String email) =>
      _guard(() => _auth.sendPasswordResetEmail(email: _normalizeEmail(email)));

  Future<void> _ensureGoogle() {
    if (!isGoogleSignInAvailable) {
      return Future.error(
          const AuthException(AuthErrorCodes.googleUnavailable, 'Google sign-in isn\'t configured for this build.'));
    }
    return _googleInit ??= _google.initialize(serverClientId: _serverClientId).catchError((Object e) {
      _googleInit = null;
      throw e;
    });
  }

  Future<fb.AuthCredential> _googleCredential() async {
    await _ensureGoogle();
    if (!_google.supportsAuthenticate()) {
      throw const AuthException(AuthErrorCodes.googleUnavailable, 'Google sign-in isn\'t supported on this device.');
    }
    final account = await _google.authenticate();
    final idToken = account.authentication.idToken;
    if (idToken == null) {
      throw const AuthException(AuthErrorCodes.googleUnavailable, 'Google didn\'t return a sign-in token.');
    }
    return fb.GoogleAuthProvider.credential(idToken: idToken);
  }

  @override
  Future<AuthUser> signInWithGoogle() async {
    // Interactive: no overall timeout while the account picker is open.
    try {
      final credential = await _googleCredential();
      final result = await _auth.signInWithCredential(credential).timeout(_timeout);
      return toAuthUser(result.user)!;
    } catch (e, st) {
      final mapped = mapAuthError(e);
      if (!mapped.isCancelled) AppLogger.warning('Google sign-in failed (${mapped.code}).', null, st);
      throw mapped;
    }
  }

  @override
  Future<void> signOut() async {
    try {
      if (_googleInit != null) await _google.signOut();
    } catch (e) {
      AppLogger.debug('Google sign-out ignored: $e');
    }
    await _guard(_auth.signOut);
  }

  @override
  Future<void> deleteAccount({String? password}) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const AuthException(AuthErrorCodes.noUser, 'You\'re not signed in.');
    }
    try {
      await user.delete().timeout(_timeout);
    } on fb.FirebaseAuthException catch (e) {
      if (e.code != AuthErrorCodes.requiresRecentLogin) throw mapAuthError(e);
      await _reauthenticate(user, password);
      await _guard(user.delete);
    } catch (e) {
      throw mapAuthError(e);
    }
    try {
      if (_googleInit != null) await _google.signOut();
    } catch (_) {}
  }

  Future<void> _reauthenticate(fb.User user, String? password) async {
    final providers = [for (final p in user.providerData) p.providerId];
    if (providers.contains('password') && password != null && password.isNotEmpty && user.email != null) {
      await _guard(() => user.reauthenticateWithCredential(
            fb.EmailAuthProvider.credential(email: user.email!, password: password),
          ));
      return;
    }
    if (providers.contains('google.com') && isGoogleSignInAvailable) {
      try {
        await user.reauthenticateWithCredential(await _googleCredential()).timeout(_timeout);
      } catch (e) {
        throw mapAuthError(e);
      }
      return;
    }
    throw mapAuthError(fb.FirebaseAuthException(code: AuthErrorCodes.requiresRecentLogin));
  }
}
