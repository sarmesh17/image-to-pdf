import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_to_pdf/core/app_palette.dart';
import 'package:image_to_pdf/core/app_theme.dart';
import 'package:image_to_pdf/models/pdf_options.dart';
import 'package:image_to_pdf/screens/converting_screen.dart';
import 'package:image_to_pdf/screens/result_screen.dart';
import 'package:image_to_pdf/widgets/flight/paper_flight.dart';

/// Plays the whole converting animation with a fake PDF builder, in the
/// light and the dark look, and checks it ends on the result screen.
///
/// To look at the animation, set FORGE_CAPTURE_DIR to a folder and run with
/// --update-goldens: a PNG of the screen is written every 300 ms, into a
/// folder per look.
void main() {
  final captureDir = Platform.environment['FORGE_CAPTURE_DIR'];
  late Directory tmp;
  late List<String> photos;
  late File pdf;

  setUpAll(() async {
    tmp = Directory.systemTemp.createTempSync('forge_test');
    photos = [
      for (var i = 0; i < 4; i++) _writePhoto('${tmp.path}/p$i.png', i),
    ];
    pdf = File('${tmp.path}/out.pdf')..writeAsBytesSync([37, 80, 68, 70]);
    if (captureDir != null) await _loadRoboto();
  });

  tearDownAll(() => tmp.deleteSync(recursive: true));

  for (final palette in [AppPalette.light, AppPalette.dark]) {
    testWidgets('animation plays through and opens the result screen '
        '(${palette.name})', (tester) async {
      await _playThrough(tester, palette, photos, pdf, captureDir);
    });
  }

  testWidgets('pages flying in land on the pile before the crew starts', (
    tester,
  ) async {
    var launched = 0;
    await _playThrough(
      tester,
      AppPalette.light,
      photos,
      pdf,
      null,
      arrival: PageArrival([
        const SheetPose(Rect.fromLTWH(30, 600, 60, 76)),
      ], onLaunch: () => launched++),
    );
    expect(launched, 1);
  });
}

Future<void> _playThrough(
  WidgetTester tester,
  AppPalette palette,
  List<String> photos,
  File pdf,
  String? captureDir, {
  PageArrival? arrival,
}) async {
  tester.view.physicalSize = const Size(780, 1688);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.glass(palette, fontFamily: 'Roboto'),
      home: const Scaffold(),
    ),
  );

  // Decode the photos for real, so they show up in the captures.
  final context = tester.element(find.byType(Scaffold));
  await tester.runAsync(() async {
    for (final p in photos) {
      await precacheImage(ResizeImage(FileImage(File(p)), width: 600), context);
      await precacheImage(ResizeImage(FileImage(File(p)), width: 200), context);
    }
  });

  // Fake worker: 10 progress steps over 2 s.
  Future<File> fakeMaker(void Function(double) onProgress) async {
    for (var i = 1; i <= 10; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      onProgress(i / 10 * 0.95);
    }
    return pdf;
  }

  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ConvertingScreen(
        imagePaths: photos,
        fileName: 'Test',
        options: const PdfOptions(),
        arrival: arrival,
        pdfMaker: fakeMaker,
      ),
    ),
  );

  if (arrival != null) {
    // The sheets take off after the first frame; the crew waits for them.
    await tester.pump();
    await tester.pump();
    expect(find.text('Gathering your pages'), findsOneWidget);
    for (var f = 0; f < 50; f++) {
      await tester.pump(const Duration(microseconds: 16667));
    }
    expect(find.text('Gathering your pages'), findsOneWidget);
    expect(find.text('0%'), findsOneWidget);
  }

  var frame = 0;
  var reachedResult = false;
  for (var ms = 0; ms <= 14000; ms += 300) {
    // Real 60 fps frames: the animation takes small steps per frame.
    for (var f = 0; f < 18; f++) {
      await tester.pump(const Duration(microseconds: 16667));
    }
    if (captureDir != null) {
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(
          Uri.file(
            '$captureDir/${palette.isDark ? 'dark' : 'light'}/'
            'forge_${(frame++).toString().padLeft(2, '0')}'
            '_${ms + 300}ms.png',
          ).toString(),
        ),
      );
    }
    if (find.byType(ResultScreen).evaluate().isNotEmpty &&
        find.byType(ConvertingScreen).evaluate().isEmpty) {
      reachedResult = true;
      break;
    }
  }

  expect(reachedResult, isTrue, reason: 'should land on the result screen');
  expect(find.text('Your PDF is ready'), findsOneWidget);
}

/// A colourful fake "photo": a gradient with a few blocks like a document.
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
  final dir = '$flutterRoot/bin/cache/artifacts/material_fonts';
  final loader = FontLoader('Roboto');
  for (final name in ['roboto-regular', 'roboto-medium', 'roboto-bold']) {
    final file = File('$dir/$name.ttf');
    if (file.existsSync()) {
      loader.addFont(
        Future.value(ByteData.sublistView(file.readAsBytesSync())),
      );
    }
  }
  await loader.load();
}
