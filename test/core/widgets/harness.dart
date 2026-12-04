import 'package:daylight/app/theme/theme.dart';
import 'package:daylight/core/utilities/haptics.dart';
import 'package:material_ui/material_ui.dart';

/// Wraps [child] in a themed MaterialApp for component tests.
Widget harness(
  Widget child, {
  ThemeMode mode = ThemeMode.light,
  bool reduceMotion = false,
  String accent = 'amber',
}) {
  Haptics.enabled = false;
  return MaterialApp(
    theme: AppTheme.light(accent),
    darkTheme: AppTheme.dark(accent),
    themeMode: mode,
    builder: (context, inner) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
      child: inner!,
    ),
    home: Scaffold(body: Center(child: child)),
  );
}
