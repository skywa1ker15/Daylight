import 'package:material_ui/material_ui.dart';

import '../core/widgets/widgets.dart';

/// Shown for the brief moment before the user's profile has loaded, so the
/// router never flashes Today before redirecting to onboarding.
class LaunchScreen extends StatelessWidget {
  const LaunchScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return Scaffold(
      backgroundColor: const Color(0x00000000),
      body: Center(
        child: Semantics(
          label: 'Daylight is loading',
          child: Container(
            width: 88,
            height: 88,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: GlassStyle.fill(dl, strong: true, tint: dl.accent),
              border: GlassStyle.border(dl),
              boxShadow: [BoxShadow(color: dl.accent.withValues(alpha: 0.22), blurRadius: 40)],
            ),
            child: ShaderMask(
              blendMode: BlendMode.srcIn,
              shaderCallback: (bounds) => dl.accentGradient.createShader(bounds),
              child: const Icon(Icons.wb_sunny_rounded, size: 40, color: Color(0xFFFFFFFF)),
            ),
          ),
        ),
      ),
    );
  }
}
