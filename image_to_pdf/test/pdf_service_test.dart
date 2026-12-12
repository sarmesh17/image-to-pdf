import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_to_pdf/models/pdf_options.dart';
import 'package:image_to_pdf/services/pdf_service.dart';

/// Reads the /MediaBox of every page: [x0, y0, x1, y1] in points.
List<List<double>> mediaBoxes(List<int> pdf) {
  final text = String.fromCharCodes(pdf);
  return RegExp(r'/MediaBox\s*\[\s*([\d.\s-]+)\]')
      .allMatches(text)
      .map(
        (m) =>
            m.group(1)!.trim().split(RegExp(r'\s+')).map(double.parse).toList(),
      )
      .toList();
}

void main() {
  late Directory tmp;
  late String portrait;
  late String landscape;

  setUpAll(() {
    tmp = Directory.systemTemp.createTempSync('img2pdf_test');
    portrait = '${tmp.path}/portrait.jpg';
    landscape = '${tmp.path}/landscape.png';
    File(
      portrait,
    ).writeAsBytesSync(img.encodeJpg(img.Image(width: 600, height: 800)));
    File(
      landscape,
    ).writeAsBytesSync(img.encodePng(img.Image(width: 1000, height: 500)));
  });

  tearDownAll(() => tmp.deleteSync(recursive: true));

  test('A4: one page per image, landscape image gets landscape page', () async {
    final bytes = await buildPdfBytes(
      [portrait, landscape],
      const PdfOptions(pageSize: PageSizeOption.a4),
      'test',
    );
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    final boxes = mediaBoxes(bytes);
    expect(boxes, hasLength(2));
    expect(boxes[0][2], closeTo(595.28, 0.1)); // portrait A4 width
    expect(boxes[0][3], closeTo(841.89, 0.1));
    expect(boxes[1][2], closeTo(841.89, 0.1)); // landscape A4 width
    expect(boxes[1][3], closeTo(595.28, 0.1));
  });

  test('Fit image: page follows the image shape', () async {
    final bytes = await buildPdfBytes(
      [landscape],
      const PdfOptions(pageSize: PageSizeOption.fit, withMargin: false),
      'test',
    );
    final box = mediaBoxes(bytes).single;
    expect(box[2], closeTo(595, 0.1));
    expect(box[3], closeTo(297.5, 0.1)); // 2:1 image
  });

  testWidgets('keeps the page count and a cover for each PDF', (tester) async {
    await tester.runAsync(() async {
      final dir = Directory('${tmp.path}/pdfs')..createSync();
      final pdf = File('${dir.path}/Notes.pdf')
        ..writeAsBytesSync([37, 80, 68, 70]);

      await PdfService.saveDetails(pdf, [portrait, landscape]);

      final entry = (await PdfService.listPdfsIn(dir)).single;
      expect(entry.name, 'Notes');
      expect(entry.pageCount, 2);
      final cover = img.decodePng(File(entry.coverPath!).readAsBytesSync())!;
      expect(cover.width, PdfService.coverWidth);
      expect(cover.height, 320); // the 600 x 800 first image, scaled down

      // Deleting removes the details too.
      await PdfService.delete(pdf);
      expect(await PdfService.listPdfsIn(dir), isEmpty);
      expect(dir.listSync(recursive: true).whereType<File>(), isEmpty);
    });
  });

  test('PDFs made before details were kept still show up', () async {
    final dir = Directory('${tmp.path}/old')..createSync();
    File('${dir.path}/Old.pdf').writeAsBytesSync([37, 80, 68, 70]);

    final entry = (await PdfService.listPdfsIn(dir)).single;
    expect(entry.name, 'Old');
    expect(entry.pageCount, isNull);
    expect(entry.coverPath, isNull);
  });

  test('progress only goes up and ends at 95%', () async {
    final values = <double>[];
    await buildPdfBytes(
      [portrait, landscape, portrait],
      const PdfOptions(),
      'test',
      onProgress: values.add,
    );
    expect(values.first, greaterThan(0));
    expect(values.last, 0.95);
    for (var i = 1; i < values.length; i++) {
      expect(values[i], greaterThanOrEqualTo(values[i - 1]));
    }
  });
}
