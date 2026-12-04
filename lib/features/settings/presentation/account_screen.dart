import 'package:daylight/app/routes.dart';
import 'package:daylight/core/services/service_providers.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../application/settings_controller.dart';
import '../application/settings_providers.dart';
import 'widgets/settings_widgets.dart';

/// Sign in / sign out / delete account.
class AccountScreen extends ConsumerStatefulWidget {
  const AccountScreen({super.key});

  @override
  ConsumerState<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends ConsumerState<AccountScreen> {
  bool _signingOut = false;

  Future<void> _signOut() async {
    final ok = await confirm(
      context,
      title: 'Sign out?',
      message: 'Everything stays on this device and you can keep using Daylight as a guest. '
          'Cloud sync pauses until you sign in again.',
      confirmLabel: 'Sign out',
      icon: Icons.logout_rounded,
    );
    if (!ok || !mounted) return;
    setState(() => _signingOut = true);
    try {
      await ref.read(accountControllerProvider).signOut();
      if (!mounted) return;
      Haptics.success();
      AppSnack.show(context, 'Signed out. Your data is still on this device.');
    } on AuthException catch (e) {
      if (mounted) AppSnack.error(context, e.userMessage);
    } catch (e, st) {
      AppLogger.error('Sign-out failed.', e, st);
      if (mounted) AppSnack.error(context, 'We couldn\'t sign you out. Please try again.');
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  Future<void> _deleteAccount(AuthUser user) async {
    final ok = await confirm(
      context,
      title: 'Delete your account?',
      message: 'Your Daylight account and its cloud backup will be permanently deleted. This can\'t be undone. '
          'Data on this phone stays here as guest data.\n\n'
          'Deleting your account doesn\'t cancel a Google Play subscription — cancel it in Google Play first.',
      confirmLabel: 'Continue',
      destructive: true,
      icon: Icons.person_remove_rounded,
    );
    if (!ok || !mounted) return;
    final deleted = await showGlassSheet<bool>(
      context,
      title: 'Confirm account deletion',
      builder: (_) => _DeleteAccountSheet(user: user),
    );
    if (deleted == true && mounted) {
      Haptics.success();
      AppSnack.success(context, 'Your account was deleted.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authServiceProvider);
    final userState = ref.watch(authStateProvider);

    final Widget body;
    if (!auth.isAvailable) {
      body = _UnavailableView(reason: ref.watch(cloudStatusProvider).reason);
    } else if (userState.hasError && !userState.hasValue) {
      body = Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.screen),
        child: SettingsErrorCard(
          message: 'We couldn\'t check your sign-in status.',
          onRetry: () => ref.invalidate(authStateProvider),
        ),
      );
    } else if (!userState.hasValue) {
      body = const Padding(
        padding: EdgeInsets.symmetric(horizontal: Space.screen),
        child: SettingsLoadingCard(),
      );
    } else if (userState.value == null) {
      body = const _SignedOutView();
    } else {
      body = _SignedInView(
        user: userState.value!,
        signingOut: _signingOut,
        onSignOut: _signOut,
        onDelete: () => _deleteAccount(userState.value!),
      );
    }

    return DaylightPage(
      title: 'Account',
      body: AnimatedSwitcher(duration: Motion.of(context).medium, child: body),
    );
  }
}

class _UnavailableView extends StatelessWidget {
  const _UnavailableView({required this.reason});

  final String? reason;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: EdgeInsets.fromLTRB(Space.screen, Space.xl, Space.screen, settingsBottomPadding(context)),
      children: [
        EmptyState(
          icon: Icons.cloud_off_rounded,
          title: 'Accounts aren\'t available',
          message: '${reason ?? 'Cloud features are not set up in this build.'} '
              'Everything you create is saved privately on this device.',
        ),
        const SizedBox(height: Space.xl),
        DaylightListGroup(
          children: [
            DaylightListTile(
              icon: Icons.shield_rounded,
              title: 'Data & privacy',
              subtitle: 'Export or delete what\'s on this device',
              onTap: () => context.push(Routes.dataPrivacy),
            ),
          ],
        ),
      ],
    );
  }
}

class _SignedOutView extends StatelessWidget {
  const _SignedOutView();

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return ListView(
      padding: EdgeInsets.fromLTRB(Space.screen, Space.sm, Space.screen, settingsBottomPadding(context)),
      children: [
        GlassCard(
          blur: true,
          padding: const EdgeInsets.all(Space.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const TileIcon(icon: Icons.person_rounded, size: 44),
              const SizedBox(height: Space.lg),
              Text('You\'re using Daylight as a guest', style: AppText.title.copyWith(color: dl.textPrimary)),
              const SizedBox(height: Space.sm),
              Text(
                'Your data stays on this device. An account lets you back up and sync across devices with '
                'Daylight Plus.',
                style: AppText.body.copyWith(color: dl.textSecondary),
              ),
              const SizedBox(height: Space.xl),
              DaylightButton(
                label: 'Sign in',
                icon: Icons.login_rounded,
                onPressed: () => context.push(Routes.auth),
              ),
              const SizedBox(height: Space.sm),
              DaylightButton.secondary(
                label: 'Create account',
                onPressed: () => context.push(Routes.auth),
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.md),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.xs),
          child: Text(
            'Signing in links the habits and routines on this device to your account.',
            style: AppText.caption.copyWith(color: dl.textTertiary),
          ),
        ),
      ],
    );
  }
}

class _SignedInView extends ConsumerWidget {
  const _SignedInView({
    required this.user,
    required this.signingOut,
    required this.onSignOut,
    required this.onDelete,
  });

  final AuthUser user;
  final bool signingOut;
  final VoidCallback onSignOut;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dl = context.dl;
    final method = [
      if (user.usesPassword) 'Email & password',
      if (user.usesGoogle) 'Google',
    ].join(', ');
    final syncReason = ref.watch(cloudSyncUnavailableReasonProvider);

    return ListView(
      padding: EdgeInsets.fromLTRB(Space.screen, 0, Space.screen, settingsBottomPadding(context)),
      children: [
        DaylightListGroup(
          header: 'Signed in',
          children: [
            DaylightListTile(
              icon: Icons.alternate_email_rounded,
              title: 'Email',
              value: user.email ?? 'Not shared',
            ),
            if (method.isNotEmpty)
              DaylightListTile(icon: Icons.key_rounded, title: 'Sign-in method', value: method),
            DaylightListTile(
              icon: Icons.cloud_sync_rounded,
              title: 'Cloud backup',
              subtitle: syncReason ?? 'On — your data syncs to this account.',
              onTap: syncReason == null ? null : () => context.push(Routes.premium),
              showChevron: syncReason != null,
            ),
          ],
        ),
        const SizedBox(height: Space.xxl),
        DaylightButton.secondary(
          label: 'Sign out',
          icon: Icons.logout_rounded,
          loading: signingOut,
          onPressed: signingOut ? null : onSignOut,
        ),
        const SizedBox(height: Space.sm),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.xs),
          child: Text(
            'Signing out keeps your data on this device.',
            style: AppText.caption.copyWith(color: dl.textTertiary),
            textAlign: TextAlign.center,
          ),
        ),
        DaylightListGroup(
          header: 'Danger zone',
          footer: 'Permanently deletes your account and its cloud backup.',
          children: [
            DaylightListTile(
              icon: Icons.person_remove_rounded,
              iconColor: dl.danger,
              title: 'Delete account',
              destructive: true,
              onTap: signingOut ? null : onDelete,
            ),
          ],
        ),
      ],
    );
  }
}

/// Final confirmation with re-authentication; pops `true` on success.
class _DeleteAccountSheet extends ConsumerStatefulWidget {
  const _DeleteAccountSheet({required this.user});

  final AuthUser user;

  @override
  ConsumerState<_DeleteAccountSheet> createState() => _DeleteAccountSheetState();
}

class _DeleteAccountSheetState extends ConsumerState<_DeleteAccountSheet> {
  final _password = TextEditingController();
  bool _busy = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final needsPassword = widget.user.usesPassword;
    if (needsPassword && _password.text.isEmpty) {
      setState(() => _error = 'Enter your password to confirm it\'s you.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    Haptics.medium();
    try {
      await ref.read(accountControllerProvider).deleteAccount(password: needsPassword ? _password.text : null);
      if (mounted) Navigator.of(context).pop(true);
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.requiresRecentLogin
            ? 'For your security, please sign out, sign in again, then delete your account.'
            : e.userMessage;
      });
    } on AccountDeletionException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.userMessage;
      });
    } catch (e, st) {
      AppLogger.error('Account deletion failed.', e, st);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Something went wrong. Your account was not deleted.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final needsPassword = widget.user.usesPassword;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            needsPassword
                ? 'Enter the password for ${widget.user.email ?? 'your account'} to permanently delete it.'
                : 'You may be asked to choose your Google account again to confirm it\'s you.',
            style: AppText.body.copyWith(color: dl.textSecondary),
          ),
          const SizedBox(height: Space.lg),
          if (needsPassword) ...[
            DaylightTextField(
              controller: _password,
              label: 'Password',
              obscureText: _obscure,
              autofocus: true,
              enabled: !_busy,
              keyboardType: TextInputType.visiblePassword,
              textCapitalization: TextCapitalization.none,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.password],
              prefixIcon: Icons.lock_rounded,
              onSubmitted: (_) => _submit(),
              suffix: DaylightIconButton(
                icon: _obscure ? Icons.visibility_rounded : Icons.visibility_off_rounded,
                tooltip: _obscure ? 'Show password' : 'Hide password',
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
            ),
            const SizedBox(height: Space.md),
          ],
          if (_error != null) ...[
            Semantics(
              liveRegion: true,
              child: Text(_error!, style: AppText.caption.copyWith(color: dl.danger)),
            ),
            const SizedBox(height: Space.md),
          ],
          DaylightButton.destructive(
            label: 'Delete my account',
            icon: Icons.delete_forever_rounded,
            loading: _busy,
            onPressed: _busy ? null : _submit,
          ),
          const SizedBox(height: Space.sm),
          DaylightButton.ghost(
            label: 'Cancel',
            expand: true,
            onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          ),
        ],
      ),
    );
  }
}
