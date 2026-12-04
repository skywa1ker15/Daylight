import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'core/services/service_providers.dart';
import 'shared/providers.dart';

/// Daylight entry point.
///
/// Startup never depends on the network or on Firebase/Play being
/// configured: without `--dart-define` Firebase values the app runs fully
/// local (guest mode, no cloud sync, subscriptions reported unavailable).
Future<void> main() async {
  runZonedGuarded<Future<void>>(() async {
    WidgetsFlutterBinding.ensureInitialized();
    _configureSystemUi();

    final config = AppConfig.fromEnvironment();
    final cloud = await DefaultFirebaseBootstrap(config).initialize();
    AppLogger.info('Startup: $config, cloud: $cloud');

    final container = ProviderContainer(
      overrides: [
        appConfigProvider.overrideWithValue(config),
        cloudStatusProvider.overrideWithValue(cloud),
        // Cloud sync only for signed-in Daylight Plus users with Firebase.
        remoteSyncGatewayProvider.overrideWith((ref) => ref.watch(cloudSyncGatewayProvider)),
      ],
    );

    // Uncaught errors → crash reporter (a no-op without consent/Firebase).
    installErrorHooks(() => container.read(crashReporterProvider));
    container.read(analyticsServiceProvider);

    // Time zone database + notification channels. Bounded so a slow plugin
    // can never block the first frame.
    try {
      await container.read(notificationServiceProvider).initialize().timeout(const Duration(seconds: 5));
    } catch (e, st) {
      AppLogger.warning('Notification setup deferred.', e, st);
    }

    // Listen to Play purchase updates from launch (purchases completed
    // while the app was closed are re-delivered and verified).
    container.read(billingServiceProvider);

    // Long-lived coordinators: reminders follow data/settings changes, and
    // guest data is linked to an account on sign-in.
    container.listen<void>(reminderSchedulerProvider, (_, _) {});
    container.listen(accountLinkCoordinatorProvider, (_, _) {});

    runApp(UncontrolledProviderScope(container: container, child: const DaylightApp()));
  }, (error, stack) {
    AppLogger.error('Uncaught zone error.', error, stack);
  });
}

void _configureSystemUi() {
  // Edge-to-edge: content draws behind transparent system bars; screens
  // pad with MediaQuery insets. Icon brightness is set per theme by the app.
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Color(0x00000000),
    systemNavigationBarColor: Color(0x00000000),
    systemNavigationBarDividerColor: Color(0x00000000),
    systemNavigationBarContrastEnforced: false,
  ));
}
