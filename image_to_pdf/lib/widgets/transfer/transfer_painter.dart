import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'transfer_plan.dart';

/// One cursor of the crew: a colour and a name tag, like a teammate's
/// cursor in a design tool.
class CrewMember {
  CrewMember(this.label, this.color)
    : tag = TextPainter(
        text: TextSpan(
          text: label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.2,
            height: 1,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

  final String label;
  final Color color;
  final TextPainter tag;

  /// Colours dark enough for white text on the tag.
  static List<CrewMember> defaults() => [
    CrewMember('Scan', const Color(0xFFE8503A)),
    CrewMember('Crop', const Color(0xFF6C4CF1)),
    CrewMember('Enhance', const Color(0xFF14945F)),
    CrewMember('Align', const Color(0xFF2B6FD6)),
    CrewMember('Ink', const Color(0xFFD63A73)),
    CrewMember('Compress', const Color(0xFFC2560C)),
  ];

  void dispose() => tag.dispose();
}

/// Where a cursor is and what it is doing this frame.
@immutable
class CursorFrame {
  const CursorFrame({
    required this.tip,
    required this.step,
    required this.progress,
    this.press = 0,
    this.opacity = 1,
    this.ripple = 0,
  });

  final Offset tip;
  final CrewStep step;
  final double progress;

  /// 0 to 1: the cursor squashes as it clicks.
  final double press;
  final double opacity;

  /// 0 to 1: the ring spreading from a click.
  final double ripple;
}

class Spark {
  Spark({
    required this.position,
    required this.velocity,
    required this.life,
    required this.size,
    required this.color,
    this.gravity = 0,
  });

  Offset position;
  Offset velocity;
  final double life;
  final double size;
  final Color color;
  final double gravity;
  double age = 0;
}

/// Eraser crumbs and paint sparkles.
class SparkField {
  final List<Spark> sparks = [];
  final math.Random random = math.Random();

  void add(Spark s) {
    if (sparks.length < 400) sparks.add(s);
  }

  void update(double dt) {
    for (final s in sparks) {
      s.age += dt;
      s.velocity =
          s.velocity * (1 - 1.6 * dt).clamp(0.0, 1.0) +
          Offset(0, s.gravity * dt);
      s.position += s.velocity * dt;
    }
    sparks.removeWhere((s) => s.age >= s.life);
  }

  double between(double a, double b) => a + random.nextDouble() * (b - a);
}

/// Draws the image card being erased, the pieces landing on the PDF, the
/// pieces in flight and the cursors themselves.
class TransferPainter extends CustomPainter {
  TransferPainter({
    required this.layout,
    required this.plan,
    required this.time,
    required this.image,
    required this.crew,
    required this.cursors,
    required this.sparks,
    required this.clock,
    this.leftOpacity = 1,
    this.leftShift = 0,
    this.showPaintedTiles = true,
    this.chevrons = 1,
    this.chevronColor = Colors.white,
  });

  final TransferLayout layout;
  final CrewPlan plan;

  /// Position on the plan's timeline.
  final double time;
  final ui.Image? image;
  final List<CrewMember> crew;
  final List<CursorFrame> cursors;
  final SparkField sparks;

  /// Seconds since start, for small idle motions.
  final double clock;
  final double leftOpacity;
  final double leftShift;
  final bool showPaintedTiles;
  final double chevrons;

  /// The arrows between the cards; must show on the background.
  final Color chevronColor;

  static const _erasedLight = Color(0xFFF6F4F0);
  static const _erasedDark = Color(0xFFE5E1DA);

  @override
  void paint(Canvas canvas, Size size) {
    _paintChevrons(canvas);
    if (leftOpacity > 0) _paintImageCard(canvas);
    final img = image;
    if (img != null && showPaintedTiles) _paintPdfTiles(canvas, img);
    _paintSelections(canvas);
    _paintSparks(canvas);
    for (var i = 0; i < cursors.length; i++) {
      final c = cursors[i];
      if (c.opacity <= 0) continue;
      if (img != null) _paintCarriedPiece(canvas, img, i, c);
    }
    for (var i = 0; i < cursors.length; i++) {
      final c = cursors[i];
      if (c.opacity <= 0) continue;
      _paintRipple(canvas, crew[i].color, c);
      _paintCursor(canvas, size, crew[i], c);
    }
  }

  // ---- image source mapping -------------------------------------------------

  /// The part of the image shown in [content] (like BoxFit.cover).
  static Rect coverSource(ui.Image img, Size content) {
    final iw = img.width.toDouble(), ih = img.height.toDouble();
    final aspect = content.width / content.height;
    if (iw / ih > aspect) {
      final w = ih * aspect;
      return Rect.fromLTWH((iw - w) / 2, 0, w, ih);
    }
    final h = iw / aspect;
    return Rect.fromLTWH(0, (ih - h) / 2, iw, h);
  }

  static Rect _sourceFor(Rect dst, Rect content, Rect src) => Rect.fromLTWH(
    src.left + (dst.left - content.left) / content.width * src.width,
    src.top + (dst.top - content.top) / content.height * src.height,
    dst.width / content.width * src.width,
    dst.height / content.height * src.height,
  );

  // ---- left: the image being erased ----------------------------------------

  void _paintImageCard(Canvas canvas) {
    final card = layout.leftCard;
    final content = layout.leftContent;
    canvas.save();
    canvas.translate(leftShift, 0);
    if (leftOpacity < 1) {
      canvas.saveLayer(
        card.inflate(30),
        Paint()..color = Color.fromRGBO(0, 0, 0, leftOpacity),
      );
    }

    final cardShape = RRect.fromRectAndRadius(card, const Radius.circular(10));
    canvas.drawShadow(Path()..addRRect(cardShape), Colors.black, 14, false);
    canvas.drawRRect(cardShape, Paint()..color = Colors.white);

    canvas.save();
    canvas.clipRRect(
      RRect.fromRectAndRadius(content, const Radius.circular(6)),
    );
    final img = image;
    if (img != null) {
      canvas.drawImageRect(
        img,
        coverSource(img, content.size),
        content,
        Paint()..filterQuality = FilterQuality.medium,
      );
    } else {
      canvas.drawRect(content, Paint()..color = _erasedDark);
    }
    // Erased parts show a transparency checkerboard.
    for (var row = 0; row < plan.rows; row++) {
      for (var col = 0; col < plan.cols; col++) {
        final e = plan.erased(row, col, time);
        if (e <= 0) continue;
        for (final r in layout.scrubbed(layout.tile(content, row, col), e)) {
          // Slightly oversized so no image shows between erased pieces.
          _checker(canvas, r.inflate(0.5), content);
        }
      }
    }
    canvas.restore();

    if (leftOpacity < 1) canvas.restore();
    canvas.restore();
  }

  void _checker(Canvas canvas, Rect r, Rect content) {
    const cell = 7.0;
    canvas.save();
    canvas.clipRect(r);
    canvas.drawRect(r, Paint()..color = _erasedLight);
    final dark = Paint()..color = _erasedDark;
    final firstCol = ((r.left - content.left) / cell).floor();
    final firstRow = ((r.top - content.top) / cell).floor();
    for (var j = firstRow; content.top + j * cell < r.bottom; j++) {
      for (var i = firstCol; content.left + i * cell < r.right; i++) {
        if ((i + j).isEven) continue;
        canvas.drawRect(
          Rect.fromLTWH(
            content.left + i * cell,
            content.top + j * cell,
            cell,
            cell,
          ),
          dark,
        );
      }
    }
    canvas.restore();
  }

  // ---- right: pieces painted onto the PDF ----------------------------------

  void _paintPdfTiles(Canvas canvas, ui.Image img) {
    final content = layout.rightContent;
    final src = coverSource(img, content.size);
    final paint = Paint()..filterQuality = FilterQuality.medium;
    canvas.save();
    canvas.clipRRect(
      RRect.fromRectAndRadius(
        content,
        Radius.circular(layout.sheetWidth * 0.025),
      ),
    );
    for (var row = 0; row < plan.rows; row++) {
      for (var col = 0; col < plan.cols; col++) {
        final p = plan.painted(row, col, time);
        if (p <= 0) continue;
        for (final r in layout.scrubbed(layout.tile(content, row, col), p)) {
          // Slightly oversized so neighbouring pieces meet without seams.
          final dst = r.inflate(0.35);
          canvas.drawImageRect(img, _sourceFor(dst, content, src), dst, paint);
        }
      }
    }
    canvas.restore();

    // Wet-paint glow under the brushes.
    for (var i = 0; i < cursors.length; i++) {
      final c = cursors[i];
      if (c.step.move != Move.paint || c.progress >= 1) continue;
      canvas.drawCircle(
        c.tip,
        8 * layout.cursorScale,
        Paint()
          ..color = crew[i].color.withValues(alpha: 0.35)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      );
    }
  }

  /// Like a teammate's selection in a design tool: the tile each cursor
  /// is working on gets an outline in its colour.
  void _paintSelections(Canvas canvas) {
    for (var row = 0; row < cursors.length; row++) {
      final c = cursors[row];
      final move = c.step.move;
      if (move != Move.erase && move != Move.paint) continue;
      if (c.progress <= 0 || c.progress >= 1) continue;
      final content = move == Move.erase
          ? layout.leftContent.shift(Offset(leftShift, 0))
          : layout.rightContent;
      final opacity = move == Move.erase ? leftOpacity : 1.0;
      final tile = layout.tile(content, row, c.step.col).deflate(0.75);
      final color = crew[row].color;
      canvas.drawRect(
        tile,
        Paint()..color = color.withValues(alpha: 0.12 * opacity),
      );
      canvas.drawRect(
        tile,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = color.withValues(alpha: 0.95 * opacity),
      );
      // Corner handles.
      final handle = Paint()..color = Colors.white.withValues(alpha: opacity);
      final rim = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = color.withValues(alpha: opacity);
      for (final corner in [
        tile.topLeft,
        tile.topRight,
        tile.bottomLeft,
        tile.bottomRight,
      ]) {
        final r = Rect.fromCenter(center: corner, width: 4.5, height: 4.5);
        canvas.drawRect(r, handle);
        canvas.drawRect(r, rim);
      }
    }
  }

  // ---- pieces in flight ------------------------------------------------------

  void _paintCarriedPiece(Canvas canvas, ui.Image img, int row, CursorFrame c) {
    final move = c.step.move;
    if (move != Move.carry && move != Move.paint) return;
    // While painting, the carried piece is used up.
    final left = move == Move.carry ? 1.0 : 1 - c.progress;
    if (left <= 0.02) return;

    final content = layout.leftContent;
    final tile = layout.tile(content, row, c.step.col);
    final src = _sourceFor(tile, content, coverSource(img, content.size));
    final s = layout.cursorScale;
    final size = tile.size * 0.85;
    final angle = math.sin(clock * 6 + row) * 0.08 - 0.06;
    final opacity = left * c.opacity;

    canvas.save();
    canvas.translate(c.tip.dx + 8 * s, c.tip.dy + 10 * s);
    canvas.rotate(angle);
    canvas.scale(0.5 + 0.5 * left);
    final r = Offset.zero & size;
    final frame = RRect.fromRectAndRadius(
      r.inflate(1.6),
      const Radius.circular(3),
    );
    canvas.drawRRect(
      frame.shift(const Offset(0, 4)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.35 * opacity)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    canvas.drawRRect(
      frame,
      Paint()..color = Colors.white.withValues(alpha: opacity),
    );
    canvas.drawImageRect(
      img,
      src,
      r,
      Paint()
        ..color = Color.fromRGBO(0, 0, 0, opacity)
        ..filterQuality = FilterQuality.medium,
    );
    canvas.restore();
  }

  // ---- cursors -------------------------------------------------------------

  static Path _arrow(double s) => Path()
    ..moveTo(0, 0)
    ..lineTo(0, 17 * s)
    ..lineTo(4.6 * s, 12.8 * s)
    ..lineTo(7.6 * s, 19.4 * s)
    ..lineTo(10.4 * s, 18.1 * s)
    ..lineTo(7.4 * s, 11.6 * s)
    ..lineTo(13.2 * s, 11.6 * s)
    ..close();

  void _paintCursor(
    Canvas canvas,
    Size size,
    CrewMember member,
    CursorFrame c,
  ) {
    final s = layout.cursorScale * (1 - 0.18 * c.press);
    final fade = c.opacity < 1;
    if (fade) {
      canvas.saveLayer(
        Rect.fromCenter(center: c.tip, width: 200, height: 120),
        Paint()..color = Color.fromRGBO(0, 0, 0, c.opacity),
      );
    }
    canvas.save();
    canvas.translate(c.tip.dx, c.tip.dy);
    final arrow = _arrow(s);
    canvas.drawShadow(arrow, Colors.black, 3, false);
    canvas.drawPath(arrow, Paint()..color = member.color);
    canvas.drawPath(
      arrow,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..strokeJoin = StrokeJoin.round
        ..color = Colors.white,
    );

    // The tag sits to the right of the arrow, and slides over to the left
    // when the right edge of the screen gets close.
    final tag = member.tag;
    final pillWidth = tag.width + 12;
    final room = size.width - c.tip.dx - 12 * s - pillWidth;
    final flip = Curves.easeInOut.transform((1 - room / 24).clamp(0.0, 1.0));
    final pill = Rect.fromLTWH(
      12 * s + (-pillWidth - 14 * s) * flip,
      17 * s,
      pillWidth,
      tag.height + 7,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(pill, Radius.circular(pill.height / 2)),
      Paint()..color = member.color,
    );
    tag.paint(canvas, pill.topLeft + const Offset(6, 3.5));
    canvas.restore();
    if (fade) canvas.restore();
  }

  void _paintRipple(Canvas canvas, Color color, CursorFrame c) {
    final t = c.ripple;
    if (t <= 0 || t >= 1) return;
    canvas.drawCircle(
      c.tip,
      4 + 22 * Curves.easeOutCubic.transform(t),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5 * (1 - t) + 0.5
        ..color = color.withValues(alpha: 0.9 * (1 - t)),
    );
  }

  // ---- small stuff ---------------------------------------------------------

  /// Three arrows between the cards, pulsing left to right.
  void _paintChevrons(Canvas canvas) {
    if (chevrons <= 0) return;
    final x = (layout.leftCard.right + layout.rightSheet.left) / 2;
    final y = layout.rightSheet.center.dy;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (var i = 0; i < 3; i++) {
      final pulse = math.max(0.0, math.sin(clock * 5 - i * 1.0));
      paint.color = chevronColor.withValues(
        alpha: (0.12 + 0.55 * pulse) * chevrons,
      );
      final cx = x + (i - 1) * 8.0;
      canvas.drawPath(
        Path()
          ..moveTo(cx - 2.5, y - 5)
          ..lineTo(cx + 2.5, y)
          ..lineTo(cx - 2.5, y + 5),
        paint,
      );
    }
  }

  void _paintSparks(Canvas canvas) {
    final paint = Paint();
    for (final s in sparks.sparks) {
      final t = (s.age / s.life).clamp(0.0, 1.0);
      paint.color = s.color.withValues(alpha: (1 - t) * (1 - t));
      canvas.drawCircle(s.position, s.size * (1 - 0.3 * t), paint);
    }
  }

  @override
  bool shouldRepaint(TransferPainter old) => true;
}
