import 'dart:io';

import 'package:path/path.dart' as p;

/// A saved PDF as the home screen lists it.
class PdfEntry {
  const PdfEntry({
    required this.file,
    required this.sizeBytes,
    required this.modified,
    this.pageCount,
    this.coverPath,
  });

  final File file;
  final int sizeBytes;
  final DateTime modified;

  /// Unknown for PDFs made before page counts were recorded.
  final int? pageCount;

  /// A small copy of the first image, when there is one.
  final String? coverPath;

  String get name => p.basenameWithoutExtension(file.path);
}
