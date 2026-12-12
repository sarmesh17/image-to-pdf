import 'dart:io';

import 'package:image_picker/image_picker.dart';

/// Picks images from the camera or the gallery.
///
/// Images are downscaled to about 300 dpi at A4 width and re-encoded at 85%
/// quality, so a 10 page PDF stays a few MB instead of 50+ MB.
class ImageService {
  ImageService._();

  static final ImagePicker _picker = ImagePicker();

  static const double _maxSide = 2480;
  static const int _quality = 85;

  /// Opens the camera and returns the path of the photo, or null if cancelled.
  static Future<String?> fromCamera() async {
    final file = await _picker.pickImage(
      source: ImageSource.camera,
      maxWidth: _maxSide,
      maxHeight: _maxSide,
      imageQuality: _quality,
      preferredCameraDevice: CameraDevice.rear,
    );
    return file?.path;
  }

  /// Opens the gallery with multi-select and returns the chosen paths.
  static Future<List<String>> fromGallery() async {
    final files = await _picker.pickMultiImage(
      maxWidth: _maxSide,
      maxHeight: _maxSide,
      imageQuality: _quality,
    );
    return files.map((f) => f.path).toList();
  }

  /// Android can kill the app while the camera is open. This brings back the
  /// photos picked before that happened. Returns an empty list elsewhere.
  static Future<List<String>> recoverLostImages() async {
    if (!Platform.isAndroid) return const [];
    final response = await _picker.retrieveLostData();
    if (response.isEmpty) return const [];
    return (response.files ?? const <XFile>[]).map((f) => f.path).toList();
  }
}
