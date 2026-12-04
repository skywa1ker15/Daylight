import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:daylight/core/services/service_providers.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// Installed app version (from the platform package info).
class AppVersion {
  const AppVersion({required this.version, required this.buildNumber});

  final String version;
  final String buildNumber;

  /// `1.0.0 (12)`; the build number is omitted when empty.
  String get label => buildNumber.isEmpty ? version : '$version ($buildNumber)';
}

/// The running app's version. Override in tests.
final appVersionProvider = FutureProvider<AppVersion>((ref) async {
  final info = await PackageInfo.fromPlatform();
  return AppVersion(version: info.version, buildNumber: info.buildNumber);
});

/// Theme choice as stored in preferences (live).
final themePreferenceProvider =
    StreamProvider<ThemePreference>((ref) => ref.watch(preferencesRepositoryProvider).watchThemeMode());

/// Last successful cloud sync on this device, or null.
final lastSyncAtProvider =
    StreamProvider<DateTime?>((ref) => ref.watch(preferencesRepositoryProvider).watchLastSyncAt());

/// Account deletion could not complete; [userMessage] is safe to show.
class AccountDeletionException implements Exception {
  const AccountDeletionException(this.userMessage);
  final String userMessage;

  @override
  String toString() => 'AccountDeletionException';
}

/// Deletes the signed-in user's cloud data (Firestore) on the server.
abstract interface class CloudDataEraser {
  /// False when this build has no cloud backend (nothing is stored remotely).
  bool get isAvailable;

  /// Deletes every synced document of the signed-in user. Throws
  /// [AccountDeletionException] with a friendly message on failure.
  Future<void> eraseMyCloudData();
}

/// No cloud backend: there is never remote data to delete.
class NoCloudDataEraser implements CloudDataEraser {
  const NoCloudDataEraser();

  @override
  bool get isAvailable => false;

  @override
  Future<void> eraseMyCloudData() async {}
}

/// Calls the `deleteMyData` callable Cloud Function (requires sign-in).
class FunctionsCloudDataEraser implements CloudDataEraser {
  FunctionsCloudDataEraser({required String region, FirebaseFunctions? functions})
      : _functions = functions ?? FirebaseFunctions.instanceFor(region: region);

  final FirebaseFunctions _functions;

  @override
  bool get isAvailable => true;

  @override
  Future<void> eraseMyCloudData() async {
    try {
      final callable = _functions.httpsCallable(
        'deleteMyData',
        options: HttpsCallableOptions(timeout: const Duration(seconds: 120)),
      );
      await callable.call<Object?>();
    } on FirebaseFunctionsException catch (e) {
      throw AccountDeletionException(switch (e.code) {
        'unauthenticated' => 'Please sign in again, then try deleting your account.',
        'unavailable' || 'deadline-exceeded' =>
          'We couldn\'t reach Daylight\'s servers. Check your connection and try again.',
        _ => 'We couldn\'t delete your cloud data. Nothing was deleted — please try again.',
      });
    } on TimeoutException {
      throw const AccountDeletionException('This is taking too long. Check your connection and try again.');
    } catch (e, st) {
      AppLogger.warning('Cloud data deletion failed.', e, st);
      throw const AccountDeletionException(
          'We couldn\'t delete your cloud data. Nothing was deleted — please try again.');
    }
  }
}

/// Server-side cloud data deletion (no-op backend when Firebase is absent).
final cloudDataEraserProvider = Provider<CloudDataEraser>((ref) {
  if (!ref.watch(cloudStatusProvider).isConfigured) return const NoCloudDataEraser();
  return FunctionsCloudDataEraser(region: ref.watch(appConfigProvider).functionsRegion);
});
