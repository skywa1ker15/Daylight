import 'package:material_ui/material_ui.dart';

import '../utilities/haptics.dart';
import '../utilities/motion.dart';

/// Haptic played when a [PressableScale] is tapped.
enum PressHaptic { none, light, medium, selection }

/// Gives any widget a soft "press in" scale and optional haptic, the base
/// interaction of every tappable Daylight surface.
class PressableScale extends StatefulWidget {
  const PressableScale({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.pressedScale = 0.97,
    this.haptic = PressHaptic.light,
    this.semanticLabel,
    this.isButton = true,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// Scale while the pointer is down (1 = no scale).
  final double pressedScale;
  final PressHaptic haptic;

  /// Optional accessibility label (otherwise the child's semantics are used).
  final String? semanticLabel;

  /// Whether to expose button semantics.
  final bool isButton;

  bool get enabled => onTap != null || onLongPress != null;

  @override
  State<PressableScale> createState() => _PressableScaleState();
}

class _PressableScaleState extends State<PressableScale> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value || !mounted) return;
    setState(() => _pressed = value);
  }

  void _handleTap() {
    switch (widget.haptic) {
      case PressHaptic.none:
        break;
      case PressHaptic.light:
        Haptics.light();
      case PressHaptic.medium:
        Haptics.medium();
      case PressHaptic.selection:
        Haptics.selection();
    }
    widget.onTap?.call();
  }

  @override
  Widget build(BuildContext context) {
    final motion = Motion.of(context);
    final enabled = widget.enabled;
    Widget result = AnimatedScale(
      scale: _pressed && enabled ? widget.pressedScale : 1,
      duration: _pressed ? motion.fast : motion.medium,
      curve: _pressed ? Motion.standard : Motion.spring,
      child: widget.child,
    );
    if (!enabled) return result;
    result = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _setPressed(true),
      onTapUp: (_) => _setPressed(false),
      onTapCancel: () => _setPressed(false),
      onTap: widget.onTap == null ? null : _handleTap,
      onLongPress: widget.onLongPress == null
          ? null
          : () {
              _setPressed(false);
              Haptics.medium();
              widget.onLongPress!();
            },
      child: result,
    );
    return Semantics(
      button: widget.isButton,
      enabled: true,
      label: widget.semanticLabel,
      child: result,
    );
  }
}
