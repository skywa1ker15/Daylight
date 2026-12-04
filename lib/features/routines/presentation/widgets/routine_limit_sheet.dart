import 'package:daylight/app/routes.dart';
import 'package:daylight/core/domain/limit_policy.dart';
import 'package:daylight/core/errors/app_exception.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../application/routines_controller.dart';

/// Explains the free custom-routine limit and offers Daylight Plus (or the
/// always-free templates). [onUseTemplate] reveals the templates when the
/// caller already shows them; otherwise the Routines tab is opened.
Future<void> showRoutineLimitSheet(
  BuildContext context,
  String message, {
  bool offerTemplates = true,
  VoidCallback? onUseTemplate,
}) async {
  Haptics.warning();
  final go = await showGlassSheet<String>(
    context,
    title: 'Routine limit reached',
    builder: (sheetContext) {
      final dl = sheetContext.dl;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Align(alignment: Alignment.centerLeft, child: PremiumBadge()),
          const SizedBox(height: Space.md),
          Text(message, style: AppText.body.copyWith(color: dl.textSecondary)),
          const SizedBox(height: Space.xxl),
          DaylightButton(
            key: const ValueKey('limit-see-plus'),
            label: 'See Daylight Plus',
            icon: Icons.auto_awesome_rounded,
            onPressed: () => Navigator.of(sheetContext).pop(Routes.premium),
          ),
          if (offerTemplates) ...[
            const SizedBox(height: Space.sm),
            DaylightButton.secondary(
              key: const ValueKey('limit-use-template'),
              label: 'Use a free template',
              onPressed: () => Navigator.of(sheetContext).pop(Routes.routines),
            ),
          ],
          const SizedBox(height: Space.sm),
          DaylightButton.ghost(label: 'Not now', expand: true, onPressed: () => Navigator.of(sheetContext).pop()),
        ],
      );
    },
  );
  if (!context.mounted || go == null) return;
  if (go == Routes.premium) {
    await context.push(Routes.premium);
  } else if (onUseTemplate != null) {
    onUseTemplate();
  } else {
    context.go(go);
  }
}

/// Opens the editor for a new custom routine, or explains the limit.
Future<void> openNewRoutine(BuildContext context, WidgetRef ref, {VoidCallback? onUseTemplate}) async {
  final LimitDecision decision;
  try {
    decision = await ref.read(routinesControllerProvider).checkNewRoutine();
  } on AppException catch (e) {
    if (context.mounted) AppSnack.error(context, e.userMessage);
    return;
  }
  if (!context.mounted) return;
  if (decision.allowed) {
    Haptics.light();
    await context.push(Routes.routineNew);
  } else {
    await showRoutineLimitSheet(
      context,
      decision.message ?? 'Custom routines beyond the free plan need Daylight Plus.',
      onUseTemplate: onUseTemplate,
    );
  }
}
