import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sinclear_beyond/features/travel/services/memory_downloader.dart';

void main() {
  group('detectImageFormat', () {
    test('detects PNG magic bytes', () {
      final bytes = Uint8List.fromList([
        0x89,
        0x50,
        0x4E,
        0x47,
        0x0D,
        0x0A,
        0x1A,
        0x0A,
      ]);
      final format = detectImageFormat(bytes);
      expect(format.extension, 'png');
      expect(format.mimeType, 'image/png');
    });

    test('detects WebP magic bytes', () {
      final bytes = Uint8List.fromList([
        0x52,
        0x49,
        0x46,
        0x46,
        0x00,
        0x00,
        0x00,
        0x00,
        0x57,
        0x45,
        0x42,
        0x50,
      ]);
      final format = detectImageFormat(bytes);
      expect(format.extension, 'webp');
      expect(format.mimeType, 'image/webp');
    });

    test('falls back to JPEG for unknown bytes', () {
      final bytes = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0]);
      final format = detectImageFormat(bytes);
      expect(format.extension, 'jpg');
      expect(format.mimeType, 'image/jpeg');
    });
  });
}
