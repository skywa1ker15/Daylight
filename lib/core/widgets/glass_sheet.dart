import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_text.dart';
import '../../app/theme/daylight_theme.dart';
import '../../app/theme/tokens.dart';
import '../utilities/motion.dart';
import 'glass_card.dart';

/// Frosted bottom-sheet surface with a drag handle, optional title row and
/// keyboard-safe bottom padding. Usually created through [showGlassSheet].
class GlassSheet extends StatelessWidget {
  const GlassSheet({
    super.key,
    required this.child,
    this.title,
    this.trailing,
    this.showHandle = true,
    this.padding = const EdgeInsets.fromLTRB(Space.screen, 0, Space.screen, Space.xl),
  });

  final Widget child;
  final String? title;

  /// Widget at the end of the title row (e.g. a "Done" action).
  final Widget? trailing;
  final bool showHandle;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    const radius = BorderRadius.vertical(top: Radius.circular(Radii.xl));

    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: dl.blurSigma, sigmaY: dl.blurSigma),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: GlassStyle.fill(dl, strong: true),
            borderRadius: radius,
            border: Border(top: BorderSide(color: dl.glassBorder, width: Strokes.fine)),
          ),
          child: AnimatedPadding(
            duration: Motion.of(context).fast,
            curve: Motion.standard,
            padding: EdgeInsets.only(bottom: keyboard),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (showHandle)
                    Center(
                      child: Container(
                        margin: const EdgeInsets.only(top: Space.sm + 2, bottom: Space.xs),
                        width: 36,
                        height: 5,
                        decoration: BoxDecoration(
                          color: dl.textTertiary.withValues(alpha: 0.5),
                          borderRadius: BorderRadius.circular(Radii.pill),
                        ),
                      ),
                    ),
                  if (title != null || trailing != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(Space.screen, Space.md, Space.md, Space.md),
                      child: Row(
                        children: [
                          Expanded(
                            child: Semantics(
                              header: true,
                              child: Text(
                                title ?? '',
                                style: AppText.title.copyWith(fontSize: 20, color: dl.textPrimary),
                              ),
                            ),
                          ),
                          ?trailing,
                        ],
                      ),
                    )
                  else
                    const SizedBox(height: Space.md),
                  Flexible(child: Padding(padding: padding, child: child)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Presents [builder]'s content inside a [GlassSheet] as a modal bottom
/// sheet. Content taller than the screen should scroll (e.g. return a
/// `SingleChildScrollView`).
Future<T?> showGlassSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  String? title,
  Widget? trailing,
  bool isDismissible = true,
  bool enableDrag = true,
  bool useRootNavigator = true,
}) {
  final reduced = Motion.isReduced(context);
  final height = MediaQuery.sizeOf(context).height;
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    useRootNavigator: useRootNavigator,
    isDismissible: isDismissible,
    enableDrag: enableDrag,
    backgroundColor: const Color(0x00000000),
    elevation: 0,
    barrierColor: context.dl.scrim,
    constraints: BoxConstraints(maxHeight: height * 0.92),
    sheetAnimationStyle: reduced
        ? AnimationStyle.noAnimation
        : const AnimationStyle(
            duration: Duration(milliseconds: 380),
            reverseDuration: Duration(milliseconds: 260),
          ),
    builder: (context) => GlassSheet(title: title, trailing: trailing, child: builder(context)),
  );
}
