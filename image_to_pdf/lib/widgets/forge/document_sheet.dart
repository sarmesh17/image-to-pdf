import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/app_palette.dart';

/// A sheet of paper with a folded corner showing an image. Used by the
/// converting animation and the result screen, so the same sheet can fly
/// between them as a Hero.
class DocumentSheet extends StatelessWidget {
  const DocumentSheet({
    super.key,
    required this.width,
    this.imagePath,
    this.badgeScale = 0,
    this.badgeOpacity = 0,
  });

  final double width;
  final String? imagePath;

  /// The "PDF" stamp. Scale can go above 1 while it slams down.
  final double badgeScale;
  final double badgeOpacity;

  static double heightFor(double width) => width * 1.32;

  /// Where the image sits inside the sheet.
  static Rect contentRect(double width) {
    final pad = width * 0.08;
    return Rect.fromLTRB(pad, width * 0.2, width - pad, heightFor(width) - pad);
  }

  static Size badgeSize(double width) => Size(width * 0.38, width * 0.19);

  /// Centre of the stamp, relative to the sheet's top-left corner.
  static Offset badgeCenter(double width) {
    final size = badgeSize(width);
    final content = contentRect(width);
    return Offset(
      -width * 0.08 + size.width / 2,
      content.bottom - width * 0.3 + size.height / 2,
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final height = heightFor(width);
    final content = contentRect(width);
    final badge = badgeSize(width);
    final badgeAt = badgeCenter(width);
    final path = imagePath;

    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: PaperPainter(
                tint: palette.paper,
                shade: palette.paperShade,
              ),
            ),
          ),
          if (path != null)
            Positioned.fromRect(
              rect: content,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(width * 0.025),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 420),
                  child: Image.file(
                    File(path),
                    key: ValueKey(path),
                    fit: BoxFit.cover,
                    width: content.width,
                    height: content.height,
                    cacheWidth: 600,
                    gaplessPlayback: true,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              ),
            ),
          if (badgeOpacity > 0)
            Positioned(
              left: badgeAt.dx - badge.width / 2,
              top: badgeAt.dy - badge.height / 2,
              width: badge.width,
              height: badge.height,
              child: Opacity(
                opacity: badgeOpacity.clamp(0.0, 1.0),
                child: Transform.scale(
                  scale: badgeScale,
                  child: _PdfBadge(
                    fontSize: width * 0.1,
                    color: palette.accent,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Paper with a folded top-right corner, a soft shadow, a title line and
/// faint text rows so an empty sheet still reads as a document.
class PaperPainter extends CustomPainter {
  PaperPainter({required this.tint, required this.shade, this.blank = false});

  final Color tint;

  /// The title and text rows.
  final Color shade;

  /// Blank sheets are used for the pages stacked behind.
  final bool blank;

  static Path outline(Size size) {
    final w = size.width;
    final h = size.height;
    final f = w * 0.17;
    const r = Radius.circular(10);
    return Path()
      ..moveTo(10, 0)
      ..lineTo(w - f, 0)
      ..lineTo(w, f)
      ..lineTo(w, h - 10)
      ..arcToPoint(Offset(w - 10, h), radius: r)
      ..lineTo(10, h)
      ..arcToPoint(Offset(0, h - 10), radius: r)
      ..lineTo(0, 10)
      ..arcToPoint(const Offset(10, 0), radius: r)
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final path = outline(size);

    canvas.drawShadow(path, Colors.black, blank ? 6 : 18, false);
    canvas.drawPath(path, Paint()..color = tint);

    // Folded corner flap.
    final f = w * 0.17;
    final flap = Path()
      ..moveTo(w - f, 0)
      ..lineTo(w - f, f * 0.86)
      ..quadraticBezierTo(w - f, f, w - f * 0.86, f)
      ..lineTo(w, f)
      ..close();
    canvas.drawPath(
      flap,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
          colors: [Color(0xFFE2DDD4), Color(0xFFF7F5F1)],
        ).createShader(Rect.fromLTWH(w - f, 0, f, f)),
    );

    if (blank) return;

    final rows = Paint()..color = shade;
    final pad = w * 0.08;
    final bar = w * 0.024;
    // Title lines.
    canvas.drawRRect(
      RRect.fromLTRBR(
        pad,
        pad,
        pad + w * 0.42,
        pad + bar * 1.3,
        Radius.circular(bar),
      ),
      Paint()..color = Color.lerp(shade, Colors.black, 0.06)!,
    );
    canvas.drawRRect(
      RRect.fromLTRBR(
        pad,
        pad + bar * 2.6,
        pad + w * 0.26,
        pad + bar * 3.6,
        Radius.circular(bar),
      ),
      rows,
    );

    // Text rows under the image area.
    final content = DocumentSheet.contentRect(w);
    const widths = [0.92, 0.78, 0.86, 0.64, 0.9, 0.72, 0.84, 0.58];
    final step = w * 0.07;
    var i = 0;
    for (
      var y = content.top + step * 0.4;
      y < content.bottom - bar;
      y += step
    ) {
      final rowWidth = content.width * widths[i++ % widths.length];
      canvas.drawRRect(
        RRect.fromLTRBR(
          content.left,
          y,
          content.left + rowWidth,
          y + bar,
          Radius.circular(bar),
        ),
        rows,
      );
    }
  }

  @override
  bool shouldRepaint(PaperPainter old) =>
      old.blank != blank || old.tint != tint || old.shade != shade;
}

/// The red "PDF" stamp.
class _PdfBadge extends StatelessWidget {
  const _PdfBadge({required this.fontSize, required this.color});

  final double fontSize;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(fontSize * 0.55),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color.lerp(color, Colors.white, 0.18)!, color],
        ),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.45),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Center(
        child: Transform.rotate(
          angle: -math.pi / 90,
          child: Text(
            'PDF',
            style: TextStyle(
              color: Colors.white,
              fontSize: fontSize,
              fontWeight: FontWeight.w800,
              letterSpacing: fontSize * 0.12,
              height: 1,
            ),
          ),
        ),
      ),
    );
  }
}
