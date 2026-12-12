import 'package:flutter/material.dart';

/// Fades its child in and slides it up into place, once, [delay] after it
/// first appears. Shown at once when the phone asks for less motion.
class Entrance extends StatefulWidget {
  const Entrance({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.offset = 18,
  });

  final Widget child;
  final Duration delay;

  /// How far below its place it starts, in logical pixels.
  final double offset;

  @override
  State<Entrance> createState() => _EntranceState();
}

class _EntranceState extends State<Entrance>
    with SingleTickerProviderStateMixin {
  static const _duration = Duration(milliseconds: 480);

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.delay + _duration,
  );
  late final Animation<double> _shown = CurvedAnimation(
    parent: _controller,
    curve: Interval(
      widget.delay.inMicroseconds / (widget.delay + _duration).inMicroseconds,
      1,
      curve: Curves.easeOutCubic,
    ),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller.isAnimating || _controller.isCompleted) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _shown,
      builder: (_, child) => Opacity(
        opacity: _shown.value,
        child: Transform.translate(
          offset: Offset(0, widget.offset * (1 - _shown.value)),
          child: child,
        ),
      ),
      child: widget.child,
    );
  }
}
