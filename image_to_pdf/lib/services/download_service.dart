import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

/// Copies a finished PDF into the phone's public Downloads folder, where
/// file managers and other apps can find it. PDFs are otherwise kept in
/// the app's own storage.
///
/// Android only: the copy is done in MainActivity.kt.
class DownloadService {
  DownloadService._();

  @visibleForTesting
  static const channel = MethodChannel('image_to_pdf/downloads');

  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Saves a copy of [file] in Downloads and returns the name it got
  /// there: Android adds " (1)" when the name is already taken.
  static Future<String> saveToDownloads(File file) async {
    final name = p.basename(file.path);
    try {
      final saved = await channel.invokeMethod<String>('saveToDownloads', {
        'path': file.path,
        'name': name,
      });
      return saved ?? name;
    } on PlatformException catch (e) {
      if (e.code == 'permission_denied') {
        throw const DownloadException(
          'Allow storage access to save PDFs to Downloads.',
        );
      }
      throw DownloadException(
        'Could not save to Downloads. ${e.message ?? ''}'.trim(),
      );
    } on MissingPluginException {
      throw const DownloadException(
        'Saving to Downloads is not available on this device.',
      );
    }
  }
}

class DownloadException implements Exception {
  const DownloadException(this.message);
  final String message;

  @override
  String toString() => message;
}
