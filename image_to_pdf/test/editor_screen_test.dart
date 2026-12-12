import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_to_pdf/core/app_palette.dart';
import 'package:image_to_pdf/core/app_theme.dart';
import 'package:image_to_pdf/screens/converting_screen.dart';
import 'package:image_to_pdf/screens/editor_screen.dart';
import 'package:image_to_pdf/widgets/flight/paper_flight.dart';

void main() {
  late Directory tmp;
  late List<String> photos;

  setUpAll(() {
    tmp = Directory.systemTemp.createTempSync('editor_test');
    photos = [
      for (var i = 0; i < 4; i++)
        (File('${tmp.path}/p$i.png')..writeAsBytesSync(
              img.encodePng(img.Image(width: 30, height: 40)),
            ))
            .path,
    ];
  });

  tearDownAll(() => tmp.deleteSync(recursive: true));

  /// A phone-sized screen, so the first pages are in view.
  Future<void> pumpEditor(WidgetTester tester, EditorScreen editor) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.glass(AppPalette.light), home: editor),
    );
  }

  /// Photos shown on the pages, not the ones in the air.
  Finder pagePhotos() => find.descendant(
    of: find.byType(ReorderableListView),
    matching: find.byType(Image),
  );

  testWidgets('picked photos fly in and land on their pages', (tester) async {
    await pumpEditor(
      tester,
      EditorScreen(
        initialPaths: photos,
        arrival: const PageArrival([
          SheetPose(Rect.fromLTWH(300, 250, 46, 58), opacity: 0),
        ]),
      ),
    );
    // The first three pages wait for their photo; the fourth shows its own.
    expect(pagePhotos(), findsOneWidget);

    await tester.pump(); // they take off once the pages are laid out
    expect(find.byType(Image), findsNWidgets(1 + 3));
    await tester.pump(const Duration(milliseconds: 700));
    expect(pagePhotos(), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 700));
    expect(pagePhotos(), findsNWidgets(4));
    expect(find.byType(Image), findsNWidgets(4));
  });

  testWidgets('with less motion the photos are just there', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await pumpEditor(
      tester,
      EditorScreen(
        initialPaths: photos,
        arrival: const PageArrival([
          SheetPose(Rect.fromLTWH(300, 250, 46, 58)),
        ]),
      ),
    );
    expect(pagePhotos(), findsNWidgets(4));
    await tester.pump();
    expect(find.byType(Image), findsNWidgets(4));
  });

  testWidgets('Create PDF flies the first pages off to the animation, and '
      'puts them back if the PDF fails', (tester) async {
    final made = Completer<File>();
    await pumpEditor(
      tester,
      EditorScreen(initialPaths: photos, pdfMaker: (_) => made.future),
    );
    expect(pagePhotos(), findsNWidgets(4));

    await tester.tap(find.text('Create PDF'));
    await tester.pump(const Duration(milliseconds: 350)); // warm-up
    await tester.pump(); // the animation's first frame; the sheets take off
    await tester.pump();
    expect(find.byType(ConvertingScreen), findsOneWidget);
    expect(find.text('Gathering your pages'), findsOneWidget);
    // Three photos left their pages and are in the air.
    expect(pagePhotos(), findsOneWidget);
    expect(find.text('0%'), findsOneWidget);

    // The crew starts only once they have landed on the pile.
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Gathering your pages'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 400)); // the label fades
    expect(find.text('Gathering your pages'), findsNothing);

    made.completeError(const FileSystemException('Disk full'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(ConvertingScreen), findsNothing);
    expect(pagePhotos(), findsNWidgets(4));
    expect(find.textContaining('Could not create the PDF'), findsOneWidget);
  });
}
