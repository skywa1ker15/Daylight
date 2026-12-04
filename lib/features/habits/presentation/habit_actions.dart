import 'package:daylight/app/routes.dart';
import 'package:daylight/core/domain/limit_policy.dart';
import 'package:daylight/core/errors/app_exception.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:daylight/shared/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../application/habits_controller.dart';
import 'widgets/habit_limit_sheet.dart';

/// Opens the editor for a new habit, or explains the free-plan limit.
Future<void> openNewHabit(BuildContext context, WidgetRef ref) async {
  final LimitDecision decision;
  try {
    decision = await ref.read(habitsControllerProvider).checkNewHabit();
  } on AppException catch (e) {
    if (context.mounted) AppSnack.error(context, e.userMessage);
    return;
  }
  if (!context.mounted) return;
  if (decision.allowed) {
    Haptics.light();
    await context.push(Routes.habitNew);
  } else {
    await showHabitLimitSheet(context, message: decision.message!, limit: decision.limit);
  }
}

/// Archives [habit] after confirmation. Returns true when archived.
Future<bool> archiveHabit(BuildContext context, WidgetRef ref, Habit habit) async {
  final ok = await confirm(
    context,
    title: 'Archive "${habit.name}"?',
    message: 'It leaves your daily list and stops reminding you. '
        'Its history and streaks are kept, and you can restore it any time.',
    confirmLabel: 'Archive',
    icon: Icons.archive_rounded,
  );
  if (!ok || !context.mounted) return false;
  try {
    await ref.read(habitsControllerProvider).archive(habit.id);
    Haptics.medium();
    if (context.mounted) AppSnack.show(context, '${habit.name} archived');
    return true;
  } on AppException catch (e) {
    if (context.mounted) AppSnack.error(context, e.userMessage);
    return false;
  }
}

/// Restores [habit]; explains the limit when the free plan is full.
Future<bool> unarchiveHabit(BuildContext context, WidgetRef ref, Habit habit) async {
  try {
    await ref.read(habitsControllerProvider).unarchive(habit.id);
    Haptics.success();
    if (context.mounted) AppSnack.success(context, '${habit.name} is active again');
    return true;
  } on LimitReachedException catch (e) {
    if (context.mounted) await showHabitLimitSheet(context, message: e.userMessage, limit: e.limit);
    return false;
  } on AppException catch (e) {
    if (context.mounted) AppSnack.error(context, e.userMessage);
    return false;
  }
}

/// Deletes [habit] after a destructive confirmation. Returns true when deleted.
Future<bool> deleteHabit(BuildContext context, WidgetRef ref, Habit habit) async {
  final ok = await confirm(
    context,
    title: 'Delete "${habit.name}"?',
    message: 'This permanently removes the habit and its entire completion history. '
        'If you only want a break, archive it instead.',
    confirmLabel: 'Delete',
    destructive: true,
    icon: Icons.delete_rounded,
  );
  if (!ok || !context.mounted) return false;
  try {
    await ref.read(habitsControllerProvider).delete(habit.id);
    if (context.mounted) AppSnack.show(context, '${habit.name} deleted');
    return true;
  } on AppException catch (e) {
    if (context.mounted) AppSnack.error(context, e.userMessage);
    return false;
  }
}
