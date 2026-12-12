import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_palette.dart';
import '../models/pdf_options.dart';
import '../services/image_service.dart';
import '../services/pdf_service.dart';
import '../widgets/flight/paper_flight.dart';
import '../widgets/glass/glass_background.dart';
import '../widgets/glass/glass_card.dart';
import '../widgets/glass/glass_icon_button.dart';
import '../widgets/glass/hero_button.dart';
import 'converting_screen.dart';

/// Review the picked images, reorder or remove them, choose page settings,
/// then create the PDF.
///
/// New photos fly in like sheets of paper and land on their pages, and on
/// Create PDF the first pages fly off into the converting animation.
class EditorScreen extends StatefulWidget {
  const EditorScreen({
    super.key,
    required this.initialPaths,
    this.arrival,
    this.pdfMaker,
  });

  final List<String> initialPaths;

  /// The photos flying in as the screen opens; null shows them at once.
  final PageArrival? arrival;

  /// Replaces the real PDF builder in tests.
  @visibleForTesting
  final PdfMaker? pdfMaker;

  /// Most photos that fly at once; the rest just appear.
  static const maxFlying = 3;

  /// Fades in when photos fly in, so the photos are what moves.
  static Route<void> route(List<String> paths, {PageArrival? arrival}) {
    final screen = EditorScreen(initialPaths: paths, arrival: arrival);
    if (arrival == null) return MaterialPageRoute<void>(builder: (_) => screen);
    return PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 450),
      reverseTransitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (_, _, _) => screen,
      transitionsBuilder: (_, animation, _, child) => FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
        child: child,
      ),
    );
  }

  /// A page's photo at thumbnail size, as the page list shows it.
  static ImageProvider thumbImage(String path) =>
      ResizeImage(FileImage(File(path)), width: 200);

  /// Decodes [paths] at thumbnail size, so flying photos are never blank.
  /// Waits at most 400 ms.
  static Future<void> warmUp(BuildContext context, Iterable<String> paths) {
    return Future.wait([
      for (final path in paths) precacheImage(thumbImage(path), context),
    ]).timeout(const Duration(milliseconds: 400), onTimeout: () => const []);
  }

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

/// One page in the editor. [id] stays the same while the page is moved,
/// so the reorder animation tracks it even if the same image is added twice.
class _Page {
  _Page(this.path) : id = _nextId++;
  static int _nextId = 0;
  final int id;
  final String path;
}

class _EditorScreenState extends State<EditorScreen> {
  late final List<_Page> _pages = widget.initialPaths.map(_Page.new).toList();
  late final TextEditingController _name = TextEditingController(
    text: PdfService.defaultName(),
  );
  PdfOptions _options = const PdfOptions();

  final ScrollController _scroll = ScrollController();
  final FlightSpots<int> _thumbs = FlightSpots<int>();
  final GlobalKey _listKey = GlobalKey();
  final GlobalKey _cameraKey = GlobalKey();
  final GlobalKey _galleryKey = GlobalKey();
  final GlobalKey _createKey = GlobalKey();
  final List<PaperFlight> _flights = [];

  /// Pages whose photo is still flying in: they show an empty slot.
  final Set<int> _waiting = {};

  /// Pages whose photo has just landed, for a little bump.
  final Set<int> _landed = {};

  /// Pages whose photo flew off to be made into the PDF.
  final Set<int> _lifted = {};
  bool _arrivalStarted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final arrival = widget.arrival;
    if (arrival == null || _arrivalStarted) return;
    _arrivalStarted = true;
    if (MediaQuery.disableAnimationsOf(context)) return;
    final flying = _pages.take(EditorScreen.maxFlying).toList();
    _waiting.addAll(flying.map((p) => p.id));
    // Their thumbnails have to be laid out before the photos can aim.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _flyIn(flying, arrival.fromFor);
    });
  }

  @override
  void dispose() {
    for (final flight in List.of(_flights)) {
      flight.cancel();
    }
    _scroll.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _addFromCamera() async {
    final from = _takeOffAt(_cameraKey);
    try {
      final path = await ImageService.fromCamera();
      if (path != null) await _addPages([path], from);
    } on PlatformException catch (e) {
      _showError(e.message ?? 'Could not open the camera.');
    }
  }

  Future<void> _addFromGallery() async {
    final from = _takeOffAt(_galleryKey);
    try {
      final paths = await ImageService.fromGallery();
      if (paths.isNotEmpty) await _addPages(paths, from);
    } on PlatformException catch (e) {
      _showError(e.message ?? 'Could not open your photos.');
    }
  }

  /// Adds pages at the end. Their photos fly in from [from], after the list
  /// has scrolled down to them.
  Future<void> _addPages(List<String> paths, SheetPose? from) async {
    final fly = from != null && !MediaQuery.disableAnimationsOf(context);
    if (fly) await EditorScreen.warmUp(context, paths);
    if (!mounted) return;
    final added = paths.map(_Page.new).toList();
    setState(() {
      _pages.addAll(added);
      if (fly) _waiting.addAll(added.map((p) => p.id));
    });
    if (!fly) return;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    if (_scroll.hasClients) {
      final position = _scroll.position;
      if (position.pixels < position.maxScrollExtent - 1) {
        await _scroll.animateTo(
          position.maxScrollExtent,
          duration: const Duration(milliseconds: 450),
          curve: Curves.easeOutCubic,
        );
        if (!mounted) return;
      }
    }
    _flyIn(added, (_) => from);
  }

  /// Flies the photos of up to [EditorScreen.maxFlying] of [pages] that are
  /// in view onto their thumbnails, one after another. The other pages
  /// just show their photo.
  void _flyIn(List<_Page> pages, SheetPose Function(int i) from) {
    final ids = <int>[];
    final sheets = <FlyingSheet>[];
    for (final page in pages) {
      final target = _thumbPose(page.id);
      if (sheets.length == EditorScreen.maxFlying ||
          target == null ||
          !_inView(target.rect)) {
        continue;
      }
      final i = sheets.length;
      ids.add(page.id);
      sheets.add(
        FlyingSheet(
          image: EditorScreen.thumbImage(page.path),
          from: from(i),
          to: () => _thumbPose(page.id),
          delay: Duration(milliseconds: 140 * i),
        ),
      );
    }
    setState(() {
      _waiting.removeAll(
        pages.map((p) => p.id).where((id) => !ids.contains(id)),
      );
    });
    if (sheets.isEmpty) return;
    late final PaperFlight flight;
    flight = PaperFlight.start(
      context,
      sheets: sheets,
      duration: const Duration(milliseconds: 1000),
      lift: 1.8,
      onLanded: (i) {
        if (!mounted) return;
        HapticFeedback.selectionClick();
        setState(() {
          _waiting.remove(ids[i]);
          _landed.add(ids[i]);
        });
      },
    );
    _flights.add(flight);
    flight.done.whenComplete(() => _flights.remove(flight));
  }

  /// Page [id]'s thumbnail as a flight end.
  SheetPose? _thumbPose(int id) {
    final rect = _thumbs.rectOf(id);
    return rect == null ? null : SheetPose(rect, radius: 12);
  }

  /// True if [rect] is wholly inside the page list, not under a bar.
  bool _inView(Rect rect) {
    final list = globalRectOf(_listKey.currentContext);
    return list != null &&
        rect.top >= list.top - 0.5 &&
        rect.bottom <= list.bottom + 0.5;
  }

  /// A small sheet that appears over the button behind [key] as it takes
  /// off.
  SheetPose? _takeOffAt(GlobalKey key) {
    final rect = globalRectOf(key.currentContext);
    if (rect == null) return null;
    return SheetPose(
      Rect.fromCenter(center: rect.center, width: 36, height: 46),
      angle: -0.12,
      margin: 2.5,
      radius: 6,
      opacity: 0,
    );
  }

  void _reorder(int oldIndex, int newIndex) {
    setState(() {
      if (newIndex > oldIndex) newIndex -= 1;
      _pages.insert(newIndex, _pages.removeAt(oldIndex));
    });
  }

  void _remove(int index) {
    final removed = _pages[index];
    setState(() => _pages.removeAt(index));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Page ${index + 1} removed'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () => setState(() => _pages.insert(index, removed)),
          ),
        ),
      );
  }

  /// Plays the converting animation; it pops back here only on error.
  /// On success it moves on to the result screen by itself.
  ///
  /// The first pages' photos lift off their thumbnails and fly into the
  /// animation's pile.
  Future<void> _createPdf() async {
    if (_pages.isEmpty) return;
    FocusScope.of(context).unfocus();
    final paths = [for (final page in _pages) page.path];
    await _warmUpImages(paths);
    if (!mounted) return;
    final flying = _pages.take(EditorScreen.maxFlying).toList();
    final arrival = MediaQuery.disableAnimationsOf(context)
        ? null
        : PageArrival(
            [for (final page in flying) _liftOffPose(page.id)],
            onLaunch: () {
              if (!mounted) return;
              setState(() => _lifted.addAll(flying.map((p) => p.id)));
            },
          );
    final error = await Navigator.of(context).push(
      ConvertingScreen.route(
        imagePaths: paths,
        fileName: _name.text,
        options: _options,
        arrival: arrival,
        pdfMaker: widget.pdfMaker,
      ),
    );
    if (!mounted) return;
    setState(_lifted.clear);
    if (error != null) _showError(error);
  }

  /// Where page [id]'s photo takes off for the PDF: its thumbnail, or the
  /// Create PDF button if the thumbnail is scrolled out of view.
  SheetPose _liftOffPose(int id) {
    final thumb = _thumbPose(id);
    if (thumb != null && _inView(thumb.rect)) return thumb;
    final button = globalRectOf(_createKey.currentContext);
    return SheetPose(
      Rect.fromCenter(
        center:
            button?.center ??
            MediaQuery.sizeOf(context).bottomCenter(Offset.zero),
        width: 40,
        height: 50,
      ),
      margin: 3,
      radius: 8,
      opacity: 0,
    );
  }

  /// Decodes the images the animation shows first, so the flying photos
  /// are never empty cards. Waits at most 300 ms.
  Future<void> _warmUpImages(List<String> paths) {
    return Future.wait([
      for (final path in paths.take(6))
        precacheImage(EditorScreen.thumbImage(path), context),
      precacheImage(
        ResizeImage(FileImage(File(paths.first)), width: 600),
        context,
      ),
    ]).timeout(const Duration(milliseconds: 300), onTimeout: () => const []);
  }

  Future<bool> _confirmDiscard() async {
    if (_pages.isEmpty) return true;
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Discard these pages?'),
        content: const Text('The images you picked will not be saved.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep editing'),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    return discard ?? false;
  }

  void _preview(String path) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.all(16),
        clipBehavior: Clip.antiAlias,
        child: InteractiveViewer(
          maxScale: 5,
          child: Image.file(File(path), fit: BoxFit.contain),
        ),
      ),
    );
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  /// The page being dragged lifts a little.
  Widget _lift(Widget child, int index, Animation<double> animation) {
    return AnimatedBuilder(
      animation: animation,
      builder: (_, child) => Transform.scale(
        scale: 1 + 0.03 * Curves.easeOut.transform(animation.value),
        child: child,
      ),
      // Outside the screen's Material while it is dragged.
      child: Material(type: MaterialType.transparency, child: child),
    );
  }

  @override
  Widget build(BuildContext context) {
    final count = _pages.length;
    return PopScope(
      canPop: _pages.isEmpty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final navigator = Navigator.of(context);
        if (await _confirmDiscard()) navigator.pop();
      },
      child: GlassBackground(
        child: BackdropGroup(
          child: Scaffold(
            backgroundColor: Colors.transparent,
            body: SafeArea(
              bottom: false,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                    child: _TopBar(
                      count: count,
                      cameraKey: _cameraKey,
                      galleryKey: _galleryKey,
                      onBack: () => Navigator.of(context).maybePop(),
                      onCamera: _addFromCamera,
                      onGallery: _addFromGallery,
                    ),
                  ),
                  Expanded(
                    child: ReorderableListView.builder(
                      key: _listKey,
                      scrollController: _scroll,
                      padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
                      buildDefaultDragHandles: false,
                      proxyDecorator: _lift,
                      header: Column(
                        children: [
                          _SettingsPanel(
                            nameController: _name,
                            options: _options,
                            onChanged: (o) => setState(() => _options = o),
                          ),
                          if (count > 0) _PagesTitle(count: count),
                        ],
                      ),
                      footer: count == 0
                          ? Padding(
                              padding: const EdgeInsets.only(top: 18),
                              child: _NoPages(
                                onCamera: _addFromCamera,
                                onGallery: _addFromGallery,
                              ),
                            )
                          : null,
                      itemCount: count,
                      onReorder: _reorder,
                      itemBuilder: (_, i) {
                        final page = _pages[i];
                        return _PageTile(
                          key: ValueKey(page.id),
                          index: i,
                          id: page.id,
                          path: page.path,
                          spots: _thumbs,
                          empty:
                              _waiting.contains(page.id) ||
                              _lifted.contains(page.id),
                          landed: _landed.contains(page.id),
                          onTap: () => _preview(page.path),
                          onRemove: () => _remove(i),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            bottomNavigationBar: SafeArea(
              minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: HeroButton(
                key: _createKey,
                label: 'Create PDF',
                icon: Icons.picture_as_pdf_rounded,
                onPressed: _pages.isEmpty ? null : _createPdf,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.count,
    required this.cameraKey,
    required this.galleryKey,
    required this.onBack,
    required this.onCamera,
    required this.onGallery,
  });

  final int count;

  /// The add buttons; new photos fly out of them.
  final GlobalKey cameraKey;
  final GlobalKey galleryKey;
  final VoidCallback onBack;
  final VoidCallback onCamera;
  final VoidCallback onGallery;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Row(
      children: [
        GlassIconButton(
          icon: Icons.arrow_back_rounded,
          tooltip: 'Back',
          onPressed: onBack,
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'New PDF',
                style: TextStyle(
                  color: palette.text,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                ),
              ),
              Text(
                '$count ${count == 1 ? 'page' : 'pages'}',
                style: TextStyle(color: palette.textSoft, fontSize: 13.5),
              ),
            ],
          ),
        ),
        GlassIconButton(
          key: cameraKey,
          icon: Icons.add_a_photo_rounded,
          tooltip: 'Add from camera',
          onPressed: onCamera,
        ),
        const SizedBox(width: 8),
        GlassIconButton(
          key: galleryKey,
          icon: Icons.add_photo_alternate_rounded,
          tooltip: 'Add from gallery',
          onPressed: onGallery,
        ),
      ],
    );
  }
}

class _SettingsPanel extends StatelessWidget {
  const _SettingsPanel({
    required this.nameController,
    required this.options,
    required this.onChanged,
  });

  final TextEditingController nameController;
  final PdfOptions options;
  final ValueChanged<PdfOptions> onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final label = TextStyle(
      color: palette.textSoft,
      fontSize: 13,
      fontWeight: FontWeight.w600,
    );
    return GlassCard(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
      // Ripples of the switch row show on the card, not under the glass.
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: nameController,
              textInputAction: TextInputAction.done,
              style: TextStyle(
                color: palette.text,
                fontSize: 15.5,
                fontWeight: FontWeight.w600,
              ),
              decoration: const InputDecoration(
                labelText: 'File name',
                suffixText: '.pdf',
              ),
            ),
            const SizedBox(height: 18),
            Text('Page size', style: label),
            const SizedBox(height: 8),
            SegmentedButton<PageSizeOption>(
              expandedInsets: EdgeInsets.zero,
              showSelectedIcon: false,
              segments: [
                for (final size in PageSizeOption.values)
                  ButtonSegment(value: size, label: Text(size.label)),
              ],
              selected: {options.pageSize},
              onSelectionChanged: (s) =>
                  onChanged(options.copyWith(pageSize: s.first)),
            ),
            const SizedBox(height: 4),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                'White margin around images',
                style: TextStyle(
                  color: palette.text,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
              value: options.withMargin,
              onChanged: (v) => onChanged(options.copyWith(withMargin: v)),
            ),
          ],
        ),
      ),
    );
  }
}

class _PagesTitle extends StatelessWidget {
  const _PagesTitle({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 26, 4, 12),
      child: Row(
        children: [
          Text(
            'Pages',
            style: TextStyle(
              color: palette.text,
              fontSize: 19,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: palette.text.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              '$count',
              style: TextStyle(
                color: palette.textSoft,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const Spacer(),
          if (count > 1) ...[
            Icon(
              Icons.drag_indicator_rounded,
              size: 16,
              color: palette.textFaint,
            ),
            const SizedBox(width: 2),
            Text(
              'Drag to reorder',
              style: TextStyle(color: palette.textFaint, fontSize: 12.5),
            ),
          ],
        ],
      ),
    );
  }
}

class _PageTile extends StatelessWidget {
  const _PageTile({
    super.key,
    required this.index,
    required this.id,
    required this.path,
    required this.spots,
    required this.empty,
    required this.landed,
    required this.onTap,
    required this.onRemove,
  });

  final int index;
  final int id;
  final String path;

  /// Where the thumbnail is registered, for photos flying to or from it.
  final FlightSpots<int> spots;

  /// The photo is in the air: the thumbnail is an empty slot.
  final bool empty;

  /// The photo has just landed: the thumbnail gives a little bump.
  final bool landed;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        onTap: onTap,
        semanticLabel: 'Preview page ${index + 1}',
        radius: 20,
        padding: const EdgeInsets.fromLTRB(10, 10, 2, 10),
        child: Row(
          children: [
            FlightSpot<int>(
              spots: spots,
              id: id,
              child: _Bump(
                play: landed,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    width: 60,
                    height: 76,
                    child: empty
                        ? DecoratedBox(
                            decoration: BoxDecoration(
                              color: palette.text.withValues(alpha: 0.05),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: palette.text.withValues(alpha: 0.09),
                              ),
                            ),
                          )
                        : Image(
                            image: EditorScreen.thumbImage(path),
                            fit: BoxFit.cover,
                            gaplessPlayback: true,
                            errorBuilder: (_, _, _) => ColoredBox(
                              color: palette.paperShade,
                              child: Icon(
                                Icons.broken_image_outlined,
                                color: palette.textFaint,
                              ),
                            ),
                          ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Page ${index + 1}',
                    style: TextStyle(
                      color: palette.text,
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Tap to preview',
                    style: TextStyle(color: palette.textFaint, fontSize: 12.5),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Remove',
              onPressed: onRemove,
              icon: const Icon(Icons.delete_outline_rounded, size: 21),
              color: palette.textSoft,
            ),
            ReorderableDragStartListener(
              index: index,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 24,
                ),
                child: Icon(
                  Icons.drag_indicator_rounded,
                  color: palette.textFaint,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NoPages extends StatelessWidget {
  const _NoPages({required this.onCamera, required this.onGallery});

  final VoidCallback onCamera;
  final VoidCallback onGallery;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return GlassCard(
      padding: const EdgeInsets.fromLTRB(20, 26, 20, 20),
      child: Column(
        children: [
          Icon(
            Icons.photo_library_outlined,
            size: 34,
            color: palette.textFaint,
          ),
          const SizedBox(height: 10),
          Text(
            'All pages removed',
            style: TextStyle(
              color: palette.text,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Add images to make a PDF.',
            style: TextStyle(color: palette.textSoft, fontSize: 14),
          ),
          const SizedBox(height: 18),
          OutlinedButton.icon(
            onPressed: onCamera,
            icon: const Icon(Icons.photo_camera_outlined),
            label: const Text('Add from camera'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: onGallery,
            icon: const Icon(Icons.photo_library_outlined),
            label: const Text('Add from gallery'),
          ),
        ],
      ),
    );
  }
}

/// Gives its child a small squash, like a sheet just dropped onto it, each
/// time [play] turns true.
class _Bump extends StatefulWidget {
  const _Bump({required this.play, required this.child});

  final bool play;
  final Widget child;

  @override
  State<_Bump> createState() => _BumpState();
}

class _BumpState extends State<_Bump> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
  );

  @override
  void didUpdateWidget(_Bump old) {
    super.didUpdateWidget(old);
    if (widget.play && !old.play) _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (_, child) {
        final t = _controller.value;
        return Transform.scale(
          scale: 1 - 0.08 * math.sin(math.pi * t) * (1 - 0.4 * t),
          child: child,
        );
      },
    );
  }
}
