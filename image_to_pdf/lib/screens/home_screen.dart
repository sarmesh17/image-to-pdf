import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/pdf_entry.dart';
import '../services/download_service.dart';
import '../services/file_actions.dart';
import '../services/image_service.dart';
import '../services/pdf_service.dart';
import '../widgets/flight/paper_flight.dart';
import 'ask_screen.dart';
import 'editor_screen.dart';
import 'home_view.dart';

/// Start here: scan or pick images, and find the PDFs made before.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<PdfEntry> _pdfs = const [];
  bool _loading = true;
  final GlobalKey _cameraArt = GlobalKey();
  final GlobalKey _galleryArt = GlobalKey();

  @override
  void initState() {
    super.initState();
    _loadPdfs();
    _recoverLostImages();
  }

  Future<void> _loadPdfs() async {
    final pdfs = await PdfService.listPdfs();
    if (!mounted) return;
    setState(() {
      _pdfs = pdfs;
      _loading = false;
    });
  }

  Future<void> _recoverLostImages() async {
    final paths = await ImageService.recoverLostImages();
    if (paths.isNotEmpty && mounted) _openEditor(paths);
  }

  Future<void> _pickFromCamera() async {
    try {
      final path = await ImageService.fromCamera();
      if (path != null) _openEditor([path], flyFrom: _cameraArt);
    } on PlatformException catch (e) {
      _showMessage(_pickerError(e, 'camera'));
    }
  }

  Future<void> _pickFromGallery() async {
    try {
      final paths = await ImageService.fromGallery();
      if (paths.isNotEmpty) _openEditor(paths, flyFrom: _galleryArt);
    } on PlatformException catch (e) {
      _showMessage(_pickerError(e, 'photos'));
    }
  }

  /// Opens the editor with [paths]. With [flyFrom], the photos fly out of
  /// that drawing like sheets of paper and land on their pages.
  Future<void> _openEditor(List<String> paths, {GlobalKey? flyFrom}) async {
    if (!mounted) return;
    PageArrival? arrival;
    final art = globalRectOf(flyFrom?.currentContext);
    if (art != null && !MediaQuery.disableAnimationsOf(context)) {
      await EditorScreen.warmUp(context, paths.take(EditorScreen.maxFlying));
      if (!mounted) return;
      arrival = PageArrival([
        SheetPose(
          Rect.fromCenter(center: art.center, width: 46, height: 58),
          angle: -0.12,
          margin: 3,
          radius: 7,
          opacity: 0,
        ),
      ]);
    }
    await Navigator.of(
      context,
    ).push(EditorScreen.route(paths, arrival: arrival));
    _loadPdfs();
  }

  Future<void> _open(File file) async {
    final error = await FileActions.open(file);
    if (error != null) _showMessage(error);
  }

  Future<void> _download(File file) async {
    try {
      final name = await DownloadService.saveToDownloads(file);
      _showMessage('Saved to Downloads as $name');
    } on DownloadException catch (e) {
      _showMessage(e.message);
    }
  }

  Future<void> _delete(File file) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete PDF?'),
        content: Text('"${FileActions.displayName(file)}" will be removed.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await PdfService.delete(file);
    _loadPdfs();
  }

  String _pickerError(PlatformException e, String what) {
    if (e.code.contains('access_denied')) {
      return 'Allow $what access in Settings to continue.';
    }
    return e.message ?? 'Something went wrong.';
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: HomeView(
        pdfs: _pdfs,
        loading: _loading,
        onRefresh: _loadPdfs,
        onCamera: _pickFromCamera,
        onGallery: _pickFromGallery,
        cameraArtKey: _cameraArt,
        galleryArtKey: _galleryArt,
        onOpen: (pdf) => _open(pdf.file),
        onShare: (pdf) => FileActions.share(pdf.file),
        onDownload: DownloadService.isSupported
            ? (pdf) => _download(pdf.file)
            : null,
        onAsk: (pdf) => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => AskScreen(file: pdf.file)),
        ),
        onDelete: (pdf) => _delete(pdf.file),
      ),
    );
  }
}
