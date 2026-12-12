import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/pdf_entry.dart';
import '../models/pdf_options.dart';

/// Builds, lists and deletes the PDFs made by the app.
///
/// Next to the PDFs, a hidden folder keeps a few details of each one for
/// the home screen: its page count and a small picture of its first page.
class PdfService {
  PdfService._();

  static const _detailsFolder = '.details';

  /// Width of the saved cover pictures, in pixels.
  static const coverWidth = 240;

  /// Folder inside app storage where every PDF is saved.
  static Future<Directory> pdfDirectory() async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(base.path, 'pdfs'));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  /// Turns [imagePaths] (in order, one image per page) into a PDF file.
  ///
  /// The heavy work runs on a background isolate so animations keep running
  /// smoothly while the PDF is being made. [onProgress] gets the real
  /// progress from 0 to 1 as pages are processed.
  static Future<File> createPdf({
    required List<String> imagePaths,
    required String fileName,
    PdfOptions options = const PdfOptions(),
    void Function(double progress)? onProgress,
  }) async {
    if (imagePaths.isEmpty) {
      throw ArgumentError('Pick at least one image.');
    }
    final dir = await pdfDirectory();
    final outPath = await _uniquePath(dir, _sanitize(fileName));
    final title = p.basenameWithoutExtension(outPath);
    final paths = List<String>.of(imagePaths);

    final bytes = await _buildInBackground(paths, options, title, onProgress);
    final file = await File(outPath).writeAsBytes(bytes, flush: true);
    await saveDetails(file, paths);
    onProgress?.call(1);
    return file;
  }

  /// Saves [pdf]'s page count and a small copy of its first image. Never
  /// fails: without them the home screen just shows a plain PDF icon.
  @visibleForTesting
  static Future<void> saveDetails(File pdf, List<String> imagePaths) async {
    try {
      final info = _infoFile(pdf);
      await info.parent.create(recursive: true);
      // Left over from an earlier PDF of the same name.
      final old = (await _readDetails(pdf)).cover;
      if (old != null) await File(old).delete();

      // A new name every time: the image cache keys pictures by path.
      String? cover =
          '${p.basenameWithoutExtension(pdf.path)}-'
          '${DateTime.now().microsecondsSinceEpoch}.png';
      try {
        await _saveCover(
          imagePaths.first,
          File(p.join(info.parent.path, cover)),
        );
      } catch (_) {
        cover = null; // the page count is still worth keeping
      }
      await info.writeAsString(
        jsonEncode({'pages': imagePaths.length, 'cover': ?cover}),
        flush: true,
      );
    } catch (_) {
      // Only the home screen's preview is lost.
    }
  }

  /// Decodes [imagePath] straight to [coverWidth] (the engine does this off
  /// the UI thread) and saves it as a PNG.
  static Future<void> _saveCover(String imagePath, File out) async {
    final buffer = await ui.ImmutableBuffer.fromFilePath(imagePath);
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    ui.Codec? codec;
    ui.Image? image;
    try {
      codec = await descriptor.instantiateCodec(
        targetWidth: math.min(coverWidth, descriptor.width),
      );
      image = (await codec.getNextFrame()).image;
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      if (png == null) return;
      await out.writeAsBytes(
        png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
        flush: true,
      );
    } finally {
      image?.dispose();
      codec?.dispose();
      descriptor.dispose();
      buffer.dispose();
    }
  }

  static File _infoFile(File pdf) => File(
    p.join(
      p.dirname(pdf.path),
      _detailsFolder,
      '${p.basenameWithoutExtension(pdf.path)}.json',
    ),
  );

  /// What [saveDetails] saved for [pdf], if anything.
  static Future<({int? pages, String? cover})> _readDetails(File pdf) async {
    try {
      final info = _infoFile(pdf);
      if (!await info.exists()) return (pages: null, cover: null);
      final json = jsonDecode(await info.readAsString());
      if (json is! Map) return (pages: null, cover: null);
      final pages = json['pages'];
      final cover = json['cover'];
      String? coverPath;
      if (cover is String) {
        final file = File(p.join(info.parent.path, cover));
        if (await file.exists()) coverPath = file.path;
      }
      return (pages: pages is int ? pages : null, cover: coverPath);
    } catch (_) {
      return (pages: null, cover: null);
    }
  }

  static Future<Uint8List> _buildInBackground(
    List<String> paths,
    PdfOptions options,
    String title,
    void Function(double progress)? onProgress,
  ) async {
    final port = ReceivePort();
    final isolate = await Isolate.spawn(
      _pdfWorker,
      _PdfJob(port.sendPort, paths, options, title),
      onError: port.sendPort,
      onExit: port.sendPort,
    );
    try {
      await for (final message in port) {
        switch (message) {
          case double progress:
            onProgress?.call(progress);
          case TransferableTypedData data:
            return data.materialize().asUint8List();
          case _PdfFailure(:final message):
            throw PdfBuildException(message);
          case List<Object?> uncaught:
            throw PdfBuildException('${uncaught.first}');
          case null:
            throw const PdfBuildException('PDF worker stopped unexpectedly.');
        }
      }
      throw const PdfBuildException('PDF worker stopped unexpectedly.');
    } finally {
      port.close();
      isolate.kill();
    }
  }

  /// All saved PDFs, newest first.
  static Future<List<PdfEntry>> listPdfs() async =>
      listPdfsIn(await pdfDirectory());

  @visibleForTesting
  static Future<List<PdfEntry>> listPdfsIn(Directory dir) async {
    final files = await dir
        .list()
        .where((e) => e is File && e.path.toLowerCase().endsWith('.pdf'))
        .cast<File>()
        .toList();
    final entries = <PdfEntry>[];
    for (final file in files) {
      final stat = await file.stat();
      final details = await _readDetails(file);
      entries.add(
        PdfEntry(
          file: file,
          sizeBytes: stat.size,
          modified: stat.modified,
          pageCount: details.pages,
          coverPath: details.cover,
        ),
      );
    }
    entries.sort((a, b) => b.modified.compareTo(a.modified));
    return entries;
  }

  /// Deletes the PDF and the details kept for it.
  static Future<void> delete(File file) async {
    final details = await _readDetails(file);
    for (final f in [
      file,
      _infoFile(file),
      if (details.cover != null) File(details.cover!),
    ]) {
      if (await f.exists()) await f.delete();
    }
  }

  /// Default name like "PDF 2026-12-05 16.42".
  static String defaultName() {
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    return 'PDF ${now.year}-${two(now.month)}-${two(now.day)} '
        '${two(now.hour)}.${two(now.minute)}';
  }

  static String _sanitize(String name) {
    final cleaned = name
        .trim()
        .replaceAll(RegExp(r'\.pdf$', caseSensitive: false), '')
        .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), '')
        .trim();
    return cleaned.isEmpty ? defaultName() : cleaned;
  }

  /// "Notes.pdf" -> "Notes (1).pdf" if the name is already taken.
  static Future<String> _uniquePath(Directory dir, String baseName) async {
    var candidate = p.join(dir.path, '$baseName.pdf');
    var i = 1;
    while (await File(candidate).exists()) {
      candidate = p.join(dir.path, '$baseName ($i).pdf');
      i++;
    }
    return candidate;
  }
}

class PdfBuildException implements Exception {
  const PdfBuildException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Everything the worker isolate needs. Plain data only.
class _PdfJob {
  const _PdfJob(this.port, this.paths, this.options, this.title);
  final SendPort port;
  final List<String> paths;
  final PdfOptions options;
  final String title;
}

class _PdfFailure {
  const _PdfFailure(this.message);
  final String message;
}

Future<void> _pdfWorker(_PdfJob job) async {
  try {
    final bytes = await buildPdfBytes(
      job.paths,
      job.options,
      job.title,
      onProgress: job.port.send,
    );
    job.port.send(TransferableTypedData.fromList([bytes]));
  } catch (e) {
    job.port.send(_PdfFailure('$e'));
  }
}

/// Builds the PDF in memory. [onProgress] runs with values from 0 to 0.95:
/// reading the images is the first 10%, laying out the pages up to 90%,
/// and compressing / writing the file the rest.
@visibleForTesting
Future<Uint8List> buildPdfBytes(
  List<String> paths,
  PdfOptions options,
  String title, {
  void Function(double progress)? onProgress,
}) async {
  final doc = pw.Document(title: title, creator: 'Image to PDF');
  final margin = options.withMargin ? 24.0 : 0.0; // points (1/72 inch)
  final total = paths.length;

  for (var i = 0; i < total; i++) {
    final image = pw.MemoryImage(File(paths[i]).readAsBytesSync());
    onProgress?.call((i + 1) / total * 0.1);
    doc.addPage(
      pw.Page(
        pageFormat: _pageFormatFor(image, options.pageSize, margin),
        margin: pw.EdgeInsets.all(margin),
        // Pages are laid out one by one inside save(), so this is called
        // when page i starts: pages before it are done.
        build: (_) {
          onProgress?.call(0.1 + 0.8 * i / total);
          return pw.Center(child: pw.Image(image, fit: pw.BoxFit.contain));
        },
      ),
    );
  }
  final bytes = await doc.save();
  onProgress?.call(0.95);
  return bytes;
}

PdfPageFormat _pageFormatFor(
  pw.ImageProvider image,
  PageSizeOption size,
  double margin,
) {
  // width/height already account for the photo's EXIF rotation.
  final w = (image.width ?? 1).toDouble();
  final h = (image.height ?? 1).toDouble();
  final landscape = w > h;

  switch (size) {
    case PageSizeOption.a4:
      return landscape ? PdfPageFormat.a4.landscape : PdfPageFormat.a4;
    case PageSizeOption.letter:
      return landscape ? PdfPageFormat.letter.landscape : PdfPageFormat.letter;
    case PageSizeOption.fit:
      // Every page shares A4's width so the document scrolls evenly;
      // the height follows the image's shape.
      const pageWidth = 595.0;
      final contentWidth = pageWidth - margin * 2;
      return PdfPageFormat(pageWidth, contentWidth * h / w + margin * 2);
  }
}
