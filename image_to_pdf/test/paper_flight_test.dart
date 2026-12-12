import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_to_pdf/core/app_palette.dart';
import 'package:image_to_pdf/core/app_theme.dart';
import 'package:image_to_pdf/widgets/flight/paper_flight.dart';

void main() {
  final png = Uint8List.fromList(img.encodePng(img.Image(width: 4, height: 4)));

  Future<BuildContext> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.glass(AppPalette.light),
        home: const Scaffold(),
      ),
    );
    return tester.element(find.byType(Scaffold));
  }

  Finder sheets() => find.byType(Image);

  testWidgets('sheets land one by one, follow a moving target, then go', (
    tester,
  ) async {
    final context = await pumpApp(tester);
    var target = const Rect.fromLTWH(20, 400, 60, 76);
    final landed = <int>[];
    final flight = PaperFlight.start(
      context,
      sheets: [
        for (var i = 0; i < 3; i++)
          FlyingSheet(
            image: MemoryImage(png),
            from: const SheetPose(Rect.fromLTWH(300, 300, 40, 50)),
            to: () => SheetPose(target.shift(Offset(0, 90.0 * i))),
            delay: Duration(milliseconds: 100 * i),
          ),
      ],
      duration: const Duration(milliseconds: 800),
      onLanded: landed.add,
    );
    await tester.pump();
    expect(flight.isFlying, isTrue);
    expect(sheets(), findsNWidgets(3));

    // The target moves while the sheets are in the air.
    await tester.pump(const Duration(milliseconds: 400));
    target = target.shift(const Offset(30, 40));
    await tester.pump(const Duration(milliseconds: 390));
    final first = tester.getRect(sheets().first);
    expect(first.center.dx, closeTo(target.center.dx, 4));
    expect(first.center.dy, closeTo(target.center.dy, 4));
    expect(landed, isEmpty);

    // Each sheet is gone in the frame it lands.
    await tester.pump(const Duration(milliseconds: 20));
    expect(landed, [0]);
    expect(sheets(), findsNWidgets(2));
    await tester.pump(const Duration(milliseconds: 100));
    expect(landed, [0, 1]);
    await tester.pump(const Duration(milliseconds: 100));
    expect(landed, [0, 1, 2]);
    expect(sheets(), findsNothing);
    expect(flight.isFlying, isFalse);
    await expectLater(flight.done, completes);
  });

  testWidgets('a sheet that starts unseen appears as it takes off', (
    tester,
  ) async {
    final context = await pumpApp(tester);
    PaperFlight.start(
      context,
      sheets: [
        FlyingSheet(
          image: MemoryImage(png),
          from: const SheetPose(Rect.fromLTWH(300, 300, 40, 50), opacity: 0),
          to: () => const SheetPose(Rect.fromLTWH(20, 400, 60, 76)),
          delay: const Duration(milliseconds: 200),
        ),
      ],
    );
    double opacity() => tester
        .widget<Opacity>(
          find.ancestor(of: sheets(), matching: find.byType(Opacity)).first,
        )
        .opacity;

    await tester.pump();
    expect(opacity(), 0);
    await tester.pump(const Duration(milliseconds: 200));
    expect(opacity(), 0);
    await tester.pump(const Duration(milliseconds: 300));
    expect(opacity(), 1);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('sheets stay on the screen', (tester) async {
    final context = await pumpApp(tester);
    final screen =
        Offset.zero & tester.view.physicalSize / tester.view.devicePixelRatio;
    PaperFlight.start(
      context,
      sheets: [
        // From a button at the top down to a page on the left: no room to
        // rise first.
        FlyingSheet(
          image: MemoryImage(png),
          from: SheetPose(Rect.fromLTWH(screen.width - 60, 20, 36, 46)),
          to: () => const SheetPose(Rect.fromLTWH(12, 480, 60, 76)),
        ),
        // Onto a turned card of a pile against the left edge, growing,
        // turning and tilting on the way.
        FlyingSheet(
          image: MemoryImage(png),
          from: const SheetPose(Rect.fromLTWH(20, 400, 60, 76)),
          to: () =>
              const SheetPose(Rect.fromLTWH(10, 200, 150, 190), angle: -0.07),
        ),
      ],
      lift: 1.8,
    );

    // The corners of each photo as drawn, turned and tilted.
    final inside = screen.inflate(0.5);
    for (var frame = 0; frame < 70; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
      for (final element in sheets().evaluate()) {
        final box = element.renderObject! as RenderBox;
        for (final corner in [
          Offset.zero,
          box.size.topRight(Offset.zero),
          box.size.bottomLeft(Offset.zero),
          box.size.bottomRight(Offset.zero),
        ]) {
          final point = box.localToGlobal(corner);
          expect(
            inside.contains(point),
            isTrue,
            reason: 'frame $frame: corner at $point',
          );
        }
      }
    }
  });

  testWidgets('cancel takes the sheets away at once', (tester) async {
    final context = await pumpApp(tester);
    final landed = <int>[];
    final flight = PaperFlight.start(
      context,
      sheets: [
        FlyingSheet(
          image: MemoryImage(png),
          from: const SheetPose(Rect.fromLTWH(10, 10, 40, 50)),
          to: () => const SheetPose(Rect.fromLTWH(200, 500, 60, 76)),
        ),
      ],
      onLanded: landed.add,
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(sheets(), findsOneWidget);

    flight.cancel();
    await tester.pump();
    expect(sheets(), findsNothing);
    expect(flight.isFlying, isFalse);
    await tester.pump(const Duration(seconds: 2));
    expect(landed, isEmpty);
  });

  testWidgets('spots tell where they are and are forgotten when gone', (
    tester,
  ) async {
    final spots = FlightSpots<int>();
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          alignment: Alignment.topLeft,
          child: Padding(
            padding: const EdgeInsets.only(left: 30, top: 40),
            child: FlightSpot<int>(
              spots: spots,
              id: 7,
              child: const SizedBox(width: 60, height: 76),
            ),
          ),
        ),
      ),
    );
    expect(spots.rectOf(7), const Rect.fromLTWH(30, 40, 60, 76));

    await tester.pumpWidget(const SizedBox());
    expect(spots.rectOf(7), isNull);
  });
}
