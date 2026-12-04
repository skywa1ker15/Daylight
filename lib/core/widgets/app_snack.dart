import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_text.dart';
import '../../app/theme/daylight_theme.dart';
import '../../app/theme/tokens.dart';
import '../utilities/haptics.dart';

enum AppSnackKind { info, success, error }

/// Floating, softly rounded snack messages (styled by the theme).
abstract final class AppSnack {
  static void show(
    BuildContext context,
    String message, {
    AppSnackKind kind = AppSnackKind.info,
    String? actionLabel,
    VoidCallback? onAction,
    Duration duration = const Duration(seconds: 3),
  }) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    final dl = context.dl;
    final (IconData icon, Color color) = switch (kind) {
      AppSnackKind.info => (Icons.info_rounded, dl.accentSecondary),
      AppSnackKind.success => (Icons.check_circle_rounded, dl.success),
      AppSnackKind.error => (Icons.error_rounded, dl.danger),
    };
    if (kind == AppSnackKind.error) Haptics.warning();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: duration,
          content: Row(
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(width: Space.md),
              Expanded(
                child: Text(
                  message,
                  style: AppText.bodyStrong.copyWith(color: const Color(0xFFF5F5F7), fontSize: 14),
                ),
              ),
            ],
          ),
          action: actionLabel == null || onAction == null
              ? null
              : SnackBarAction(label: actionLabel, onPressed: onAction),
        ),
      );
  }

  static void success(BuildContext context, String message) =>
      show(context, message, kind: AppSnackKind.success);

  static void error(BuildContext context, String message) =>
      show(context, message, kind: AppSnackKind.error);
}
