import 'package:flutter/material.dart';

import '../../core/app_palette.dart';

/// The screen background of the glass UI: a gentle vertical gradient with
/// a few soft colour glows for the glass cards to sit on.
class GlassBackground extends StatelessWidget {
  const GlassBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _BackgroundPainter(AppPalette.of(context)),
      child: child,
    );
  }
}

/// Paints [palette]'s background into [size]. [shift] moves glow i away
/// from its place; [strength] scales how strong the glows are.
void paintGlassBackdrop(
  Canvas canvas,
  Size size,
  AppPalette palette, {
  Offset Function(int glow)? shift,
  double strength = 1,
}) {
  final rect = Offset.zero & size;
  canvas.drawRect(
    rect,
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [palette.backgroundTop, palette.backgroundBottom],
      ).createShader(rect),
  );
  for (var i = 0; i < palette.glows.length; i++) {
    final glow = palette.glows[i];
    final center =
        glow.center.withinRect(rect) + (shift?.call(i) ?? Offset.zero);
    final radius = glow.radius * size.width;
    final color = glow.color.withValues(
      alpha: (glow.color.a * strength).clamp(0.0, 1.0),
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          colors: [
            color,
            color.withValues(alpha: color.a * 0.4),
            color.withValues(alpha: 0),
          ],
          stops: const [0, 0.45, 1],
        ).createShader(Rect.fromCircle(center: center, radius: radius)),
    );
  }
}

class _BackgroundPainter extends CustomPainter {
  _BackgroundPainter(this.palette);

  final AppPalette palette;

  @override
  void paint(Canvas canvas, Size size) =>
      paintGlassBackdrop(canvas, size, palette);

  @override
  bool shouldRepaint(_BackgroundPainter old) => old.palette != palette;
}
