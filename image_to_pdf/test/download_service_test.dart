import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_to_pdf/screens/result_screen.dart';
import 'package:image_to_pdf/services/download_service.dart';

/// The native side (MainActivity.kt) is replaced by [answer].
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Directory tmp;
  late File pdf;
  final calls = <MethodCall>[];

  void answer(Object? Function(MethodCall call) reply) {
    messenger.setMockMethodCallHandler(DownloadService.channel, (call) async {
      calls.add(call);
      return reply(call);
    });
  }

  setUp(() {
    calls.clear();
    tmp = Directory.systemTemp.createTempSync('download_test');
    pdf = File('${tmp.path}/Notes.pdf')..writeAsBytesSync([37, 80, 68, 70]);
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(DownloadService.channel, null);
    tmp.deleteSync(recursive: true);
  });

  test('sends the path and name, returns the name it got', () async {
    answer((_) => 'Notes (1).pdf');

    final name = await DownloadService.saveToDownloads(pdf);

    expect(name, 'Notes (1).pdf');
    expect(calls.single.method, 'saveToDownloads');
    expect(calls.single.arguments, {'path': pdf.path, 'name': 'Notes.pdf'});
  });

  test('a denied permission gets a clear message', () {
    answer((_) => throw PlatformException(code: 'permission_denied'));

    expect(
      DownloadService.saveToDownloads(pdf),
      throwsA(
        isA<DownloadException>().having(
          (e) => e.message,
          'message',
          contains('Allow storage access'),
        ),
      ),
    );
  });

  test('other failures keep the reason', () {
    answer(
      (_) =>
          throw PlatformException(code: 'save_failed', message: 'Disk full.'),
    );

    expect(
      DownloadService.saveToDownloads(pdf),
      throwsA(
        isA<DownloadException>().having(
          (e) => e.message,
          'message',
          'Could not save to Downloads. Disk full.',
        ),
      ),
    );
  });

  testWidgets('Download button saves once and turns into Saved', (
    tester,
  ) async {
    answer((_) => 'Notes.pdf');
    await tester.pumpWidget(
      MaterialApp(
        home: ResultScreen(file: pdf, pageCount: 1, coverPath: pdf.path),
      ),
    );

    await tester.tap(find.text('Download'));
    await tester.pump();
    await tester.pump();

    expect(find.text('Saved to Downloads as Notes.pdf'), findsOneWidget);
    expect(find.text('Saved'), findsOneWidget);

    // Already saved: another tap does nothing.
    await tester.tap(find.text('Saved'));
    await tester.pump();
    expect(calls, hasLength(1));
  });
}
