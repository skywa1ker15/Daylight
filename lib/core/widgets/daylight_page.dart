import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_text.dart';
import '../../app/theme/daylight_theme.dart';
import '../../app/theme/tokens.dart';
import 'daylight_button.dart';

/// Standard page frame for pushed (non-tab) screens: transparent scaffold
/// over the ambient background, glass back button, large title, optional
/// actions and an optional pinned bottom area (e.g. a Save button).
///
/// [body] should normally be scrollable.
class DaylightPage extends StatelessWidget {
  const DaylightPage({
    super.key,
    required this.title,
    required this.body,
    this.subtitle,
    this.actions = const [],
    this.showBack = true,
    this.backIcon = Icons.arrow_back_ios_new_rounded,
    this.onBack,
    this.bottom,
  });

  final String title;
  final String? subtitle;
  final Widget body;
  final List<Widget> actions;
  final bool showBack;

  /// Use `Icons.close_rounded` for modal-style flows.
  final IconData backIcon;

  /// Defaults to popping the current route.
  final VoidCallback? onBack;

  /// Pinned bottom content (kept above the keyboard and safe area).
  final Widget? bottom;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return Scaffold(
      backgroundColor: const Color(0x00000000),
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.md, Space.sm, Space.md, 0),
              child: SizedBox(
                height: 44,
                child: Row(
                  children: [
                    if (showBack)
                      DaylightIconButton(
                        icon: backIcon,
                        tooltip: backIcon == Icons.close_rounded ? 'Close' : 'Back',
                        onPressed: onBack ?? () => _pop(context),
                      ),
                    const Spacer(),
                    ...actions,
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.screen, Space.md, Space.screen, Space.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(title, style: AppText.display.copyWith(fontSize: 30, color: dl.textPrimary)),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: Space.xs),
                    Text(subtitle!, style: AppText.body.copyWith(color: dl.textSecondary)),
                  ],
                ],
              ),
            ),
            Expanded(child: body),
          ],
        ),
      ),
      bottomNavigationBar: bottom == null
          ? null
          : Padding(
              padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
              child: SafeArea(
                top: false,
                minimum: const EdgeInsets.only(bottom: Space.lg),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(Space.screen, Space.sm, Space.screen, 0),
                  child: bottom,
                ),
              ),
            ),
    );
  }

  static void _pop(BuildContext context) {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      if (router.canPop()) {
        router.pop();
      } else {
        router.go('/today');
      }
      return;
    }
    Navigator.of(context).maybePop();
  }
}
