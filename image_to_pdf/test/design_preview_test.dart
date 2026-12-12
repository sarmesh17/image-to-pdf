import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_to_pdf/core/app_palette.dart';
import 'package:image_to_pdf/core/app_theme.dart';
import 'package:image_to_pdf/models/pdf_entry.dart';
import 'package:image_to_pdf/screens/editor_screen.dart';
import 'package:image_to_pdf/screens/home_view.dart';
import 'package:image_to_pdf/screens/result_screen.dart';
import 'package:image_to_pdf/widgets/glass/paper_thumb.dart';

/// Draws the home, editor and result screens in the light and the dark
/// look into one PNG, to review the design. Skipped unless
/// DESIGN_PREVIEW_DIR is set:
///
///     DESIGN_PREVIEW_DIR=<folder> flutter test test/design_preview_test.dart --update-goldens
///
/// DESIGN_SAMPLES_DIR may name a folder of .jpg photos to use as pictures;
/// without it, plain made-up pictures are used.
void main() {
  final outDir = Platform.environment['DESIGN_PREVIEW_DIR'];
  final samplesDir = Platform.environment['DESIGN_SAMPLES_DIR'];
  late Directory tmp;

  setUpAll(() async {
    tmp = Directory.systemTemp.createTempSync('preview');
    if (outDir != null) await _loadFonts();
  });

  tearDownAll(() => tmp.deleteSync(recursive: true));

  testWidgets('every screen, light and dark', (tester) async {
    tester.view.physicalSize = const Size(2900, 4280);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    final photos = samplesDir != null ? _photosIn(samplesDir) : _madeUp(tmp);
    String photo(String name, int fallback) => photos.firstWhere(
      (c) => c.contains(name),
      orElse: () => photos[fallback % photos.length],
    );

    // Decode every picture at the sizes the screens ask for, so they show.
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    final context = tester.element(find.byType(SizedBox));
    await tester.runAsync(() async {
      for (final p in photos) {
        for (final width in [PaperThumb.cacheWidth, 200, 600]) {
          await precacheImage(
            ResizeImage(FileImage(File(p)), width: width),
            context,
          );
        }
      }
    });

    final now = DateTime.now();
    final pdfs = [
      PdfEntry(
        file: File('Sunset trip.pdf'),
        sizeBytes: 388682,
        modified: now.subtract(const Duration(minutes: 14)),
        pageCount: 3,
        coverPath: photo('sunset', 0),
      ),
      PdfEntry(
        file: File('Physics notes - Chapter 4.pdf'),
        sizeBytes: 288387,
        modified: now.subtract(const Duration(hours: 2)),
        pageCount: 6,
        coverPath: photo('notes', 1),
      ),
      PdfEntry(
        file: File('Grocery receipt.pdf'),
        sizeBytes: 36120,
        modified: now.subtract(const Duration(days: 1, hours: 2)),
        pageCount: 1,
        coverPath: photo('receipt', 2),
      ),
      // Made before covers and page counts were saved.
      PdfEntry(
        file: File('PDF 2026-12-05 16.43.pdf'),
        sizeBytes: 1240000,
        modified: now.subtract(const Duration(days: 6)),
      ),
    ];
    // The result screen reads the size of a real file.
    final made = File('${tmp.path}/Physics notes - Chapter 4.pdf')
      ..writeAsBytesSync(List.filled(288387, 0));
    final pages = [
      photo('notes', 1),
      photo('receipt', 2),
      photo('certificate', 3),
    ];

    List<(String, Widget)> screens() => [
      (
        'Home',
        Scaffold(
          body: HomeView(
            pdfs: pdfs,
            onCamera: () {},
            onGallery: () {},
            onOpen: (_) {},
            onShare: (_) {},
            onDownload: (_) {},
            onDelete: (_) {},
          ),
        ),
      ),
      ('Editor', EditorScreen(initialPaths: pages)),
      (
        'Result',
        ResultScreen(file: made, pageCount: 6, coverPath: pages.first),
      ),
    ];

    const boardKey = Key('board');
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(fontFamily: 'Roboto'),
        home: RepaintBoundary(
          key: boardKey,
          child: _Board(
            rows: [
              (AppPalette.light, 'Light mode · Paper Glass', screens()),
              (AppPalette.dark, 'Dark mode · Graphite', screens()),
            ],
          ),
        ),
      ),
    );
    // Let the entrance animations finish.
    await tester.pumpAndSettle();

    await expectLater(
      find.byKey(boardKey),
      matchesGoldenFile(Uri.file('$outDir/screens_light_dark.png').toString()),
    );
  }, skip: outDir == null);
}

typedef _Row = (AppPalette palette, String title, List<(String, Widget)>);

class _Board extends StatelessWidget {
  const _Board({required this.rows});

  final List<_Row> rows;

  @override
  Widget build(BuildContext context) {
    // Material gives the captions a real font (DefaultTextStyle).
    return Material(
      color: const Color(0xFFE6E1DA),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(40, 30, 0, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (palette, title, screens) in rows) ...[
              Text(
                title,
                style: const TextStyle(
                  color: Color(0xFF1B1714),
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final (name, screen) in screens)
                    Padding(
                      padding: const EdgeInsets.only(right: 40),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _Phone(palette: palette, child: screen),
                          const SizedBox(height: 10),
                          Text(
                            name,
                            style: const TextStyle(
                              color: Color(0xFF5E554D),
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 40),
            ],
          ],
        ),
      ),
    );
  }
}

class _Phone extends StatelessWidget {
  const _Phone({required this.palette, required this.child});

  final AppPalette palette;
  final Widget child;

  static const screen = Size(411, 880);
  static const statusBar = 30.0;
  static const navBar = 16.0;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: screen.width + 16,
      height: screen.height + 16,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: const Color(0xFF121110),
        borderRadius: BorderRadius.circular(46),
        boxShadow: const [
          BoxShadow(
            color: Color(0x40000000),
            blurRadius: 30,
            offset: Offset(0, 16),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(38),
        child: Theme(
          data: AppTheme.glass(palette, fontFamily: 'Roboto'),
          child: MediaQuery(
            data: MediaQuery.of(context).copyWith(
              size: screen,
              padding: const EdgeInsets.only(top: statusBar, bottom: navBar),
              viewPadding: const EdgeInsets.only(
                top: statusBar,
                bottom: navBar,
              ),
            ),
            // Two of each screen are on the board: no flights between them.
            child: HeroMode(
              enabled: false,
              child: Stack(
                children: [
                  Positioned.fill(child: child),
                  _StatusBar(color: palette.text),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StatusBar extends StatelessWidget {
  const _StatusBar({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: _Phone.statusBar,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 26),
        child: Row(
          children: [
            Text(
              '9:41',
              style: TextStyle(
                color: color,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            const Spacer(),
            for (final icon in const [
              Icons.signal_cellular_alt_rounded,
              Icons.wifi_rounded,
              Icons.battery_full_rounded,
            ])
              Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Icon(icon, size: 15, color: color),
              ),
          ],
        ),
      ),
    );
  }
}

List<String> _photosIn(String dir) {
  final files =
      Directory(dir)
          .listSync()
          .whereType<File>()
          .map((f) => f.path)
          .where((p) => p.toLowerCase().endsWith('.jpg'))
          .toList()
        ..sort();
  if (files.isEmpty) throw StateError('No .jpg files in $dir');
  return files;
}

/// Plain colour pictures, when no real photos are given.
List<String> _madeUp(Directory dir) {
  const colors = [
    (240, 120, 80),
    (90, 120, 200),
    (240, 235, 225),
    (120, 190, 150),
  ];
  return [
    for (var i = 0; i < colors.length; i++)
      () {
        final (r, g, b) = colors[i];
        final image = img.Image(width: 300, height: 400);
        img.fill(image, color: img.ColorRgb8(r, g, b));
        final path = '${dir.path}/photo_$i.jpg';
        File(path).writeAsBytesSync(img.encodeJpg(image));
        return path;
      }(),
  ];
}

/// Real fonts, so text is readable in the picture (tests draw boxes
/// otherwise).
Future<void> _loadFonts() async {
  final flutterRoot = Platform.environment['FLUTTER_ROOT'];
  if (flutterRoot == null) return;
  final dir = '$flutterRoot/bin/cache/artifacts/material_fonts';
  Future<ByteData> read(String name) async =>
      ByteData.sublistView(File('$dir/$name').readAsBytesSync());

  final roboto = FontLoader('Roboto');
  for (final name in [
    'roboto-regular.ttf',
    'roboto-medium.ttf',
    'roboto-bold.ttf',
    'roboto-black.ttf',
  ]) {
    if (File('$dir/$name').existsSync()) roboto.addFont(read(name));
  }
  await roboto.load();

  if (File('$dir/materialicons-regular.otf').existsSync()) {
    final icons = FontLoader('MaterialIcons')
      ..addFont(read('materialicons-regular.otf'));
    await icons.load();
  }
}
