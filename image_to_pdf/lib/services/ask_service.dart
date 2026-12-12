import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

/// One message in the Ask AI chat: a question or an answer.
class ChatMessage {
  const ChatMessage({required this.fromUser, required this.text});

  final bool fromUser;
  final String text;
}

/// Sends a PDF and the chat so far to the ask server (../ask_server),
/// which asks Claude. The API key stays on the server.
class AskService {
  AskService._();

  /// The phone reaches the server through `adb reverse tcp:8787 tcp:8787`.
  static const _url = 'http://127.0.0.1:8787/ask';

  static Future<String> ask(File pdf, List<ChatMessage> chat) async {
    try {
      final response = await http
          .post(
            Uri.parse(_url),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'pdf': base64Encode(await pdf.readAsBytes()),
              'messages': [
                for (final m in chat)
                  {'role': m.fromUser ? 'user' : 'assistant', 'text': m.text},
              ],
            }),
          )
          .timeout(const Duration(minutes: 2));

      // utf8: keeps Hindi letters and ₹ intact.
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      if (response.statusCode == 200) return data['answer'] as String;
      throw AskException(data['error'] as String);
    } on AskException {
      rethrow;
    } catch (_) {
      throw const AskException('Could not reach the AI server.');
    }
  }
}

class AskException implements Exception {
  const AskException(this.message);
  final String message;

  @override
  String toString() => message;
}
