import 'dart:ui' show ImageFilter;

import 'package:daylight/app/routes.dart';
import 'package:daylight/core/widgets/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Shape of the decorative skeleton behind a locked section. These are
/// placeholders only: they carry no values.
enum SkeletonShape { bars, line, rows }

/// Opens the paywall.
void openPremium(BuildContext context) {
  Haptics.light();
  context.push(Routes.premium);
}

/// A Daylight Plus section shown to free users: blurred placeholder shapes
/// (never numbers), what the section offers, and an unlock button.
class LockedPreview extends StatelessWidget {
  const LockedPreview({
    super.key,
    required this.title,
    required this.description,
    required this.shape,
  });

  final String title;
  final String description;
  final SkeletonShape shape;

  @override
  Widget build(BuildContext context) {
    final dl = context.dl;
    return GlassCard(
      key: ValueKey('locked-$title'),
      padding: const EdgeInsets.all(Space.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Semantics(header: true, child: Text(title, style: AppText.headline))),
              const PremiumBadge(compact: true),
            ],
          ),
          const SizedBox(height: Space.md),
          ExcludeSemantics(
            child: SizedBox(
              height: 96,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ImageFiltered(
                    imageFilter: ImageFilter.blur(sigmaX: 6, sigmaY: 6, tileMode: TileMode.decal),
                    child: _Skeleton(shape: shape, color: dl.accent.withValues(alpha: dl.isDark ? 0.35 : 0.28)),
                  ),
                  Center(
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: GlassStyle.fill(dl, strong: true),
                        border: GlassStyle.border(dl),
                        boxShadow: GlassStyle.shadow(dl, elevation: 0.5),
                      ),
                      child: Icon(Icons.lock_rounded, size: 20, color: dl.accent),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: Space.md),
          Text(description, style: AppText.caption.copyWith(color: dl.textSecondary)),
          const SizedBox(height: Space.md),
          Align(
            alignment: Alignment.centerLeft,
            child: DaylightButton.secondary(
              label: 'Unlock with Daylight Plus',
              icon: Icons.auto_awesome_rounded,
              expand: false,
              size: DaylightButtonSize.compact,
              onPressed: () => openPremium(context),
            ),
          ),
        ],
      ),
    );
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton({required this.shape, required this.color});

  final SkeletonShape shape;
  final Color color;

  // Fixed decorative proportions (not data).
  static const List<double> _heights = [0.45, 0.7, 0.55, 0.85, 0.6, 0.75, 0.5];

  @override
  Widget build(BuildContext context) {
    switch (shape) {
      case SkeletonShape.bars:
        return Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            for (final h in _heights)
              FractionallySizedBox(
                heightFactor: h,
                child: Container(
                  width: 18,
                  decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(Radii.pill)),
                ),
              ),
          ],
        );
      case SkeletonShape.line:
        return CustomPaint(painter: _WavePainter(color));
      case SkeletonShape.rows:
        return Column(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            for (final w in const [0.85, 0.6, 0.72])
              FractionallySizedBox(
                widthFactor: w,
                alignment: Alignment.centerLeft,
                child: Container(
                  height: 12,
                  decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(Radii.pill)),
                ),
              ),
          ],
        );
    }
  }
}

class _WavePainter extends CustomPainter {
  _WavePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..moveTo(0, size.height * 0.7);
    path.cubicTo(size.width * 0.25, size.height * 0.2, size.width * 0.45, size.height * 0.9, size.width * 0.65,
        size.height * 0.45);
    path.cubicTo(size.width * 0.8, size.height * 0.2, size.width * 0.9, size.height * 0.35, size.width,
        size.height * 0.25);
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..strokeCap = StrokeCap.round,
    );
    final fill = Path.from(path)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(fill, Paint()..color = color.withValues(alpha: color.a * 0.4));
  }

  @override
  bool shouldRepaint(_WavePainter oldDelegate) => oldDelegate.color != color;
}
