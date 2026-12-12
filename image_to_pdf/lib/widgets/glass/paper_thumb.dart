import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/app_palette.dart';

/// A tiny PDF: a sheet of paper with a folded corner, a title line and the
/// first image on it, like the sheet in the converting animation. With
/// more than one page, a second sheet peeks out behind.
class PaperThumb extends StatelessWidget {
  const PaperThumb({
    super.key,
    this.coverPath,
    this.pages = 1,
    this.width = 46,
  });

  /// The first image of the PDF; a PDF mark is shown without one.
  final String? coverPath;
  final int pages;
  final double width;

  /// Decoded at this width; precache with the same size.
  static const cacheWidth = 160;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final height = width * 1.3;
    final inset = width * 0.12;
    final imageTop = width * 0.27;
    const lift = 4.0; // room for the sheet behind

    final cover = coverPath;
    final Widget image = cover == null
        ? ColoredBox(
            color: palette.paperShade,
            child: Icon(
              Icons.picture_as_pdf_rounded,
              size: width * 0.36,
              color: palette.accent,
            ),
          )
        : Image.file(
            File(cover),
            fit: BoxFit.cover,
            cacheWidth: cacheWidth,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => ColoredBox(color: palette.paperShade),
          );

    return SizedBox(
      width: width + 6,
      height: height + lift,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (pages > 1)
            Positioned(
              left: 5,
              top: 0,
              width: width,
              height: height,
              child: Transform.rotate(
                angle: 0.09,
                child: CustomPaint(
                  painter: _SheetPainter(
                    paper: palette.paperShade,
                    fold: palette.paperShade,
                    shadow: false,
                  ),
                ),
              ),
            ),
          Positioned(
            left: 0,
            top: lift,
            width: width,
            height: height,
            child: CustomPaint(
              painter: _SheetPainter(
                paper: palette.paper,
                fold: palette.paperShade,
              ),
            ),
          ),
          Positioned(
            left: inset,
            top: lift + width * 0.11,
            width: width * 0.42,
            height: width * 0.06,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: palette.paperShade,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Positioned(
            left: inset,
            top: lift + imageTop,
            width: width - inset * 2,
            height: height - imageTop - inset,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: image,
            ),
          ),
        ],
      ),
    );
  }
}

class _SheetPainter extends CustomPainter {
  _SheetPainter({required this.paper, required this.fold, this.shadow = true});

  final Color paper;
  final Color fold;
  final bool shadow;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final f = w * 0.22;
    final r = Radius.circular(w * 0.07);
    final sheet = Path()
      ..moveTo(r.x, 0)
      ..lineTo(w - f, 0)
      ..lineTo(w, f)
      ..lineTo(w, h - r.y)
      ..arcToPoint(Offset(w - r.x, h), radius: r)
      ..lineTo(r.x, h)
      ..arcToPoint(Offset(0, h - r.y), radius: r)
      ..lineTo(0, r.y)
      ..arcToPoint(Offset(r.x, 0), radius: r)
      ..close();
    if (shadow) canvas.drawShadow(sheet, Colors.black, 3, false);
    canvas.drawPath(sheet, Paint()..color = paper);
    canvas.drawPath(
      Path()
        ..moveTo(w - f, 0)
        ..lineTo(w - f, f)
        ..lineTo(w, f)
        ..close(),
      Paint()..color = fold,
    );
  }

  @override
  bool shouldRepaint(_SheetPainter old) =>
      old.paper != paper || old.fold != fold || old.shadow != shadow;
}
