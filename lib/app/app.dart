import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../shared/providers.dart';
import 'app_frame.dart';
import 'router.dart';
import 'theme/accent_palette.dart';
import 'theme/app_theme.dart';

/// Root widget: themes (light/dark + accent from preferences), router and
/// the ambient frame around every route.
class DaylightApp extends ConsumerWidget {
  const DaylightApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider).value ?? ThemeMode.system;
    final accentKey = ref.watch(accentKeyProvider).value ?? AccentPalette.defaultKey;
    final router = ref.watch(routerProvider);

    return MaterialApp.router(
      title: 'Daylight',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(accentKey),
      darkTheme: AppTheme.dark(accentKey),
      themeMode: themeMode,
      themeAnimationDuration: const Duration(milliseconds: 350),
      themeAnimationCurve: Curves.easeOutCubic,
      routerConfig: router,
      builder: (context, child) => DaylightAppFrame(child: child ?? const SizedBox.shrink()),
    );
  }
}
