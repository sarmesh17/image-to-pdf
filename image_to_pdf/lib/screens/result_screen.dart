import 'dart:io';

import 'package:flutter/material.dart';

import '../core/app_palette.dart';
import '../services/download_service.dart';
import '../services/file_actions.dart';
import '../widgets/forge/document_sheet.dart';
import '../widgets/glass/entrance.dart';
import '../widgets/glass/glass_background.dart';
import '../widgets/glass/hero_button.dart';
import 'ask_screen.dart';

/// Shown after a PDF is created: open it, save it to Downloads, share it,
/// ask AI about it, or go back home.
class ResultScreen extends StatelessWidget {
  const ResultScreen({
    super.key,
    required this.file,
    required this.pageCount,
    required this.coverPath,
  });

  final File file;
  final int pageCount;

  /// First image of the PDF, shown on the sheet.
  final String coverPath;

  /// The sheet flies here from the converting animation.
  static const heroTag = 'pdf-sheet';

  static Route<void> route({
    required File file,
    required int pageCount,
    required String coverPath,
  }) {
    return PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 750),
      pageBuilder: (_, _, _) =>
          ResultScreen(file: file, pageCount: pageCount, coverPath: coverPath),
      transitionsBuilder: (_, animation, _, child) => FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
        child: child,
      ),
    );
  }

  Future<void> _open(BuildContext context) async {
    final error = await FileActions.open(file);
    if (error != null && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error)));
    }
  }

  /// The editor is still under this screen: go straight back home.
  void _goHome(BuildContext context) {
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final size = FileActions.sizeLabel(file.lengthSync());
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _goHome(context);
      },
      child: GlassBackground(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
              child: Column(
                children: [
                  const Spacer(),
                  Hero(
                    tag: heroTag,
                    child: DocumentSheet(
                      width: 150,
                      imagePath: coverPath,
                      badgeScale: 1,
                      badgeOpacity: 1,
                    ),
                  ),
                  const SizedBox(height: 32),
                  // After the sheet has landed.
                  Entrance(
                    delay: const Duration(milliseconds: 350),
                    child: Column(
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.check_circle_rounded,
                              color: palette.success,
                              size: 26,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                'Your PDF is ready',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: palette.text,
                                  fontSize: 24,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          FileActions.displayName(file),
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: palette.text,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '$pageCount ${pageCount == 1 ? 'page' : 'pages'}'
                          ' · $size',
                          style: TextStyle(
                            color: palette.textSoft,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  Entrance(
                    delay: const Duration(milliseconds: 450),
                    child: Column(
                      children: [
                        HeroButton(
                          label: 'Open PDF',
                          icon: Icons.open_in_new_rounded,
                          onPressed: () => _open(context),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            if (DownloadService.isSupported) ...[
                              Expanded(child: _DownloadButton(file: file)),
                              const SizedBox(width: 10),
                            ],
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () => FileActions.share(file),
                                icon: const Icon(Icons.ios_share_rounded),
                                label: const Text('Share'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => AskScreen(file: file),
                              ),
                            ),
                            icon: const Icon(Icons.auto_awesome_rounded),
                            label: const Text('Ask AI'),
                          ),
                        ),
                        const SizedBox(height: 4),
                        TextButton(
                          onPressed: () => _goHome(context),
                          child: const Text('Done'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Saves a copy to the phone's Downloads folder. Turns into "Saved" once
/// done, so a second tap doesn't make a duplicate.
class _DownloadButton extends StatefulWidget {
  const _DownloadButton({required this.file});

  final File file;

  @override
  State<_DownloadButton> createState() => _DownloadButtonState();
}

class _DownloadButtonState extends State<_DownloadButton> {
  bool _busy = false;
  bool _saved = false;

  Future<void> _save() async {
    setState(() => _busy = true);
    String message;
    try {
      final name = await DownloadService.saveToDownloads(widget.file);
      _saved = true;
      message = 'Saved to Downloads as $name';
    } on DownloadException catch (e) {
      message = e.message;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final Widget icon;
    if (_busy) {
      icon = const SizedBox.square(
        dimension: 18,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    } else if (_saved) {
      icon = Icon(Icons.check_rounded, color: palette.success);
    } else {
      icon = const Icon(Icons.download_rounded);
    }
    return OutlinedButton.icon(
      onPressed: _busy || _saved ? null : _save,
      icon: icon,
      label: Text(_saved ? 'Saved' : 'Download'),
    );
  }
}
