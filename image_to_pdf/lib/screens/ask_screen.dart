import 'dart:io';

import 'package:flutter/material.dart';

import '../core/app_palette.dart';
import '../services/ask_service.dart';
import '../widgets/glass/glass_background.dart';

/// Chat about one PDF: ask questions, Claude answers from the PDF.
class AskScreen extends StatefulWidget {
  const AskScreen({super.key, required this.file});

  final File file;

  @override
  State<AskScreen> createState() => _AskScreenState();
}

class _AskScreenState extends State<AskScreen> {
  final _input = TextEditingController();
  final _chat = <ChatMessage>[];
  bool _waiting = false;
  String? _error;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _send(String text) async {
    final question = text.trim();
    if (question.isEmpty || _waiting) return;

    setState(() {
      _chat.add(ChatMessage(fromUser: true, text: question));
      _waiting = true;
      _error = null;
    });
    _input.clear();

    try {
      final answer = await AskService.ask(widget.file, _chat);
      if (!mounted) return;
      setState(() => _chat.add(ChatMessage(fromUser: false, text: answer)));
    } on AskException catch (e) {
      if (!mounted) return;
      // Put the question back in the box so it can be sent again.
      setState(() {
        _chat.removeLast();
        _error = e.message;
      });
      _input.text = question;
    } finally {
      if (mounted) setState(() => _waiting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GlassBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: const Text('Ask your PDF')),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(child: _chat.isEmpty ? _buildStart() : _buildChat()),
              if (_waiting) const LinearProgressIndicator(minHeight: 2),
              if (_error != null) Text(_error!),
              _buildInput(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStart() {
    final palette = AppPalette.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Icon(Icons.auto_awesome_rounded, size: 40, color: palette.accent),
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: () => _send('Summarize this PDF'),
              child: const Text('Summarize this PDF'),
            ),
            const SizedBox(height: 12),
            Text(
              'Your PDF is sent to Claude AI to get an answer.',
              textAlign: TextAlign.center,
              style: TextStyle(color: palette.textSoft, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChat() {
    return ListView.builder(
      reverse: true, // newest message at the bottom
      padding: const EdgeInsets.all(16),
      itemCount: _chat.length,
      itemBuilder: (_, i) => _Bubble(_chat[_chat.length - 1 - i]),
    );
  }

  Widget _buildInput() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 12),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _input,
              minLines: 1,
              maxLines: 4,
              textInputAction: TextInputAction.send,
              onSubmitted: _send,
              decoration: const InputDecoration(hintText: 'Ask a question'),
            ),
          ),
          IconButton(
            tooltip: 'Send',
            icon: const Icon(Icons.send_rounded),
            onPressed: _waiting ? null : () => _send(_input.text),
          ),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble(this.message);

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final mine = message.fromUser;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 5),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: const BoxConstraints(maxWidth: 300),
        decoration: BoxDecoration(
          color: mine ? palette.heroBottom : palette.surface,
          borderRadius: BorderRadius.circular(18),
        ),
        child: SelectableText(
          message.text,
          style: TextStyle(
            color: mine ? palette.onHero : palette.text,
            fontSize: 15,
            height: 1.4,
          ),
        ),
      ),
    );
  }
}
