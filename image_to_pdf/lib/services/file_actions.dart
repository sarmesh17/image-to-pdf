import 'dart:io';

import 'package:intl/intl.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';

/// Open / share a saved PDF, plus small display helpers.
class FileActions {
  FileActions._();

  /// Opens the PDF in the phone's PDF viewer.
  /// Returns an error message, or null on success.
  static Future<String?> open(File file) async {
    final result = await OpenFilex.open(file.path, type: 'application/pdf');
    if (result.type == ResultType.done) return null;
    if (result.type == ResultType.noAppToOpen) {
      return 'No PDF viewer found on this phone.';
    }
    return result.message;
  }

  static Future<void> share(File file) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'application/pdf')],
        title: displayName(file),
      ),
    );
  }

  static String displayName(File file) => p.basenameWithoutExtension(file.path);

  static String sizeLabel(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  static String dateLabel(DateTime date) =>
      DateFormat('d MMM yyyy, h:mm a').format(date);
}
