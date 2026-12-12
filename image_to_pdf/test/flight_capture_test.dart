import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_to_pdf/core/app_palette.dart';
import 'package:image_to_pdf/core/app_theme.dart';
import 'package:image_to_pdf/screens/editor_screen.dart';
import 'package:image_to_pdf/screens/home_view.dart';
import 'package:image_to_pdf/widgets/flight/paper_flight.dart';

/// Renders the photo flights frame by frame, to look at them: from the
/// home screen's gallery card to the editor's pages, then from the pages
/// onto the converting animation's pile.
///
/// Skipped unless FLIGHT_CAPTURE_DIR is set; run with --update-goldens.
/// Frames go to a folder per look: a_NN.png and b_NN.png.
void main() {
  final dir = Platform.environment['FLIGHT_CAPTURE_DIR'];
  late Directory tmp;
  late List<String> photos;
  late File pdf;

  setUpAll(() async {
    if (dir == null) return;
    tmp = Directory.systemTemp.createTempSync('flight_capture');
    photos = [
      for (var i = 0; i < 4; i++) _writePhoto('${tmp.path}/p$i.png', i),
    ];
    pdf = File('${tmp.path}/out.pdf')..writeAsBytesSync([37, 80, 68, 70]);
    await _loadRoboto();
  });

  tearDownAll(() {
    if (dir != null) tmp.deleteSync(recursive: true);
  });

  for (final palette in [AppPalette.light, AppPalette.dark]) {
    testWidgets('capture the flights (${palette.name})', (tester) async {
      final out = '$dir/${palette.isDark ? 'dark' : 'light'}';
      tester.view.physicalSize = const Size(618, 1373);
      tester.view.devicePixelRatio = 1.5;
      addTearDown(tester.view.reset);

      final art = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.glass(palette, fontFamily: 'Roboto'),
          home: Scaffold(
            body: HomeView(
              pdfs: const [],
              onCamera: () {},
              onGallery: () {},
              onOpen: (_) {},
              onShare: (_) {},
              onDelete: (_) {},
              galleryArtKey: art,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      final context = tester.element(find.byType(HomeView));
      await tester.runAsync(() async {
        for (final p in photos) {
          await precacheImage(EditorScreen.thumbImage(p), context);
          await precacheImage(
            ResizeImage(FileImage(File(p)), width: 600),
            context,
          );
        }
      });

      Future<void> capture(String name, int frames) async {
        for (var i = 0; i < frames; i++) {
          for (var f = 0; f < 3; f++) {
            await tester.pump(const Duration(microseconds: 16667));
          }
          await expectLater(
            find.byType(MaterialApp),
            matchesGoldenFile(
              Uri.file(
                '$out/${name}_${i.toString().padLeft(2, '0')}.png',
              ).toString(),
            ),
          );
        }
      }

      // Home to the editor, as HomeScreen does after the picker.
      final rect = globalRectOf(art.currentContext)!;
      final arrival = PageArrival([
        SheetPose(
          Rect.fromCenter(center: rect.center, width: 46, height: 58),
          angle: -0.12,
          margin: 3,
          radius: 7,
          opacity: 0,
        ),
      ]);
      Navigator.of(context).push(
        PageRouteBuilder<void>(
          transitionDuration: const Duration(milliseconds: 450),
          pageBuilder: (_, _, _) => EditorScreen(
            initialPaths: photos,
            arrival: arrival,
            pdfMaker: (onProgress) async {
              await Future<void>.delayed(const Duration(seconds: 2));
              onProgress(0.95);
              return pdf;
            },
          ),
          transitionsBuilder: (_, animation, _, child) => FadeTransition(
            opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
            child: child,
          ),
        ),
      );
      await capture('a', 34);

      // The editor to the converting animation.
      await tester.tap(find.text('Create PDF'));
      await capture('b', 36);

      // Let the fake PDF finish, so no timer is left running.
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 3));
    }, skip: dir == null);
  }
}

/// A colourful fake photo: a gradient with a few bars like a document.
String _writePhoto(String path, int seed) {
  final landscape = seed == 2;
  final image = img.Image(
    width: landscape ? 480 : 360,
    height: landscape ? 320 : 480,
  );
  final hues = [
    [(255, 196, 120), (240, 90, 80)],
    [(120, 200, 255), (90, 80, 230)],
    [(140, 230, 170), (30, 140, 120)],
    [(250, 240, 220), (220, 200, 170)],
  ][seed % 4];
  for (var y = 0; y < image.height; y++) {
    final t = y / image.height;
    final r = (hues[0].$1 + (hues[1].$1 - hues[0].$1) * t).round();
    final g = (hues[0].$2 + (hues[1].$2 - hues[0].$2) * t).round();
    final b = (hues[0].$3 + (hues[1].$3 - hues[0].$3) * t).round();
    for (var x = 0; x < image.width; x++) {
      image.setPixelRgb(x, y, r, g, b);
    }
  }
  for (var row = 0; row < 6; row++) {
    img.fillRect(
      image,
      x1: 30,
      y1: 60 + row * 50,
      x2: image.width - 30 - (row * 37 % 120),
      y2: 74 + row * 50,
      color: img.ColorRgba8(255, 255, 255, 170),
    );
  }
  File(path).writeAsBytesSync(img.encodePng(image));
  return path;
}

Future<void> _loadRoboto() async {
  final flutterRoot = Platform.environment['FLUTTER_ROOT'];
  if (flutterRoot == null) return;
  final fonts = '$flutterRoot/bin/cache/artifacts/material_fonts';
  final loader = FontLoader('Roboto');
  for (final name in ['roboto-regular', 'roboto-medium', 'roboto-bold']) {
    final file = File('$fonts/$name.ttf');
    if (file.existsSync()) {
      loader.addFont(
        Future.value(ByteData.sublistView(file.readAsBytesSync())),
      );
    }
  }
  await loader.load();
}
