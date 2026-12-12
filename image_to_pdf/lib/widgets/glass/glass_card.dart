import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/app_palette.dart';

/// A frosted-glass panel. It blurs what is behind it, has a soft fill, a
/// rim that is bright at the top-left (where the light comes from) and a
/// shadow drawn only outside the card, so the glass never looks dirty.
/// Sinks in a little while pressed.
///
/// Put a [BackdropGroup] above many cards (a list) so the blur is done
/// once for all of them.
class GlassCard extends StatefulWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(16),
    this.radius = 22,
    this.blur = true,
    this.fill,
    this.shadowColor,
    this.semanticLabel,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final double radius;

  /// Blurs the backdrop. Not done for cards with a solid [fill].
  final bool blur;

  /// Replaces the glass with a solid gradient: the one main card on a
  /// screen.
  final Gradient? fill;

  /// Replaces the palette's shadow, e.g. with a coloured glow.
  final Color? shadowColor;
  final String? semanticLabel;

  @override
  State<GlassCard> createState() => _GlassCardState();
}

class _GlassCardState extends State<GlassCard> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final solid = widget.fill != null;

    Widget surface = CustomPaint(
      foregroundPainter: _RimPainter(
        radius: widget.radius,
        light: solid ? const Color(0x47FFFFFF) : palette.edgeLight,
        dark: solid ? const Color(0x00FFFFFF) : palette.edgeDark,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient:
              widget.fill ??
              LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [palette.glassTop, palette.glassBottom],
              ),
        ),
        child: Padding(padding: widget.padding, child: widget.child),
      ),
    );
    if (widget.blur && !solid) {
      final filter = ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18);
      surface = BackdropGroup.of(context) != null
          ? BackdropFilter.grouped(filter: filter, child: surface)
          : BackdropFilter(filter: filter, child: surface);
    }

    final card = CustomPaint(
      painter: _OuterShadowPainter(
        radius: widget.radius,
        color: widget.shadowColor ?? palette.shadow,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(widget.radius),
        child: surface,
      ),
    );

    final onTap = widget.onTap;
    if (onTap == null) return card;
    return Semantics(
      button: true,
      label: widget.semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _setPressed(true),
        onTapUp: (_) => _setPressed(false),
        onTapCancel: () => _setPressed(false),
        onTap: onTap,
        child: AnimatedScale(
          scale: _pressed ? 0.97 : 1,
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOut,
          child: card,
        ),
      ),
    );
  }
}

/// A 1px rim, bright at the top-left and fading towards the bottom-right.
class _RimPainter extends CustomPainter {
  _RimPainter({required this.radius, required this.light, required this.dark});

  final double radius;
  final Color light;
  final Color dark;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.deflate(0.5), Radius.circular(radius)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [light, dark],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_RimPainter old) =>
      old.radius != radius || old.light != light || old.dark != dark;
}

/// A soft drop shadow, cut away under the card itself: seen through the
/// glass it would darken it.
class _OuterShadowPainter extends CustomPainter {
  _OuterShadowPainter({required this.radius, required this.color});

  final double radius;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (color.a == 0) return;
    final rect = Offset.zero & size;
    final shape = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    canvas.save();
    canvas.clipPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(rect.inflate(80))
        ..addRRect(shape),
    );
    canvas.drawRRect(
      shape.shift(const Offset(0, 10)),
      Paint()
        ..color = color
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_OuterShadowPainter old) =>
      old.radius != radius || old.color != color;
}
