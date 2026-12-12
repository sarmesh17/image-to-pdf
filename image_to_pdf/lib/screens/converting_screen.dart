import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../core/app_palette.dart';
import '../models/pdf_options.dart';
import '../services/pdf_service.dart';
import '../widgets/flight/paper_flight.dart';
import '../widgets/forge/document_sheet.dart';
import '../widgets/forge/forge_painters.dart';
import '../widgets/transfer/transfer_painter.dart';
import '../widgets/transfer/transfer_plan.dart';
import 'result_screen.dart';

/// Makes the PDF file, reporting progress from 0 to 1 as it goes.
typedef PdfMaker =
    Future<File> Function(void Function(double progress) onProgress);

/// Makes the PDF while a crew of cursors moves the first image into it.
///
/// The first image sits on the left, a blank PDF on the right, with up to
/// three more pages stacked behind each. Coming from the editor, the first
/// pages fly in like sheets of paper and land on that pile, the first page
/// last, on top; the crew waits for them. Six named cursors fly in, each
/// takes one strip of the image and, tile by tile, scrubs it off the left
/// (leaving a transparency checkerboard), carries the piece across and
/// paints it onto the PDF. When the last piece lands they gather on the
/// PDF and click it: the "PDF" stamp lands, the image card fades, the PDF
/// moves to the centre, the cursors fly off and a check mark draws. Then
/// the sheet flies to the result screen as a Hero.
///
/// The animation follows the real progress and never runs ahead of it,
/// but is paced so even a 1-page PDF gets the whole show.
///
/// Pops with an error message if the PDF could not be made.
class ConvertingScreen extends StatefulWidget {
  const ConvertingScreen({
    super.key,
    required this.imagePaths,
    required this.fileName,
    required this.options,
    this.arrival,
    this.pdfMaker,
  });

  final List<String> imagePaths;
  final String fileName;
  final PdfOptions options;

  /// The first pages flying in from the editor; null shows the pile at once.
  final PageArrival? arrival;

  /// Replaces the real PDF builder in tests.
  @visibleForTesting
  final PdfMaker? pdfMaker;

  static Route<String?> route({
    required List<String> imagePaths,
    required String fileName,
    required PdfOptions options,
    PageArrival? arrival,
    PdfMaker? pdfMaker,
  }) {
    return PageRouteBuilder<String?>(
      transitionDuration: const Duration(milliseconds: 500),
      reverseTransitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (_, _, _) => ConvertingScreen(
        imagePaths: imagePaths,
        fileName: fileName,
        options: options,
        arrival: arrival,
        pdfMaker: pdfMaker,
      ),
      transitionsBuilder: (_, animation, _, child) => FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
        child: child,
      ),
    );
  }

  @override
  State<ConvertingScreen> createState() => _ConvertingScreenState();
}

class _ConvertingScreenState extends State<ConvertingScreen>
    with TickerProviderStateMixin {
  /// The image is cut into rows (one per cursor) and columns.
  static const _rows = 6;
  static const _cols = 3;

  /// Most pages shown stacked behind the image and the PDF.
  static const _maxStack = 3;

  /// Most pages that fly in from the editor; the rest of the pile fades in.
  static const _maxFlying = 3;

  /// Intro value from which the crew starts working.
  static const _startAt = 0.5;

  // Finale moments, as fractions of the outro.
  static const _clickFrom = 0.02;
  static const _clickGap = 0.025;
  static const _badgeFrom = 0.24;
  static const _badgeTo = 0.38;
  static const _stampAt = 0.34; // the stamp hits the paper
  static const _readyAt = 0.3;
  static const _leftFadeFrom = 0.3;
  static const _leftFadeTo = 0.55;
  static const _moveFrom = 0.36;
  static const _moveTo = 0.66;
  static const _leaveFrom = 0.38;
  static const _leaveTo = 0.62;
  static const _checkFrom = 0.62;
  static const _checkTo = 0.86;

  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );
  late final AnimationController _ambient = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 16),
  )..repeat();
  late final AnimationController _outro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );
  late final Ticker _ticker = createTicker(_onTick);

  final CrewPlan _plan = CrewPlan(rows: _rows, cols: _cols);
  final List<CrewMember> _crew = CrewMember.defaults();
  final SparkField _sparks = SparkField();
  final List<bool> _rowDoneSeen = List.filled(_rows, false);
  List<CursorFrame> _cursors = const [];
  TransferLayout? _layout;

  ui.Image? _image;
  ImageStream? _imageStream;
  ImageStreamListener? _imageListener;

  late final int _pageCount = widget.imagePaths.length;
  late double _secondsToFill;
  bool _reduceMotion = false;
  bool _started = false;

  double _real = 0; // real progress from the PDF worker
  double _shown = 0; // what the animation shows; never ahead of _real
  File? _file;
  Duration _lastTick = Duration.zero;
  double _clock = 0;
  double _lastTime = 0;
  bool _outroStarted = false;
  bool _stamped = false;
  bool _checked = false;
  bool _leaving = false;

  final GlobalKey _stageKey = GlobalKey();

  /// True when the pile arrives by flight instead of sliding in.
  bool _flownIn = false;

  /// Places in the pile (0 is the first page, on top) whose sheet is still
  /// in the air. The crew waits until all have landed.
  final Set<int> _waiting = {};
  PaperFlight? _flight;

  /// Clock time the last sheet landed.
  double? _arrivedAt;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    assert(_crew.length >= _rows);
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    _secondsToFill = _reduceMotion ? 1.2 : 5.6;
    if (_reduceMotion) _intro.value = 1;
    _intro.forward();
    final arrival = widget.arrival;
    if (arrival != null && !_reduceMotion) {
      _flownIn = true;
      _waiting.addAll([
        for (var k = 0; k < math.min(_pageCount, _maxFlying); k++) k,
      ]);
      // The pile has to be laid out before the sheets can aim at it.
      SchedulerBinding.instance.addPostFrameCallback((_) => _launch(arrival));
    }
    _loadImage();
    _ticker.start();
    HapticFeedback.lightImpact();
    _convert();
  }

  @override
  void dispose() {
    _flight?.cancel();
    _ticker.dispose();
    _intro.dispose();
    _ambient.dispose();
    _outro.dispose();
    final listener = _imageListener;
    if (listener != null) _imageStream?.removeListener(listener);
    _image?.dispose();
    for (final member in _crew) {
      member.dispose();
    }
    super.dispose();
  }

  /// The painter needs the first image as a ui.Image to cut it into tiles.
  /// The editor has usually decoded it at this size already.
  void _loadImage() {
    final provider = ResizeImage(
      FileImage(File(widget.imagePaths.first)),
      width: 600,
    );
    final stream = provider.resolve(createLocalImageConfiguration(context));
    final listener = ImageStreamListener(
      (info, _) {
        if (!mounted) {
          info.dispose();
          return;
        }
        _image?.dispose();
        _image = info.image;
      },
      // Without the image the crew still works on a plain card.
      onError: (_, _) {},
    );
    _imageStream = stream;
    _imageListener = listener;
    stream.addListener(listener);
  }

  /// Flies the first pages from the editor onto the pile: the back of the
  /// pile lands first and the first page last, on top.
  void _launch(PageArrival arrival) {
    if (!mounted) return;
    final order = _waiting.toList()..sort((a, b) => b.compareTo(a));
    _flight = PaperFlight.start(
      context,
      sheets: [
        for (final (n, k) in order.indexed)
          FlyingSheet(
            // The sizes the pile itself shows, decoded by the editor.
            image: ResizeImage(
              FileImage(File(widget.imagePaths[k])),
              width: k == 0 ? 600 : 200,
            ),
            from: arrival.fromFor(k),
            to: () => _pilePose(k),
            delay: Duration(milliseconds: 120 * n),
          ),
      ],
      duration: const Duration(milliseconds: 950),
      lift: 1.15,
      onLanded: (n) {
        if (!mounted) return;
        HapticFeedback.selectionClick();
        setState(() {
          _waiting.remove(order[n]);
          if (_waiting.isEmpty) _arrivedAt = _clock;
        });
      },
    );
    arrival.onLaunch?.call();
  }

  /// Place [k] of the pile on screen: 0 is the image card, the others peek
  /// out behind it.
  SheetPose? _pilePose(int k) {
    final l = _layout;
    final stage = _stageKey.currentContext?.findRenderObject();
    if (l == null || stage is! RenderBox || !stage.hasSize) return null;
    return SheetPose(
      l.leftCard.shift(
        stage.localToGlobal(Offset.zero) + Offset(-6.0 * k, -6.0 * k),
      ),
      angle: -0.035 * k,
      margin: TransferLayout.border,
      radius: 10,
      dim: 0.14 * k,
      shadow: 1,
    );
  }

  Future<void> _convert() async {
    try {
      void onProgress(double p) => _real = math.max(_real, p);
      final file =
          await (widget.pdfMaker?.call(onProgress) ??
              PdfService.createPdf(
                imagePaths: widget.imagePaths,
                fileName: widget.fileName,
                options: widget.options,
                onProgress: onProgress,
              ));
      _file = file;
      _real = 1;
    } catch (e) {
      if (!mounted) return;
      Navigator.of(context).pop('Could not create the PDF. $e');
    }
  }

  /// Position on the crew's plan.
  double get _time => _shown * _plan.length;

  double get _u => _outroStarted ? _outro.value : 0.0;

  // ---- frame loop ----------------------------------------------------------

  void _onTick(Duration elapsed) {
    final dt = ((elapsed - _lastTick).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _lastTick = elapsed;
    _clock += dt;

    if (_intro.value >= _startAt && _waiting.isEmpty) {
      _shown = math.min(_real, _shown + dt / _secondsToFill);
    }

    final t = _time;
    for (var row = 0; row < _rows; row++) {
      if (!_rowDoneSeen[row] && _plan.rowDone(row, t)) {
        _rowDoneSeen[row] = true;
        HapticFeedback.selectionClick();
      }
    }
    if (!_reduceMotion) _emitWork(t - _lastTime);
    _lastTime = t;

    if (!_outroStarted && _shown >= 1 && _file != null) {
      _outroStarted = true;
      _outro.forward().whenComplete(_goToResult);
    }
    _fireOutroMoments();

    _sparks.update(dt);
    setState(() {});
  }

  void _fireOutroMoments() {
    final u = _u;
    if (!_stamped && u >= _stampAt) {
      _stamped = true;
      HapticFeedback.heavyImpact();
    }
    if (!_checked && u >= _checkFrom + 0.05) {
      _checked = true;
      HapticFeedback.mediumImpact();
    }
  }

  void _goToResult() {
    final file = _file;
    if (!mounted || _leaving || file == null) return;
    _leaving = true;
    Navigator.of(context).pushReplacement(
      ResultScreen.route(
        file: file,
        pageCount: _pageCount,
        coverPath: widget.imagePaths.first,
      ),
    );
  }

  // ---- cursors -------------------------------------------------------------

  CursorFrame _cursorFrame(TransferLayout l, int row, double t, double u) {
    final step = _plan.stepAt(row, t);
    final p = step.progress(t);
    final s = l.cursorScale;
    Rect left(int col) => l.tile(l.leftContent, row, col);
    Rect right(int col) => l.tile(l.rightContent, row, col);
    // A little up-and-down while scrubbing, like rubbing with an eraser.
    final rub = _reduceMotion
        ? Offset.zero
        : Offset(0, math.sin(p * math.pi * 10) * 2.2 * s);

    Offset tip;
    switch (step.move) {
      case Move.enter:
        tip = Offset.lerp(
          l.spawnPoint(row, _rows),
          l.scrub(left(_plan.firstCol(row)), 0),
          _ease(Curves.easeOutCubic, p),
        )!;
      case Move.erase:
        tip = l.scrub(left(step.col), p) + rub;
      case Move.carry:
        // Over the top, holding the piece.
        final a = l.scrub(left(step.col), 1);
        final b = l.scrub(right(step.col), 0);
        final control = Offset(
          (a.dx + b.dx) / 2,
          math.min(a.dy, b.dy) - l.sheetHeight * 0.2,
        );
        tip = quadratic(a, control, b, _ease(Curves.easeInOutCubic, p));
      case Move.paint:
        tip = l.scrub(right(step.col), p) + rub;
      case Move.back:
        // Back underneath, empty-handed.
        final a = l.scrub(right(step.col), 1);
        final b = l.scrub(left(step.next), 0);
        final control = Offset(
          (a.dx + b.dx) / 2,
          math.max(a.dy, b.dy) + l.sheetHeight * 0.12,
        );
        tip = quadratic(a, control, b, _ease(Curves.easeInOutCubic, p));
      case Move.gather:
        tip = Offset.lerp(
          l.scrub(right(step.col), 1),
          l.gatherPoint(row, _rows),
          _ease(Curves.easeInOutCubic, p),
        )!;
    }

    // Hands are never perfectly still.
    if (!_reduceMotion) {
      final idle = step.move == Move.gather ? 3.0 : 1.2;
      tip +=
          Offset(
            math.sin(_clock * 1.9 + row * 1.3),
            math.cos(_clock * 2.3 + row * 0.7),
          ) *
          idle;
    }

    var press = 0.0;
    var ripple = 0.0;
    var opacity = 1.0;
    if (u > 0) {
      // Everyone clicks the PDF, one after another.
      final clickAt = _clickFrom + row * _clickGap;
      press = (1 - (u - clickAt).abs() / 0.02).clamp(0.0, 1.0);
      ripple = u > clickAt ? ((u - clickAt) / 0.14).clamp(0.0, 1.0) : 0.0;

      // Then they fly off, away from the PDF.
      final from = _leaveFrom + row * 0.02;
      final leave = _interval(u, from, _leaveTo, Curves.easeInCubic);
      if (leave > 0) {
        final away = tip - l.rightSheet.center;
        final dir = away.distance < 1
            ? const Offset(1, -1)
            : away / away.distance;
        tip += dir * l.stage.longestSide * 0.7 * leave;
        opacity = 1 - _interval(u, from + 0.1, _leaveTo);
      }
    }

    return CursorFrame(
      tip: tip,
      step: step,
      progress: p,
      press: press,
      ripple: ripple,
      opacity: opacity,
    );
  }

  // ---- particles -----------------------------------------------------------

  /// How many to emit for [amount] on average.
  int _count(double amount) {
    final whole = amount.floor();
    return whole + (_sparks.random.nextDouble() < amount - whole ? 1 : 0);
  }

  /// Crumbs fall off the eraser; paint sparkles off the brush. Tied to how
  /// far the plan moved, so nothing is emitted while the crew waits.
  void _emitWork(double advanced) {
    if (advanced <= 0) return;
    final rnd = _sparks;
    final s = _layout?.cursorScale ?? 1;
    for (var row = 0; row < _cursors.length; row++) {
      final c = _cursors[row];
      if (c.progress <= 0 || c.progress >= 1) continue;
      if (c.step.move == Move.erase) {
        for (var i = 0, n = _count(advanced * 22); i < n; i++) {
          rnd.add(
            Spark(
              position:
                  c.tip +
                  Offset(rnd.between(-3, 3) * s, rnd.between(-2, 4) * s),
              velocity: Offset(rnd.between(-60, 60), rnd.between(-110, -30)),
              life: rnd.between(0.5, 0.95),
              size: rnd.between(1, 2.2),
              color: const [
                Colors.white,
                Color(0xFFDAD4CA),
                Color(0xFFB9B1A4),
              ][rnd.random.nextInt(3)],
              gravity: 560,
            ),
          );
        }
      } else if (c.step.move == Move.paint) {
        for (var i = 0, n = _count(advanced * 18); i < n; i++) {
          final a = rnd.between(0, 2 * math.pi);
          final speed = rnd.between(25, 90);
          rnd.add(
            Spark(
              position: c.tip,
              velocity: Offset(math.cos(a), math.sin(a)) * speed,
              life: rnd.between(0.35, 0.75),
              size: rnd.between(0.9, 1.9),
              color: rnd.random.nextBool() ? _crew[row].color : Colors.white,
              gravity: -30,
            ),
          );
        }
      }
    }
  }

  // ---- helpers -------------------------------------------------------------

  double _interval(double value, double begin, double end, [Curve? curve]) {
    final t = ((value - begin) / (end - begin)).clamp(0.0, 1.0);
    return curve == null ? t : curve.transform(t);
  }

  /// The PDF stamp slams down past its size, then settles.
  (double scale, double opacity) _badge(double u) {
    final s = _interval(u, _badgeFrom, _badgeTo);
    if (s <= 0) return (0, 0);
    final scale = s < 0.7
        ? _lerp(2.8, 0.9, _ease(Curves.easeInCubic, s / 0.7))
        : _lerp(0.9, 1.0, _ease(Curves.easeOutBack, (s - 0.7) / 0.3));
    return (scale, (s * 3).clamp(0.0, 1.0));
  }

  String get _label {
    if (_waiting.isNotEmpty) {
      return _pageCount > 1 ? 'Gathering your pages' : 'Picking up your image';
    }
    if (_outroStarted && _outro.value >= _readyAt) return 'Your PDF is ready';
    final t = _time;
    if (_plan.stepAt(0, t).move == Move.enter) return 'Calling in the crew';
    if (!_plan.rowDone(_rows - 1, t)) return 'Moving your image into the PDF';
    return _pageCount > 1 ? 'Binding $_pageCount pages' : 'Finishing your PDF';
  }

  // ---- build ---------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final u = _u;
    final palette = AppPalette.of(context);
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: palette.backgroundBottom,
        body: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: AuroraPainter(
                  palette: palette,
                  t: _ambient.value,
                  energy:
                      _interval(u, 0.25, 0.45, Curves.easeOut) -
                      _interval(u, 0.65, 1.0),
                ),
              ),
            ),
            SafeArea(
              child: Column(
                children: [
                  Expanded(
                    child: LayoutBuilder(
                      builder: (_, constraints) =>
                          _buildStage(constraints.biggest, palette),
                    ),
                  ),
                  _buildInfo(palette),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStage(Size stage, AppPalette palette) {
    var l = _layout;
    if (l == null || l.stage != stage) {
      l = _layout = TransferLayout(stage, rows: _rows, cols: _cols);
    }
    final u = _u;
    final t = _time;
    _cursors = [
      for (var row = 0; row < _rows; row++) _cursorFrame(l, row, t, u),
    ];

    // Cards slide in from the sides. A pile that flies in doesn't slide:
    // each card shows as its sheet lands, and the rest fade in after.
    final intro = _ease(Curves.easeOutCubic, _intro.value);
    final slide = (1 - intro) * 48;
    final leftSlide = _flownIn ? 0.0 : slide;
    final leftFade =
        1 - _interval(u, _leftFadeFrom, _leftFadeTo, Curves.easeIn);
    final arrivedAt = _arrivedAt;
    final settled = !_flownIn
        ? intro
        : arrivedAt == null
        ? 0.0
        : _ease(Curves.easeOut, (_clock - arrivedAt) / 0.35);
    double cardOpacity(int k) {
      if (_flownIn && k < _maxFlying) {
        return _waiting.contains(k) ? 0 : leftFade;
      }
      return settled * leftFade;
    }

    final leftOpacity = cardOpacity(0);

    // In the finale the PDF moves to the middle and grows.
    final move = _interval(u, _moveFrom, _moveTo, Curves.easeInOutCubic);
    final center = stage.center(Offset.zero);
    final sheetCenter = Offset.lerp(l.rightSheet.center, center, move)!;
    final sheetScale = _lerp(1, 1.3, move);
    final w = l.sheetWidth;
    final h = l.sheetHeight;
    final half = Offset(w / 2, h / 2);
    final cornerAt = sheetCenter + half * sheetScale;
    final checkSize = w * 0.3;
    final (badgeScale, badgeOpacity) = _badge(u);

    final stacked = math.min(_pageCount - 1, _maxStack);
    final captionTop = math.max(l.leftCard.bottom, l.rightSheet.bottom) + 16;
    final captionStyle = TextStyle(
      color: palette.textFaint,
      fontSize: 11,
      fontWeight: FontWeight.w700,
      letterSpacing: 1.4,
    );

    return Stack(
      key: _stageKey,
      clipBehavior: Clip.none,
      children: [
        // The other images, stacked behind the first one.
        for (var k = stacked; k >= 1; k--)
          Positioned.fromRect(
            rect: l.leftCard.shift(Offset(-6.0 * k - leftSlide, -6.0 * k)),
            child: Opacity(
              opacity: cardOpacity(k),
              child: Transform.rotate(
                angle: -0.035 * k,
                child: _BackCard(path: widget.imagePaths[k], dim: 0.14 * k),
              ),
            ),
          ),

        // The PDF, with its other pages behind it.
        Positioned.fromRect(
          rect: l.rightSheet,
          child: Transform.translate(
            offset: sheetCenter - l.rightSheet.center + Offset(slide, 0),
            child: Transform.scale(
              scale: sheetScale,
              child: Opacity(
                opacity: intro,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    for (var k = stacked; k >= 1; k--)
                      Positioned(
                        left: 6.0 * k,
                        top: -6.0 * k,
                        width: w,
                        height: h,
                        child: Transform.rotate(
                          angle: 0.03 * k,
                          child: CustomPaint(
                            painter: PaperPainter(
                              blank: true,
                              tint: Color.lerp(
                                palette.paper,
                                palette.paperShade,
                                0.25 + 0.2 * k,
                              )!,
                              shade: palette.paperShade,
                            ),
                          ),
                        ),
                      ),
                    Hero(
                      tag: ResultScreen.heroTag,
                      child: DocumentSheet(
                        width: w,
                        // Painted piece by piece until the finale; from
                        // then on the sheet shows the real image.
                        imagePath: _outroStarted
                            ? widget.imagePaths.first
                            : null,
                        badgeScale: badgeScale,
                        badgeOpacity: badgeOpacity,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),

        // The image card, the painted pieces, the crew and their crumbs.
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(
              painter: TransferPainter(
                layout: l,
                plan: _plan,
                time: t,
                image: _image,
                crew: _crew,
                cursors: _cursors,
                sparks: _sparks,
                clock: _clock,
                leftOpacity: leftOpacity,
                leftShift: -leftSlide,
                showPaintedTiles: u < _badgeFrom,
                chevrons: intro * leftFade,
                chevronColor: palette.text,
              ),
            ),
          ),
        ),
        Positioned(
          left: cornerAt.dx - checkSize * 0.65,
          top: cornerAt.dy - checkSize * 0.65,
          width: checkSize,
          height: checkSize,
          child: CustomPaint(
            painter: CheckPainter(
              _interval(u, _checkFrom, _checkTo),
              color: palette.success,
            ),
          ),
        ),

        // Captions.
        Positioned(
          left: l.leftCard.left - leftSlide,
          width: l.leftCard.width,
          top: captionTop,
          child: Opacity(
            opacity: settled * leftFade,
            child: Text(
              _pageCount == 1 ? 'YOUR IMAGE' : '$_pageCount IMAGES',
              textAlign: TextAlign.center,
              style: captionStyle,
            ),
          ),
        ),
        Positioned(
          left: l.rightSheet.left + slide,
          width: l.rightSheet.width,
          top: captionTop,
          child: Opacity(
            opacity: intro * (1 - _interval(u, _moveFrom - 0.06, _moveFrom)),
            child: Text(
              'PDF',
              textAlign: TextAlign.center,
              style: captionStyle,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildInfo(AppPalette palette) {
    final percent = (_shown * 100).floor();
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text.rich(
            TextSpan(
              children: [
                TextSpan(text: '$percent'),
                TextSpan(
                  text: '%',
                  style: TextStyle(fontSize: 22, color: palette.textFaint),
                ),
              ],
            ),
            style: TextStyle(
              color: palette.text,
              fontSize: 48,
              fontWeight: FontWeight.w700,
              letterSpacing: -1,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 24,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 350),
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween(
                    begin: const Offset(0, 0.5),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              ),
              child: Text(
                _label,
                key: ValueKey(_label),
                style: TextStyle(
                  color: palette.textSoft,
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          _ProgressBar(value: _shown),
          const SizedBox(height: 12),
          Text(
            '$_pageCount ${_pageCount == 1 ? 'page' : 'pages'} · '
            '${widget.options.pageSize.label}',
            style: TextStyle(color: palette.textFaint, fontSize: 13),
          ),
        ],
      ),
    );
  }
}

double _lerp(double a, double b, double t) => a + (b - a) * t;

/// Curve.transform asserts 0 <= t <= 1; float math can land on 1.0000000002.
double _ease(Curve curve, double t) => curve.transform(t.clamp(0.0, 1.0));

/// One of the other images, peeking out from behind the first.
class _BackCard extends StatelessWidget {
  const _BackCard({required this.path, required this.dim});

  final String path;

  /// 0 to 1: fades more into the background the further back it is.
  final double dim;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Container(
      padding: const EdgeInsets.all(TransferLayout.border),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        boxShadow: const [
          BoxShadow(
            color: Color(0x4D000000),
            blurRadius: 12,
            offset: Offset(0, 6),
          ),
        ],
      ),
      foregroundDecoration: BoxDecoration(
        color: palette.backgroundBottom.withValues(alpha: dim.clamp(0.0, 1.0)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: Image.file(
          File(path),
          fit: BoxFit.cover,
          cacheWidth: 200,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => ColoredBox(color: palette.paperShade),
        ),
      ),
    );
  }
}

/// A slim bar in the highlight colour under the label.
class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.value});

  final double value;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return SizedBox(
      width: 180,
      height: 4,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: palette.text.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(2),
        ),
        child: Align(
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: value.clamp(0.0, 1.0),
            heightFactor: 1,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: const BorderRadius.all(Radius.circular(2)),
                color: palette.accent,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
