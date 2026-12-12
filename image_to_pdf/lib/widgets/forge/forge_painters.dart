import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/app_palette.dart';
import '../glass/glass_background.dart';

/// The converting screen's background: the same glows as the other
/// screens, drifting slowly. [t] loops 0 to 1.
class AuroraPainter extends CustomPainter {
  AuroraPainter({required this.palette, required this.t, this.energy = 0});

  final AppPalette palette;
  final double t;

  /// 0 to 1: brightens the glows while the PDF is finishing.
  final double energy;

  @override
  void paint(Canvas canvas, Size size) {
    final a = 2 * math.pi * t;
    paintGlassBackdrop(
      canvas,
      size,
      palette,
      shift: (i) => Offset(
        math.sin(a + i * 2.1) * size.width * 0.22,
        math.cos(a + i * 2.7) * size.height * 0.1,
      ),
      strength: 1 + energy * 0.8,
    );
  }

  @override
  bool shouldRepaint(AuroraPainter old) =>
      old.t != t || old.energy != energy || old.palette != palette;
}

/// A circle in [color] that pops in, then a check mark that draws itself.
class CheckPainter extends CustomPainter {
  CheckPainter(this.t, {required this.color});

  final double t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (t <= 0) return;
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    final pop = Curves.easeOutBack.transform((t / 0.45).clamp(0.0, 1.0));

    canvas.drawCircle(
      c,
      r * pop * 1.25,
      Paint()
        ..color = color.withValues(alpha: 0.35 * pop.clamp(0.0, 1.0))
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
    );
    canvas.drawCircle(c, r * pop, Paint()..color = color);
    canvas.drawCircle(
      c,
      r * pop,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = Colors.white.withValues(alpha: 0.9),
    );

    final draw = ((t - 0.35) / 0.65).clamp(0.0, 1.0);
    if (draw <= 0) return;
    final check = Path()
      ..moveTo(c.dx - r * 0.42, c.dy + r * 0.02)
      ..lineTo(c.dx - r * 0.1, c.dy + r * 0.34)
      ..lineTo(c.dx + r * 0.46, c.dy - r * 0.3);
    final metric = check.computeMetrics().first;
    canvas.drawPath(
      metric.extractPath(
        0,
        metric.length * Curves.easeOutCubic.transform(draw),
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.17
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(CheckPainter old) => old.t != t || old.color != color;
}
