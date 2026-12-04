import 'dart:async';

import 'package:daylight/core/services/service_providers.dart';
import 'package:daylight/core/utilities/validation.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Which form the auth screen shows.
enum AuthMode { signIn, register, reset }

/// The action currently running (drives per-button loading states).
enum AuthAction { email, google, reset, resolveConflict }

/// Outcome of a sign-in attempt.
enum AuthResult {
  /// Signed in and this device's data is linked to the account.
  success,

  /// Signed in, but this device holds another account's data: the user must
  /// choose what to do (see [AuthController.useAccountData] and
  /// [AuthController.keepDeviceData]).
  conflict,

  /// The user cancelled (e.g. closed the Google prompt). No message.
  cancelled,

  /// Failed; [AuthFlowState.error] holds a friendly message.
  failed,
}

class AuthFlowState {
  const AuthFlowState({this.busy, this.error, this.resetSentTo});

  final AuthAction? busy;
  final String? error;

  /// Email a reset link was sent to (shows the confirmation).
  final String? resetSentTo;

  bool get isBusy => busy != null;
}

/// Friendly client-side validation for the auth forms.
abstract final class AuthValidators {
  static final RegExp _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$');
  static const int minPasswordLength = 8;

  static String? email(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Please enter your email address.';
    if (!_email.hasMatch(v)) return 'That email address doesn\'t look right.';
    return null;
  }

  static String? password(String? value, {required bool registering}) {
    final v = value ?? '';
    if (v.isEmpty) return registering ? 'Please choose a password.' : 'Please enter your password.';
    if (registering && v.length < minPasswordLength) {
      return 'Use at least $minPasswordLength characters.';
    }
    return null;
  }

  static String? confirmPassword(String? value, String password) {
    if ((value ?? '').isEmpty) return 'Please repeat your password.';
    if (value != password) return 'The passwords don\'t match.';
    return null;
  }

  static String? displayName(String? value) {
    if ((value?.trim().length ?? 0) > TextLimits.displayName) {
      return 'Please keep your name under ${TextLimits.displayName} characters.';
    }
    return null;
  }
}

final authControllerProvider = NotifierProvider.autoDispose<AuthController, AuthFlowState>(AuthController.new);

/// Runs sign-in / registration / password reset and waits for the
/// [accountLinkCoordinatorProvider] to link this device's data.
class AuthController extends Notifier<AuthFlowState> {
  /// How long to wait for the data-link step after signing in.
  static Duration linkTimeout = const Duration(seconds: 10);

  static const String linkFailedMessage =
      'We couldn\'t connect this device\'s data to your account, so you\'re still using Daylight '
      'without an account. Please try again.';

  AuthService get _auth => ref.read(authServiceProvider);

  @override
  AuthFlowState build() {
    // Keep the coordinator alive so a sign-in is linked even when the app
    // shell did not start it (e.g. tests).
    ref.listen(accountLinkCoordinatorProvider, (_, _) {});
    return const AuthFlowState();
  }

  /// The current error message, if any.
  String? get lastError => state.error;

  void clearMessages() {
    if (state.error != null || state.resetSentTo != null) state = AuthFlowState(busy: state.busy);
  }

  Future<AuthResult> signIn(String email, String password) =>
      _signIn(AuthAction.email, () => _auth.signInWithEmail(email.trim(), password));

  Future<AuthResult> register(String email, String password, {String? displayName}) {
    final name = displayName?.trim();
    return _signIn(
      AuthAction.email,
      () => _auth.registerWithEmail(email.trim(), password, displayName: (name?.isEmpty ?? true) ? null : name),
    );
  }

  Future<AuthResult> signInWithGoogle() => _signIn(AuthAction.google, _auth.signInWithGoogle);

  /// Sends a reset link; returns whether it was sent.
  Future<bool> sendPasswordReset(String email) async {
    if (state.isBusy) return false;
    final address = email.trim();
    state = const AuthFlowState(busy: AuthAction.reset);
    try {
      await _auth.sendPasswordReset(address);
      state = AuthFlowState(resetSentTo: address);
      return true;
    } catch (e) {
      state = AuthFlowState(error: mapAuthError(e).userMessage);
      return false;
    }
  }

  Future<AuthResult> _signIn(AuthAction action, Future<AuthUser> Function() body) async {
    if (state.isBusy) return AuthResult.failed;
    state = AuthFlowState(busy: action);
    // Forget any earlier outcome so we wait for this sign-in's result.
    ref.read(accountLinkCoordinatorProvider.notifier).acknowledge();
    final AuthUser user;
    try {
      user = await body();
    } catch (e) {
      final error = mapAuthError(e);
      if (error.isCancelled) {
        state = const AuthFlowState();
        return AuthResult.cancelled;
      }
      state = AuthFlowState(error: error.userMessage);
      return AuthResult.failed;
    }
    final outcome = await _awaitLinkOutcome();
    if (outcome == null) {
      // Linking failed or never finished: don't leave the user signed in
      // with this device's data in an unknown state.
      AppLogger.warning('Account linking did not complete; signing out again.');
      try {
        await _auth.signOut();
      } catch (e, st) {
        AppLogger.warning('Sign-out after a failed link failed.', e, st);
      }
      state = const AuthFlowState(error: linkFailedMessage);
      return AuthResult.failed;
    }
    if (outcome == AccountLinkOutcome.belongsToAnotherAccount) {
      state = const AuthFlowState();
      return AuthResult.conflict;
    }
    try {
      // Record the account on the profile (the link service only re-keys
      // rows). Skipped when nothing changed so an already-linked profile
      // isn't marked newer than the account's cloud copy.
      final profiles = ref.read(profileRepositoryProvider);
      final profile = await profiles.get();
      if (profile.remoteUid != user.uid || (user.email != null && profile.email != user.email)) {
        await profiles.linkAccount(uid: user.uid, email: user.email, displayName: user.displayName);
      }
    } catch (e, st) {
      AppLogger.warning('Saving account details on the profile failed.', e, st);
    }
    ref.read(accountLinkCoordinatorProvider.notifier).acknowledge();
    state = const AuthFlowState();
    return AuthResult.success;
  }

  Future<AccountLinkOutcome?> _awaitLinkOutcome() async {
    final current = ref.read(accountLinkCoordinatorProvider);
    if (current != null) return current;
    final completer = Completer<AccountLinkOutcome?>();
    final sub = ref.listen<AccountLinkOutcome?>(accountLinkCoordinatorProvider, (_, next) {
      if (next != null && !completer.isCompleted) completer.complete(next);
    });
    try {
      return await completer.future.timeout(linkTimeout, onTimeout: () => null);
    } finally {
      sub.close();
    }
  }

  /// Conflict resolution: replace this device's data with the account's.
  Future<bool> useAccountData() async {
    state = const AuthFlowState(busy: AuthAction.resolveConflict);
    try {
      await ref.read(accountLinkCoordinatorProvider.notifier).replaceLocalData();
      ref.read(accountLinkCoordinatorProvider.notifier).acknowledge();
      state = const AuthFlowState();
      return true;
    } catch (e, st) {
      AppLogger.error('Replacing local data failed.', e, st);
      state = const AuthFlowState(error: 'We couldn\'t switch this device to your account. Please try again.');
      return false;
    }
  }

  /// Conflict resolution: sign out again and leave this device's data as is.
  Future<void> keepDeviceData() async {
    state = const AuthFlowState(busy: AuthAction.resolveConflict);
    try {
      await _auth.signOut();
    } catch (e, st) {
      AppLogger.warning('Sign-out after account conflict failed.', e, st);
    }
    ref.read(accountLinkCoordinatorProvider.notifier).acknowledge();
    state = const AuthFlowState();
  }
}
