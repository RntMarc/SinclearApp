import 'dart:typed_data';

/// Native/VM stub: `package:image` does not encode WebP directly, so callers
/// fall back to PNG compression with progressive downscaling.
Future<Uint8List?> encodeWebpWithAlpha(
  Uint8List pngBytes, {
  required double quality,
}) async => null;
