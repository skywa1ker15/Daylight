import 'package:daylight/app/routes.dart';
import 'package:daylight/core/errors/app_exception.dart';
import 'package:daylight/core/services/service_providers.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:daylight/features/subscriptions/presentation/premium_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../application/onboarding_controller.dart';
import '../application/onboarding_options.dart';
import 'onboarding_pages.dart';
import 'widgets/onboarding_widgets.dart';

/// First-launch flow (product spec §5): welcome, concept, goals, interests,
/// theme, preferred times, starter routine/habits, notifications, account.
class OnboardingScreen extends ConsumerWidget {
  const OnboardingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(onboardingControllerProvider);
    final Widget child;
    if (async.hasValue) {
      child = _OnboardingFlow(key: const ValueKey('flow'), initialPage: async.requireValue.page);
    } else if (async.hasError) {
      child = Center(
        key: const ValueKey('error'),
        child: Padding(
          padding: const EdgeInsets.all(Space.screen),
          child: EmptyState(
            icon: Icons.error_outline_rounded,
            title: 'We couldn\'t load your setup',
            message: 'Something went wrong reading data on this device. Please try again.',
            actionLabel: 'Try again',
            onAction: () => ref.invalidate(onboardingControllerProvider),
          ),
        ),
      );
    } else {
      // Static (non-animating) placeholder while the profile loads.
      child = const Center(key: ValueKey('loading'), child: BrandMark(size: 88));
    }
    return Scaffold(
      backgroundColor: const Color(0x00000000),
      body: AnimatedSwitcher(duration: Motion.of(context).medium, child: child),
    );
  }
}

class _OnboardingFlow extends ConsumerStatefulWidget {
  const _OnboardingFlow({super.key, required this.initialPage});

  final OnboardingPage initialPage;

  @override
  ConsumerState<_OnboardingFlow> createState() => _OnboardingFlowState();
}

class _OnboardingFlowState extends ConsumerState<_OnboardingFlow> {
  late final PageController _pages = PageController(initialPage: widget.initialPage.index);
  bool _busy = false;

  OnboardingController get _controller => ref.read(onboardingControllerProvider.notifier);

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  Future<void> _goTo(OnboardingPage page) async {
    final motion = Motion.of(context);
    if (_pages.hasClients) {
      if (motion.reduced) {
        _pages.jumpToPage(page.index);
      } else {
        _pages.animateToPage(page.index, duration: motion.slow, curve: Motion.emphasizedCurve);
      }
    }
    try {
      await _controller.goTo(page);
    } catch (_) {
      if (mounted) AppSnack.error(context, 'Your answers couldn\'t be saved. Please try again.');
    }
  }

  Future<void> _next(OnboardingState s) async {
    Haptics.light();
    await _goTo(OnboardingPage.fromIndex(s.page.index + 1));
  }

  Future<void> _back(OnboardingState s) async {
    if (s.page.index == 0) return;
    Haptics.light();
    await _goTo(OnboardingPage.fromIndex(s.page.index - 1));
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _createStarter(OnboardingState s) => _run(() async {
    try {
      final result = await _controller.createStarter();
      if (!mounted) return;
      final created = result.routines + result.habits;
      if (result.limitMessage != null) {
        AppSnack.show(
          context,
          result.limitMessage!,
          duration: const Duration(seconds: 6),
          actionLabel: 'See Plus',
          onAction: _openPremium,
        );
      } else if (created > 0) {
        Haptics.success();
      }
      await _next(ref.read(onboardingControllerProvider).requireValue);
    } on AppException catch (e) {
      if (mounted) AppSnack.error(context, e.userMessage);
    } catch (_) {
      if (mounted) AppSnack.error(context, 'Something went wrong adding your routine. Please try again.');
    }
  });

  Future<void> _requestNotifications() => _run(() async {
    final granted = await _controller.requestNotifications();
    if (!mounted) return;
    if (granted) Haptics.success();
  });

  Future<void> _skipNotifications(OnboardingState s) async {
    _controller.skipNotifications();
    await _next(s);
  }

  Future<void> _createAccount() => _run(() async {
    final signedIn = await context.push<bool>(Routes.auth);
    if (signedIn == true && mounted) await _finish(afterSignIn: true);
  });

  Future<void> _continueAsGuest() => _run(_finish);

  Future<void> _finish({bool afterSignIn = false}) async {
    try {
      await (afterSignIn ? _controller.finishAfterSignIn() : _controller.finish());
      Haptics.success();
    } on AppException catch (e) {
      if (mounted) AppSnack.error(context, e.userMessage);
    } catch (_) {
      if (mounted) AppSnack.error(context, 'We couldn\'t finish setting up. Please try again.');
    }
  }

  void _toggleHabit(String id) {
    final result = _controller.toggleHabit(id);
    if (result.blocked) {
      Haptics.warning();
      AppSnack.show(
        context,
        result.limitMessage!,
        duration: const Duration(seconds: 6),
        actionLabel: 'See Plus',
        onAction: _openPremium,
      );
    }
  }

  /// Opens the Daylight Plus screen. While onboarding is incomplete the
  /// router only allows [Routes.allowedBeforeOnboarding], so the screen is
  /// pushed directly on the root navigator unless the route is allowed.
  void _openPremium() {
    if (!mounted) return;
    if (Routes.allowedBeforeOnboarding.contains(Routes.premium)) {
      context.push(Routes.premium);
      return;
    }
    Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder<void>(
        fullscreenDialog: true,
        transitionDuration: Motion.of(context).medium,
        reverseTransitionDuration: Motion.of(context).fast,
        pageBuilder: (_, _, _) => const PremiumScreen(),
        transitionsBuilder: (_, animation, _, child) => FadeTransition(
          opacity: CurvedAnimation(parent: animation, curve: Motion.standard),
          child: child,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(onboardingControllerProvider).requireValue;
    final c = _controller;
    final pages = OnboardingPage.values;
    return PopScope(
      canPop: s.page.index == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back(s);
      },
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.md, Space.sm, Space.md, 0),
              child: SizedBox(
                height: 44,
                child: Row(
                  children: [
                    SizedBox(
                      width: 44,
                      child: AnimatedOpacity(
                        opacity: s.page.index == 0 ? 0 : 1,
                        duration: Motion.of(context).fast,
                        child: IgnorePointer(
                          ignoring: s.page.index == 0 || _busy,
                          child: DaylightIconButton(
                            icon: Icons.arrow_back_ios_new_rounded,
                            tooltip: 'Back',
                            onPressed: () => _back(s),
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Center(
                        child: ProgressDots(count: pages.length, index: s.page.index),
                      ),
                    ),
                    const SizedBox(width: 44),
                  ],
                ),
              ),
            ),
            Expanded(
              child: PageView(
                controller: _pages,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  const WelcomePage(),
                  const ConceptPage(),
                  GoalsPage(selected: s.goals, onToggle: c.toggleGoal),
                  InterestsPage(selected: s.interests, onToggle: c.toggleInterest),
                  ThemePage(selected: s.theme, onChanged: c.setTheme),
                  TimesPage(state: s, onMorning: c.setMorning, onEvening: c.setEvening),
                  StarterPage(state: s, onToggleTemplate: c.toggleTemplate, onToggleHabit: _toggleHabit),
                  NotificationsPage(state: s),
                  const AccountPage(),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.screen, Space.sm, Space.screen, Space.lg),
              child: AnimatedSwitcher(
                duration: Motion.of(context).fast,
                child: KeyedSubtree(key: ValueKey(s.page), child: _actions(s)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _actions(OnboardingState s) {
    Widget primary(String label, VoidCallback? onPressed, {IconData? icon}) =>
        DaylightButton(label: label, onPressed: onPressed, loading: _busy, icon: icon);
    Widget secondary(String label, VoidCallback? onPressed) => Padding(
      padding: const EdgeInsets.only(top: Space.sm),
      child: DaylightButton.ghost(label: label, onPressed: _busy ? null : onPressed, expand: true),
    );

    switch (s.page) {
      case OnboardingPage.welcome:
        return primary('Get started', () => _next(s), icon: Icons.arrow_forward_rounded);
      case OnboardingPage.times:
        return primary('Continue', s.timesValid ? () => _next(s) : null);
      case OnboardingPage.starter:
        final pending = s.pendingTemplates.length + s.pendingHabits.length;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            primary(pending > 0 ? 'Add to my day' : 'Continue', pending > 0 ? () => _createStarter(s) : () => _next(s)),
            if (pending > 0) secondary('Skip for now', () => _next(s)),
          ],
        );
      case OnboardingPage.notifications:
        if (s.notifications == NotificationChoice.undecided) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              primary('Turn on reminders', _requestNotifications, icon: Icons.notifications_active_rounded),
              secondary('Not now', () => _skipNotifications(s)),
            ],
          );
        }
        return primary('Continue', () => _next(s));
      case OnboardingPage.account:
        // Without cloud accounts in this build, offering sign-up would only
        // lead to a dead end: start as a guest instead (the page explains).
        if (!ref.watch(authServiceProvider).isAvailable) {
          return primary('Start using Daylight', _continueAsGuest, icon: Icons.arrow_forward_rounded);
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            primary('Create an account', _createAccount),
            secondary('Continue without an account', _continueAsGuest),
          ],
        );
      case OnboardingPage.concept:
      case OnboardingPage.goals:
      case OnboardingPage.interests:
      case OnboardingPage.theme:
        return primary('Continue', () => _next(s));
    }
  }
}
