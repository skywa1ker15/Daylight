import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../shared/providers.dart';
import 'routes.dart';

export 'routes.dart' show OnboardingGate, Routes, buildRouter, onboardingRedirect;

/// Maps the profile stream state to the router's onboarding gate.
///
/// While loading, the previous gate is kept (initially `unknown`, which
/// shows the launch screen). If the profile cannot be read the user is let
/// into the app (screens surface their own errors) rather than trapped on
/// the launch screen or pushed back through onboarding.
OnboardingGate gateForProfile(AsyncValue<UserProfile> profile, OnboardingGate previous) {
  final value = profile.value;
  if (value != null) {
    return value.onboardingCompleted ? OnboardingGate.completed : OnboardingGate.required;
  }
  if (profile.hasError) {
    return previous == OnboardingGate.unknown ? OnboardingGate.completed : previous;
  }
  return previous;
}

/// The app's single [GoRouter]. Re-evaluates redirects whenever
/// `profileProvider` changes (e.g. the moment onboarding completes).
final routerProvider = Provider<GoRouter>((ref) {
  final gate = ValueNotifier<OnboardingGate>(OnboardingGate.unknown);
  ref.listen<AsyncValue<UserProfile>>(
    profileProvider,
    (_, next) => gate.value = gateForProfile(next, gate.value),
    fireImmediately: true,
  );
  final router = buildRouter(gate: gate);
  ref.onDispose(() {
    router.dispose();
    gate.dispose();
  });
  return router;
});
