import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image_to_pdf/core/app_palette.dart';
import 'package:image_to_pdf/core/app_theme.dart';
import 'package:image_to_pdf/models/pdf_entry.dart';
import 'package:image_to_pdf/screens/ask_screen.dart';
import 'package:image_to_pdf/screens/home_view.dart';

/// The Ask AI chat, with a fake ask server: no network, no cost.
void main() {
  late File pdf;

  setUpAll(() {
    final dir = Directory.systemTemp.createTempSync('ask');
    pdf = File('${dir.path}/bill.pdf')..writeAsBytesSync([1, 2, 3]);
  });

  tearDownAll(() => pdf.parent.deleteSync(recursive: true));

  Widget app(Widget home) =>
      MaterialApp(theme: AppTheme.glass(AppPalette.light), home: home);

  /// Lets the fake server answer: reading the PDF is real file work.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('asks with the PDF and the whole chat, shows the answers', (
    tester,
  ) async {
    final sent = <Map<String, dynamic>>[];
    final server = MockClient((request) async {
      sent.add(jsonDecode(request.body) as Map<String, dynamic>);
      final answer = 'Answer ${sent.length}: total ₹450 (page 1)';
      return http.Response.bytes(
        utf8.encode(jsonEncode({'answer': answer})),
        200,
      );
    });

    await http.runWithClient(() async {
      await tester.pumpWidget(app(AskScreen(file: pdf)));
      await tester.tap(find.text('Summarize this PDF'));
      await settle(tester);
      expect(find.text('Answer 1: total ₹450 (page 1)'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '  total kitna hai?  ');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await settle(tester);
      expect(find.text('Answer 2: total ₹450 (page 1)'), findsOneWidget);
    }, () => server);

    expect(sent.last['pdf'], base64Encode([1, 2, 3]));
    expect(sent.last['messages'], [
      {'role': 'user', 'text': 'Summarize this PDF'},
      {'role': 'assistant', 'text': 'Answer 1: total ₹450 (page 1)'},
      {'role': 'user', 'text': 'total kitna hai?'},
    ]);
  });

  testWidgets('one question at a time', (tester) async {
    final reply = Completer<http.Response>();
    var calls = 0;
    final server = MockClient((_) {
      calls++;
      return reply.future;
    });

    await http.runWithClient(() async {
      await tester.pumpWidget(app(AskScreen(file: pdf)));
      await tester.tap(find.text('Summarize this PDF'));
      await settle(tester);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'date kya hai?');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await settle(tester);
      expect(calls, 1);

      reply.complete(http.Response(jsonEncode({'answer': 'Done'}), 200));
      await settle(tester);
      expect(find.byType(LinearProgressIndicator), findsNothing);
    }, () => server);
  });

  testWidgets('on an error the question goes back in the box', (tester) async {
    final server = MockClient(
      (_) async => http.Response(
        jsonEncode({'error': 'The AI is not available right now.'}),
        500,
      ),
    );

    await http.runWithClient(() async {
      await tester.pumpWidget(app(AskScreen(file: pdf)));
      await tester.enterText(find.byType(TextField), 'kaunsi dukan?');
      await tester.tap(find.byTooltip('Send'));
      await settle(tester);
    }, () => server);

    expect(find.text('The AI is not available right now.'), findsOneWidget);
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, 'kaunsi dukan?');
    // The failed question is not left in the chat.
    expect(find.text('Summarize this PDF'), findsOneWidget);
  });

  testWidgets('server not running', (tester) async {
    final server = MockClient(
      (_) async => throw const SocketException('Connection refused'),
    );

    await http.runWithClient(() async {
      await tester.pumpWidget(app(AskScreen(file: pdf)));
      await tester.tap(find.text('Summarize this PDF'));
      await settle(tester);
    }, () => server);

    expect(find.text('Could not reach the AI server.'), findsOneWidget);
  });

  testWidgets('leaving while waiting does not crash', (tester) async {
    final reply = Completer<http.Response>();
    final server = MockClient((_) => reply.future);

    await http.runWithClient(() async {
      await tester.pumpWidget(
        app(
          Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => AskScreen(file: pdf)),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Summarize this PDF'));
      await settle(tester);

      await tester.pageBack();
      await tester.pumpAndSettle();
      reply.complete(http.Response(jsonEncode({'answer': 'Late'}), 200));
      await settle(tester);
    }, () => server);

    expect(tester.takeException(), isNull);
  });

  testWidgets('small phone with the keyboard open', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(app(AskScreen(file: pdf)));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('Ask AI in the home menu', (tester) async {
    PdfEntry? asked;
    final entry = PdfEntry(file: pdf, sizeBytes: 3, modified: DateTime.now());
    Widget home({ValueChanged<PdfEntry>? onAsk}) => app(
      Scaffold(
        body: HomeView(
          pdfs: [entry],
          onCamera: () {},
          onGallery: () {},
          onOpen: (_) {},
          onShare: (_) {},
          onDelete: (_) {},
          onAsk: onAsk,
        ),
      ),
    );

    // Without onAsk the menu has no Ask AI.
    await tester.pumpWidget(home());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    expect(find.text('Ask AI'), findsNothing);
    await tester.tapAt(Offset.zero);
    await tester.pumpAndSettle();

    await tester.pumpWidget(home(onAsk: (pdf) => asked = pdf));
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ask AI'));
    await tester.pumpAndSettle();
    expect(asked, entry);
  });
}
