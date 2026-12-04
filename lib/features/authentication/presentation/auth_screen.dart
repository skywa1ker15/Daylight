import 'package:daylight/app/routes.dart';
import 'package:daylight/core/services/service_providers.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../application/auth_controller.dart';
import 'account_conflict_sheet.dart';

/// Email sign-in / registration / password reset and Google sign-in
/// (product spec §12). Pops with `true` once signed in and linked.
class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _passwordFocus = FocusNode();
  final _confirmFocus = FocusNode();

  AuthMode _mode = AuthMode.signIn;
  bool _submitted = false;
  bool _obscure = true;

  /// True once this screen started a sign-in (hides the "already signed
  /// in" state while linking finishes).
  bool _signingIn = false;

  AuthController get _controller => ref.read(authControllerProvider.notifier);

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    _passwordFocus.dispose();
    _confirmFocus.dispose();
    super.dispose();
  }

  void _setMode(AuthMode mode) {
    if (_mode == mode) return;
    Haptics.selection();
    _controller.clearMessages();
    setState(() {
      _mode = mode;
      _submitted = false;
    });
  }

  void _close(bool signedIn) {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      if (router.canPop()) {
        router.pop(signedIn);
      } else {
        router.go(Routes.today);
      }
    } else {
      Navigator.of(context).maybePop(signedIn);
    }
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() => _submitted = true);
    if (!(_formKey.currentState?.validate() ?? false)) {
      Haptics.warning();
      return;
    }
    if (_mode == AuthMode.reset) {
      final sent = await _controller.sendPasswordReset(_email.text);
      if (sent) Haptics.success();
      return;
    }
    setState(() => _signingIn = true);
    final result = _mode == AuthMode.register
        ? await _controller.register(_email.text, _password.text, displayName: _name.text)
        : await _controller.signIn(_email.text, _password.text);
    await _handle(result);
  }

  Future<void> _google() async {
    FocusScope.of(context).unfocus();
    setState(() => _signingIn = true);
    await _handle(await _controller.signInWithGoogle());
  }

  Future<void> _handle(AuthResult result) async {
    if (!mounted) return;
    switch (result) {
      case AuthResult.success:
        Haptics.success();
        AppSnack.success(context, _mode == AuthMode.register ? 'Your account is ready.' : 'Signed in.');
        _close(true);
      case AuthResult.conflict:
        await _resolveConflict();
      case AuthResult.cancelled:
      case AuthResult.failed:
        setState(() => _signingIn = false);
    }
  }

  Future<void> _resolveConflict() async {
    final choice = await showAccountConflictSheet(context);
    if (!mounted) return;
    if (choice == AccountConflictChoice.useAccount) {
      if (await _controller.useAccountData()) {
        if (!mounted) return;
        Haptics.success();
        AppSnack.success(context, 'Signed in. Your account\'s data will appear as it syncs.');
        _close(true);
        return;
      }
      if (!mounted) return;
      // Still signed in with the conflict unresolved: explain and ask again
      // rather than leaving the device half-switched.
      AppSnack.error(context, _controller.lastError ?? 'We couldn\'t switch this device to your account.');
      return _resolveConflict();
    } else {
      await _controller.keepDeviceData();
      if (!mounted) return;
      AppSnack.show(context, 'Signed out. The data on this device hasn\'t changed.');
    }
    if (mounted) setState(() => _signingIn = false);
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authServiceProvider);
    final flow = ref.watch(authControllerProvider);
    final user = ref.watch(currentUserProvider);

    if (!auth.isAvailable) {
      return DaylightPage(
        title: 'Account',
        body: _UnavailableView(onContinue: () => _close(false)),
      );
    }
    if (user != null && !_signingIn && !flow.isBusy) {
      return DaylightPage(
        title: 'Account',
        body: _SignedInView(user: user, onDone: () => _close(true)),
      );
    }

    final title = switch (_mode) {
      AuthMode.signIn => 'Welcome back',
      AuthMode.register => 'Create your account',
      AuthMode.reset => 'Reset password',
    };
    final subtitle = switch (_mode) {
      AuthMode.signIn => 'Sign in to back up and sync your days.',
      AuthMode.register => 'Your data on this device comes with you.',
      AuthMode.reset => 'We\'ll email you a link to choose a new password.',
    };

    return DaylightPage(
      title: title,
      subtitle: subtitle,
      body: Form(
        key: _formKey,
        autovalidateMode: _submitted ? AutovalidateMode.onUserInteraction : AutovalidateMode.disabled,
        child: AutofillGroup(
          child: ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.fromLTRB(
              Space.screen,
              Space.md,
              Space.screen,
              Space.xxxl + MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              if (_mode != AuthMode.reset) ...[
                SegmentedPills<AuthMode>(
                  segments: const [
                    PillSegment(value: AuthMode.signIn, label: 'Sign in'),
                    PillSegment(value: AuthMode.register, label: 'Create account'),
                  ],
                  selected: _mode,
                  onChanged: flow.isBusy ? (_) {} : _setMode,
                ),
                const SizedBox(height: Space.xxl),
              ],
              AnimatedSize(
                duration: Motion.of(context).medium,
                curve: Motion.standard,
                alignment: Alignment.topCenter,
                child: _fields(flow),
              ),
              _Messages(flow: flow),
              const SizedBox(height: Space.xl),
              DaylightButton(
                label: switch (_mode) {
                  AuthMode.signIn => 'Sign in',
                  AuthMode.register => 'Create account',
                  AuthMode.reset => 'Send reset link',
                },
                loading: flow.busy == AuthAction.email || flow.busy == AuthAction.reset,
                onPressed: flow.isBusy ? null : _submit,
              ),
              if (_mode == AuthMode.signIn)
                Center(
                  child: DaylightButton.ghost(
                    label: 'Forgot password?',
                    onPressed: flow.isBusy ? null : () => _setMode(AuthMode.reset),
                  ),
                ),
              if (_mode == AuthMode.reset)
                Center(
                  child: DaylightButton.ghost(
                    label: 'Back to sign in',
                    onPressed: flow.isBusy ? null : () => _setMode(AuthMode.signIn),
                  ),
                ),
              if (_mode != AuthMode.reset && auth.isGoogleSignInAvailable) ...[
                const SizedBox(height: Space.md),
                const _OrDivider(),
                const SizedBox(height: Space.md),
                DaylightButton.secondary(
                  label: 'Continue with Google',
                  icon: Icons.account_circle_rounded,
                  loading: flow.busy == AuthAction.google,
                  onPressed: flow.isBusy ? null : _google,
                ),
              ],
              const SizedBox(height: Space.xxl),
              const _LegalNote(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _fields(AuthFlowState flow) {
    final registering = _mode == AuthMode.register;
    final enabled = !flow.isBusy;
    return Column(
      key: ValueKey(_mode),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (registering) ...[
          DaylightTextField(
            controller: _name,
            label: 'Name (optional)',
            hint: 'What should we call you?',
            enabled: enabled,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.name],
            prefixIcon: Icons.person_rounded,
            validator: AuthValidators.displayName,
          ),
          const SizedBox(height: Space.lg),
        ],
        DaylightTextField(
          key: const ValueKey('auth-email'),
          controller: _email,
          label: 'Email',
          hint: 'you@example.com',
          enabled: enabled,
          keyboardType: TextInputType.emailAddress,
          textCapitalization: TextCapitalization.none,
          textInputAction: _mode == AuthMode.reset ? TextInputAction.done : TextInputAction.next,
          autofillHints: const [AutofillHints.email],
          prefixIcon: Icons.mail_rounded,
          validator: AuthValidators.email,
          onChanged: (_) => _controller.clearMessages(),
          onSubmitted: (_) => _mode == AuthMode.reset ? _submit() : _passwordFocus.requestFocus(),
        ),
        if (_mode != AuthMode.reset) ...[
          const SizedBox(height: Space.lg),
          DaylightTextField(
            key: const ValueKey('auth-password'),
            controller: _password,
            focusNode: _passwordFocus,
            label: 'Password',
            hint: registering ? 'At least ${AuthValidators.minPasswordLength} characters' : null,
            enabled: enabled,
            obscureText: _obscure,
            textCapitalization: TextCapitalization.none,
            textInputAction: registering ? TextInputAction.next : TextInputAction.done,
            autofillHints: [registering ? AutofillHints.newPassword : AutofillHints.password],
            prefixIcon: Icons.lock_rounded,
            suffix: IconButton(
              tooltip: _obscure ? 'Show password' : 'Hide password',
              icon: Icon(_obscure ? Icons.visibility_rounded : Icons.visibility_off_rounded, size: 20),
              onPressed: () => setState(() => _obscure = !_obscure),
            ),
            validator: (v) => AuthValidators.password(v, registering: registering),
            onChanged: (_) => _controller.clearMessages(),
            onSubmitted: (_) => registering ? _confirmFocus.requestFocus() : _submit(),
          ),
        ],
        if (registering) ...[
          const SizedBox(height: Space.lg),
          DaylightTextField(
            key: const ValueKey('auth-confirm'),
            controller: _confirm,
            focusNode: _confirmFocus,
            label: 'Confirm password',
            enabled: enabled,
            obscureText: _obscure,
            textCapitalization: TextCapitalization.none,
            textInputAction: TextInputAction.done,
            prefixIcon: Icons.lock_rounded,
            validator: (v) => AuthValidators.confirmPassword(v, _password.text),
            onSubmitted: (_) => _submit(),
          ),
        ],
      ],
    );
  }
}

class _Messages extends StatelessWidget {
  const _Messages({required this.flow});

  final AuthFlowState flow;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final (IconData icon, Color color, String text)? message = flow.error != null
        ? (Icons.error_rounded, dl.danger, flow.error!)
        : flow.resetSentTo != null
        ? (
            Icons.mark_email_read_rounded,
            dl.success,
            'If an account exists for ${flow.resetSentTo}, a reset link is on its way. Check your inbox.',
          )
        : null;
    return AnimatedSize(
      duration: Motion.of(context).medium,
      curve: Motion.standard,
      child: message == null
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: const EdgeInsets.only(top: Space.lg),
              child: Semantics(
                liveRegion: true,
                child: GlassCard(
                  tint: message.$2,
                  borderColor: message.$2.withValues(alpha: 0.5),
                  padding: const EdgeInsets.all(Space.md),
                  child: Row(
                    children: [
                      Icon(message.$1, color: message.$2, size: 20),
                      const SizedBox(width: Space.md),
                      Expanded(
                        child: Text(message.$3, style: AppText.body.copyWith(color: dl.textPrimary, fontSize: 15)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}

class _OrDivider extends StatelessWidget {
  const _OrDivider();

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return Row(
      children: [
        Expanded(child: Divider(color: dl.divider)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.md),
          child: Text('or', style: AppText.caption.copyWith(color: dl.textTertiary)),
        ),
        Expanded(child: Divider(color: dl.divider)),
      ],
    );
  }
}

class _LegalNote extends StatelessWidget {
  const _LegalNote();

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return Column(
      children: [
        Text(
          'By continuing you agree to our Terms and Privacy Policy.',
          textAlign: TextAlign.center,
          style: AppText.caption.copyWith(color: dl.textTertiary),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            DaylightButton.ghost(
              label: 'Terms',
              size: DaylightButtonSize.compact,
              onPressed: () => context.push(Routes.terms),
            ),
            DaylightButton.ghost(
              label: 'Privacy',
              size: DaylightButtonSize.compact,
              onPressed: () => context.push(Routes.privacy),
            ),
          ],
        ),
      ],
    );
  }
}

class _UnavailableView extends StatelessWidget {
  const _UnavailableView({required this.onContinue});

  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        Space.screen,
        Space.xl,
        Space.screen,
        Space.xxxl + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const EmptyState(
            icon: Icons.cloud_off_rounded,
            title: 'Cloud accounts are not configured in this build',
            message:
                'This copy of Daylight was built without a cloud project, so signing in, backup and '
                'sync aren\'t available. Nothing is lost: everything you create is saved on this device and '
                'works fully offline.',
          ),
          const SizedBox(height: Space.xl),
          GlassCard(
            child: Row(
              children: [
                const TileIcon(icon: Icons.phone_android_rounded, size: 40),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Text(
                    'When accounts are available, you can connect one from Profile and your existing data comes with you.',
                    style: AppText.caption.copyWith(color: dl.textSecondary),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: Space.xxl),
          DaylightButton(label: 'Continue on this device', onPressed: onContinue),
        ],
      ),
    );
  }
}

class _SignedInView extends StatelessWidget {
  const _SignedInView({required this.user, required this.onDone});

  final AuthUser user;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final who = user.email ?? user.displayName ?? 'your account';
    return ListView(
      padding: EdgeInsets.fromLTRB(
        Space.screen,
        Space.xl,
        Space.screen,
        Space.xxxl + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        EmptyState(
          icon: Icons.verified_user_rounded,
          title: 'You\'re signed in',
          message: 'Signed in as $who. Manage your account and sync from Settings.',
        ),
        const SizedBox(height: Space.xxl),
        DaylightButton(label: 'Done', onPressed: onDone),
      ],
    );
  }
}
