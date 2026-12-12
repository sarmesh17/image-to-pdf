import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/app_palette.dart';

/// How a sheet looks at one end of a flight.
@immutable
class SheetPose {
  const SheetPose(
    this.rect, {
    this.angle = 0,
    this.margin = 0,
    this.radius = 12,
    this.dim = 0,
    this.shadow = 0,
    this.opacity = 1,
  });

  /// Where the sheet is, in global coordinates.
  final Rect rect;

  /// How far it is turned about its centre, in radians.
  final double angle;

  /// White paper showing around the photo.
  final double margin;

  /// Corner radius of the paper.
  final double radius;

  /// 0 to 1: the screen's background colour laid over it, for sheets at
  /// the back of a pile.
  final double dim;

  /// 0 to 1: how much shadow it casts while resting there.
  final double shadow;

  /// A sheet that starts at 0 appears as it takes off.
  final double opacity;
}

/// Pages flying in to a screen as it opens.
@immutable
class PageArrival {
  const PageArrival(this.from, {this.onLaunch});

  /// Where each page takes off, in page order. Pages past the end take off
  /// from the last one.
  final List<SheetPose> from;

  /// Called as the sheets take off, so the screen they leave can hide its
  /// own copies in the same frame.
  final VoidCallback? onLaunch;

  SheetPose fromFor(int page) => from[math.min(page, from.length - 1)];
}

/// One photo in a [PaperFlight].
@immutable
class FlyingSheet {
  const FlyingSheet({
    required this.image,
    required this.from,
    required this.to,
    this.delay = Duration.zero,
  });

  final ImageProvider image;
  final SheetPose from;

  /// Where it lands. Asked every frame, so a target that is still moving
  /// (a list scrolling, a screen sliding in) is followed. Null keeps the
  /// last answer.
  final SheetPose? Function() to;

  /// How long it waits before taking off, so sheets leave one by one.
  final Duration delay;
}

/// Photos flying like sheets of paper from one place to another. They are
/// drawn above every screen, so they can cross from one screen to the next.
///
/// Each sheet takes off, rises towards the viewer, tilts and sways like
/// paper in the air, then settles onto its target. A sheet is gone in the
/// frame [onLanded] is called for it, so the target can show its own copy
/// without a gap and without showing two.
class PaperFlight {
  PaperFlight._();

  /// [lift]: how much bigger a sheet is at the top of its flight.
  static PaperFlight start(
    BuildContext context, {
    required List<FlyingSheet> sheets,
    Duration duration = const Duration(milliseconds: 950),
    double lift = 1.4,
    ValueChanged<int>? onLanded,
  }) {
    final flight = PaperFlight._();
    final overlay = Overlay.of(context);
    final box = overlay.context.findRenderObject();
    final origin = box is RenderBox && box.hasSize
        ? box.localToGlobal(Offset.zero)
        : Offset.zero;
    final entry = OverlayEntry(
      builder: (_) => _FlightLayer(
        sheets: sheets,
        targets: [for (final sheet in sheets) sheet.to() ?? sheet.from],
        origin: origin,
        duration: duration,
        lift: lift,
        onLanded: (i) => onLanded?.call(i),
        onDone: flight._finish,
      ),
    );
    flight._entry = entry;
    overlay.insert(entry);
    return flight;
  }

  OverlayEntry? _entry;
  final Completer<void> _done = Completer<void>();

  /// True until the last sheet has landed or the flight is cancelled.
  bool get isFlying => _entry != null;

  /// Completes when the last sheet has landed, or on [cancel].
  Future<void> get done => _done.future;

  /// Takes the sheets away at once, landed or not.
  void cancel() => _finish();

  void _finish() {
    final entry = _entry;
    if (entry == null) return;
    _entry = null;
    entry.remove();
    entry.dispose();
    _done.complete();
  }
}

/// The box [context]'s widget fills on screen, in global coordinates, or
/// null if it isn't laid out.
Rect? globalRectOf(BuildContext? context) {
  final box = context?.findRenderObject();
  if (box is! RenderBox || !box.attached || !box.hasSize) return null;
  return MatrixUtils.transformRect(
    box.getTransformTo(null),
    Offset.zero & box.size,
  );
}

/// Places that sheets take off from or land on, found by id.
class FlightSpots<K> {
  final Map<K, BuildContext> _contexts = {};

  /// Where spot [id] is on screen, or null if it isn't there.
  Rect? rectOf(K id) => globalRectOf(_contexts[id]);
}

/// Marks [child] as the spot [id] in [spots].
class FlightSpot<K> extends StatefulWidget {
  const FlightSpot({
    super.key,
    required this.spots,
    required this.id,
    required this.child,
  });

  final FlightSpots<K> spots;
  final K id;
  final Widget child;

  @override
  State<FlightSpot<K>> createState() => _FlightSpotState<K>();
}

class _FlightSpotState<K> extends State<FlightSpot<K>> {
  @override
  void initState() {
    super.initState();
    widget.spots._contexts[widget.id] = context;
  }

  @override
  void didUpdateWidget(FlightSpot<K> old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id || old.spots != widget.spots) {
      _forget(old);
      widget.spots._contexts[widget.id] = context;
    }
  }

  @override
  void dispose() {
    _forget(widget);
    super.dispose();
  }

  void _forget(FlightSpot<K> spot) {
    if (spot.spots._contexts[spot.id] == context) {
      spot.spots._contexts.remove(spot.id);
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _FlightLayer extends StatefulWidget {
  const _FlightLayer({
    required this.sheets,
    required this.targets,
    required this.origin,
    required this.duration,
    required this.lift,
    required this.onLanded,
    required this.onDone,
  });

  final List<FlyingSheet> sheets;

  /// Where each sheet lands, as first known.
  final List<SheetPose> targets;

  /// The overlay's top-left corner in global coordinates.
  final Offset origin;
  final Duration duration;
  final double lift;
  final ValueChanged<int> onLanded;
  final VoidCallback onDone;

  @override
  State<_FlightLayer> createState() => _FlightLayerState();
}

class _FlightLayerState extends State<_FlightLayer>
    with SingleTickerProviderStateMixin {
  /// Slow to leave, quick through the air, a long soft landing.
  static const _travel = Cubic(0.45, 0, 0.2, 1);

  late final List<SheetPose> _targets = List.of(widget.targets);
  late final List<bool> _landed = List.filled(widget.sheets.length, false);
  late final Duration _total =
      widget.duration +
      widget.sheets.fold(
        Duration.zero,
        (longest, sheet) => sheet.delay > longest ? sheet.delay : longest,
      );
  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: _total,
  );

  @override
  void initState() {
    super.initState();
    _clock.addListener(_tick);
    _clock.forward().whenCompleteOrCancel(widget.onDone);
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  /// 0 to 1 through sheet [i]'s own flight; below 0 it hasn't left yet.
  double _progress(int i) {
    final elapsed = _total * _clock.value - widget.sheets[i].delay;
    return elapsed.inMicroseconds / widget.duration.inMicroseconds;
  }

  void _tick() {
    for (var i = 0; i < widget.sheets.length; i++) {
      if (_landed[i]) continue;
      final to = widget.sheets[i].to();
      if (to != null) _targets[i] = to;
      if (_progress(i) >= 1) {
        _landed[i] = true;
        widget.onLanded(i);
      }
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return IgnorePointer(
      child: Stack(
        children: [
          for (var i = 0; i < widget.sheets.length; i++)
            if (!_landed[i]) ..._sheet(i, palette),
        ],
      ),
    );
  }

  /// Sheet [i] and its shadow, where they are this frame.
  List<Widget> _sheet(int i, AppPalette palette) {
    final sheet = widget.sheets[i];
    final from = sheet.from;
    final to = _targets[i];
    final t = _progress(i).clamp(0.0, 1.0);
    final s = _travel.transform(t);
    // 0 at take-off and at landing, 1 at the top of the flight.
    final air = math.sin(math.pi * t);
    final phase = 0.7 + i * 2.1;

    // The screen, and where the sheet starts and lands, in the overlay's
    // coordinates.
    final screen = (Offset.zero & MediaQuery.sizeOf(context)).shift(
      -widget.origin,
    );
    final start = from.rect.shift(-widget.origin);
    final end = to.rect.shift(-widget.origin);

    // An arc: up first, then gliding down onto the target, swaying from
    // side to side across the path like paper does. It rises less when
    // there is little room above, so it doesn't leave the screen.
    final a = start.center;
    final b = end.center;
    final d = b - a;
    final high = math.max(start.height, end.height) * widget.lift / 2;
    final headroom = math.min(a.dy, b.dy) - screen.top - high - 14;
    final up = math.min(
      math.max(70.0, d.distance * 0.5),
      // The arc rises at most 0.58 of [up] above its lower end.
      math.max(0.0, headroom) / 0.58,
    );
    // Swings out towards the side with more room, each sheet a little
    // wider than the one before.
    final roomRight = b.dx < screen.center.dx;
    final swing = (roomRight ? 1 : -1) * (10.0 + 14 * (i % 3));
    final c1 = a + Offset(d.dx * 0.15 + swing, -up);
    final c2 = b + Offset(-d.dx * 0.2 - swing * 0.5, -up * 0.5);
    final across = d.distance < 1
        ? const Offset(1, 0)
        : Offset(-d.dy, d.dx) / d.distance;
    final center =
        _cubic(a, c1, c2, b, s) +
        across * (math.sin(t * math.pi * 2.6 + phase) * 10 * air);

    // Bigger in the air, as if nearer to the eye.
    final grow = 1 + (widget.lift - 1) * math.pow(air, 1.2).toDouble();
    final size = Size.lerp(from.rect.size, to.rect.size, s)! * grow;
    final angle =
        _lerp(from.angle, to.angle, s) +
        math.sin(t * math.pi * 2.2 + phase) * 0.16 * air;
    final tiltX = math.sin(t * math.pi * 1.4 + phase + 1.3) * 0.3 * air;
    final tiltY = math.sin(t * math.pi * 1.8 + phase) * 0.55 * air;

    // Kept on screen, corners and all as it turns and tilts, unless it
    // starts or lands partly off it.
    final free = Rect.fromCenter(
      center: center,
      width: size.width,
      height: size.height,
    );
    final reach = _turned(free, angle).inflate(0.04 * air * size.longestSide);
    final room = screen
        .deflate(6)
        .expandToInclude(_turned(start, from.angle))
        .expandToInclude(_turned(end, to.angle));
    final rect = free.shift(_into(reach, room));

    final look = Curves.easeInOut.transform(t);
    final radius = _lerp(from.radius, to.radius, look);
    final opacity = _lerp(
      from.opacity,
      to.opacity,
      Curves.easeOut.transform((t / 0.2).clamp(0.0, 1.0)),
    ).clamp(0.0, 1.0);
    final shadow =
        math.max(
          _lerp(from.shadow, to.shadow, s),
          math.pow(air, 0.6).toDouble(),
        ) *
        opacity;
    final ink = palette.isDark ? Colors.black : const Color(0xFF4A3020);

    return [
      // A soft shadow on the ground below: further off and more spread
      // out the higher the sheet is. Its core stays hidden under the sheet.
      if (shadow > 0.01)
        Positioned.fromRect(
          rect: Rect.fromCenter(
            center: rect.center + Offset(2 + 3 * air, 4 + 14 * air),
            width: rect.width * 0.92,
            height: rect.height * 0.92,
          ),
          child: Transform.rotate(
            angle: angle,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(radius),
                boxShadow: [
                  BoxShadow(
                    color: ink.withValues(
                      alpha:
                          (palette.isDark ? 0.42 : 0.16) *
                          shadow *
                          (1 - 0.3 * air),
                    ),
                    blurRadius: 12 + 22 * air,
                  ),
                ],
              ),
            ),
          ),
        ),
      Positioned.fromRect(
        rect: rect,
        child: Opacity(
          opacity: opacity,
          child: Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.0014)
              ..rotateZ(angle)
              ..rotateX(tiltX)
              ..rotateY(tiltY),
            child: _Paper(
              image: sheet.image,
              margin: _lerp(from.margin, to.margin, look),
              radius: radius,
              dim: _lerp(from.dim, to.dim, look),
              gloss: 0.28 * air,
              tilt: tiltY,
              palette: palette,
            ),
          ),
        ),
      ),
    ];
  }
}

/// A photo printed on paper, with a sheen that moves as it tilts.
class _Paper extends StatelessWidget {
  const _Paper({
    required this.image,
    required this.margin,
    required this.radius,
    required this.dim,
    required this.gloss,
    required this.tilt,
    required this.palette,
  });

  final ImageProvider image;
  final double margin;
  final double radius;
  final double dim;
  final double gloss;
  final double tilt;
  final AppPalette palette;

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(radius);
    return DecoratedBox(
      // With no margin there is no paper to see; keeping it out stops a
      // white rim showing round the photo's corners.
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: (margin / 2).clamp(0.0, 1.0)),
        borderRadius: shape,
      ),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: shape,
          gradient: LinearGradient(
            begin: Alignment(-1 - tilt * 1.6, -1),
            end: Alignment(1 - tilt * 1.6, 1),
            colors: [
              Colors.white.withValues(alpha: gloss),
              Colors.white.withValues(alpha: 0),
              Colors.black.withValues(alpha: gloss * 0.35),
            ],
            stops: const [0, 0.55, 1],
          ),
        ),
        child: Padding(
          padding: EdgeInsets.all(margin),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(
              math.max(0, radius - margin * 0.67),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(color: palette.paperShade),
                Image(
                  image: image,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  filterQuality: FilterQuality.medium,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
                if (dim > 0)
                  ColoredBox(
                    color: palette.backgroundBottom.withValues(
                      alpha: dim.clamp(0.0, 1.0),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

double _lerp(double a, double b, double t) => a + (b - a) * t;

/// The box [rect] covers when turned [angle] about its centre.
Rect _turned(Rect rect, double angle) {
  final cos = math.cos(angle).abs();
  final sin = math.sin(angle).abs();
  return Rect.fromCenter(
    center: rect.center,
    width: rect.width * cos + rect.height * sin,
    height: rect.width * sin + rect.height * cos,
  );
}

/// The least move that puts [rect] inside [room], on each axis it fits on.
Offset _into(Rect rect, Rect room) {
  double move(double low, double high, double min, double max) {
    if (high - low > max - min) return 0;
    if (low < min) return min - low;
    if (high > max) return max - high;
    return 0;
  }

  return Offset(
    move(rect.left, rect.right, room.left, room.right),
    move(rect.top, rect.bottom, room.top, room.bottom),
  );
}

Offset _cubic(Offset a, Offset c1, Offset c2, Offset b, double t) {
  final u = 1 - t;
  return a * (u * u * u) +
      c1 * (3 * u * u * t) +
      c2 * (3 * u * t * t) +
      b * (t * t * t);
}
