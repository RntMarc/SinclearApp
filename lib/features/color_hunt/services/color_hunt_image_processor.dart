import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';

/// Verarbeitet Live-Kamera-Aufnahmen für Color Hunt:
/// 1. Strikte Live-Kamera (kein Galerie-Upload)
/// 2. 1:1-Zuschnitt (auf Mobile über `image_cropper`, sonst zentrierter 1:1-Crop)
/// 3. Kompression auf max. 1080×1080 px, Ziel ~180–240 KB, hartes Limit 340 KB.
class ColorHuntImageProcessor {
  static const int maxDimension = 1080;
  static const int targetBytes = 230 * 1024;
  static const int hardMaxBytes = 340 * 1024;

  static Future<Uint8List?> captureAndPrepareSquarePhoto() async {
    final picker = ImagePicker();
    if (!picker.supportsImageSource(ImageSource.camera)) {
      return null;
    }

    XFile? captured;
    try {
      captured = await picker.pickImage(
        source: ImageSource.camera,
        preferredCameraDevice: CameraDevice.rear,
        maxWidth: 2048,
        maxHeight: 2048,
      );
    } catch (e, st) {
      developer.log(
        'ColorHunt camera capture failed',
        error: e,
        stackTrace: st,
        name: 'color_hunt',
      );
      return null;
    }
    if (captured == null) return null;

    Uint8List rawBytes;
    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS)) {
      final cropped = await _cropSquareMobile(captured.path);
      if (cropped == null) return null;
      rawBytes = await cropped.readAsBytes();
    } else {
      rawBytes = await captured.readAsBytes();
    }

    return compute(_processSquareIsolate, rawBytes);
  }

  static Future<CroppedFile?> _cropSquareMobile(String sourcePath) async {
    try {
      return await ImageCropper().cropImage(
        sourcePath: sourcePath,
        aspectRatio: const CropAspectRatio(ratioX: 1, ratioY: 1),
        compressFormat: ImageCompressFormat.jpg,
        compressQuality: 92,
        uiSettings: <PlatformUiSettings>[
          AndroidUiSettings(
            toolbarTitle: 'Foto zuschneiden (1:1)',
            lockAspectRatio: true,
            hideBottomControls: true,
          ),
          IOSUiSettings(
            title: 'Foto zuschneiden (1:1)',
            aspectRatioLockEnabled: true,
            resetAspectRatioEnabled: false,
          ),
        ],
      );
    } catch (e, st) {
      developer.log(
        'ColorHunt image_cropper failed, falling back to center crop',
        error: e,
        stackTrace: st,
        name: 'color_hunt',
      );
      return CroppedFile(sourcePath);
    }
  }
}

Uint8List? _processSquareIsolate(Uint8List input) {
  final decoded = img.decodeImage(input);
  if (decoded == null) return null;

  final baked = img.bakeOrientation(decoded);
  final minSide = baked.width < baked.height ? baked.width : baked.height;
  final targetSide = minSide > ColorHuntImageProcessor.maxDimension
      ? ColorHuntImageProcessor.maxDimension
      : minSide;

  final squared = img.copyResizeCropSquare(
    baked,
    size: targetSide,
    interpolation: img.Interpolation.linear,
  );

  for (final quality in const <int>[86, 78, 70, 62, 54, 45]) {
    final encoded = Uint8List.fromList(
      img.encodeJpg(squared, quality: quality),
    );
    if (encoded.lengthInBytes <= ColorHuntImageProcessor.targetBytes) {
      return encoded;
    }
    if (quality == 45 &&
        encoded.lengthInBytes <= ColorHuntImageProcessor.hardMaxBytes) {
      return encoded;
    }
  }

  // Fallback: leicht verkleinern falls extrem detailreich
  final smaller = img.copyResize(squared, width: 840, height: 840);
  return Uint8List.fromList(img.encodeJpg(smaller, quality: 72));
}
