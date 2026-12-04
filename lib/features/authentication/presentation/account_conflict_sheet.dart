import 'package:daylight/core/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

enum AccountConflictChoice {
  /// Replace this device's data with the signed-in account's data.
  useAccount,

  /// Sign out and leave this device's data untouched.
  keepDevice,
}

/// Asked when the device holds data that belongs to a different account.
/// Replacing data is confirmed a second time because it is destructive.
Future<AccountConflictChoice> showAccountConflictSheet(BuildContext context) async {
  while (true) {
    final choice = await showGlassSheet<AccountConflictChoice>(
      context,
      title: 'This device has another account\'s data',
      isDismissible: false,
      enableDrag: false,
      builder: (_) => const _ConflictSheet(),
    );
    if (choice == null || choice == AccountConflictChoice.keepDevice) return AccountConflictChoice.keepDevice;
    if (!context.mounted) return AccountConflictChoice.keepDevice;
    final sure = await confirm(
      context,
      title: 'Replace data on this device?',
      message:
          'Habits, routines and history on this device will be removed and replaced with the data '
          'saved to your account. This can\'t be undone.',
      confirmLabel: 'Replace',
      destructive: true,
      icon: Icons.sync_problem_rounded,
    );
    if (sure) return AccountConflictChoice.useAccount;
    if (!context.mounted) return AccountConflictChoice.keepDevice;
  }
}

class _ConflictSheet extends StatelessWidget {
  const _ConflictSheet();

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'The habits and routines here were saved by a different account. Choose what you\'d like to do — '
          'nothing changes until you decide.',
          style: AppText.body.copyWith(color: dl.textSecondary),
        ),
        const SizedBox(height: Space.xxl),
        DaylightButton.secondary(
          label: 'Use my account\'s data',
          icon: Icons.cloud_download_rounded,
          onPressed: () => Navigator.of(context).pop(AccountConflictChoice.useAccount),
        ),
        const SizedBox(height: Space.sm),
        DaylightButton(
          label: 'Sign out and keep this device\'s data',
          onPressed: () => Navigator.of(context).pop(AccountConflictChoice.keepDevice),
        ),
      ],
    );
  }
}
