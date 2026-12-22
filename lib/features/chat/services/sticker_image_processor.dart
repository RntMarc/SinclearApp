import 'dart:convert';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:logging/logging.dart';

import 'sticker_webp_encoder.dart';

/// Standard API image limits applied to stickers.
const int kStickerMaxDimension = 1000;
const int kStickerMaxBytes = 200 * 1024;

final _log = Logger('chat.sticker');

/// Result of preparing incoming image bytes as a chat sticker.
sealed class StickerProcessResult {
  const StickerProcessResult();
}

/// Ready-to-preview / ready-to-send static sticker with real transparency.
final class StickerPrepared extends StickerProcessResult {
  final Uint8List bytes;
  final String base64;
  final String mimeType;
  final int width;
  final int height;

  const StickerPrepared({
    required this.bytes,
    required this.base64,
    required this.mimeType,
    required this.width,
    required this.height,
  });

  String get dataUri => 'data:$mimeType;base64,$base64';
}

/// Rejected because the input is animated (GIF / APNG / animated WebP).
final class StickerAnimatedError extends StickerProcessResult {
  const StickerAnimatedError();
}

/// Rejected because no pixel has alpha < fully opaque.
final class StickerMissingAlphaError extends StickerProcessResult {
  const StickerMissingAlphaError();
}

/// Rejected because the bytes are not a supported/decodable image.
final class StickerInvalidError extends StickerProcessResult {
  const StickerInvalidError();
}

/// Rejected because the sticker could not be compressed below 200 KB.
final class StickerTooLargeError extends StickerProcessResult {
  const StickerTooLargeError();
}

/// Sniffs `image/png` or `image/webp` from magic bytes.
String? sniffStickerMimeType(Uint8List bytes) {
  if (bytes.length >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47 &&
      bytes[4] == 0x0D &&
      bytes[5] == 0x0A &&
      bytes[6] == 0x1A &&
      bytes[7] == 0x0A) {
    return 'image/png';
  }
  if (bytes.length >= 12 &&
      bytes[0] == 0x52 && // R
      bytes[1] == 0x49 && // I
      bytes[2] == 0x46 && // F
      bytes[3] == 0x46 && // F
      bytes[8] == 0x57 && // W
      bytes[9] == 0x45 && // E
      bytes[10] == 0x42 && // B
      bytes[11] == 0x50) {
    return 'image/webp';
  }
  return null;
}

/// Detects GIF, APNG (`acTL` before `IDAT`), and animated WebP (`VP8X`
/// animation flag or `ANIM`/`ANMF` chunk).
bool isAnimatedStickerBytes(Uint8List bytes) {
  if (_isAnimatedPng(bytes)) return true;
  if (_isAnimatedWebp(bytes)) return true;
  if (_isAnimatedGif(bytes)) return true;
  return false;
}

bool _isAnimatedPng(Uint8List bytes) {
  if (sniffStickerMimeType(bytes) != 'image/png') return false;
  var offset = 8;
  while (offset + 8 <= bytes.length) {
    final len = _readUint32BE(bytes, offset);
    final type = String.fromCharCodes(bytes.sublist(offset + 4, offset + 8));
    if (type == 'acTL') return true;
    if (type == 'IDAT' || type == 'IEND') return false;
    final next = offset + 12 + len;
    if (len < 0 || next > bytes.length) return false;
    offset = next;
  }
  return false;
}

bool _isAnimatedWebp(Uint8List bytes) {
  if (sniffStickerMimeType(bytes) != 'image/webp') return false;
  var offset = 12;
  while (offset + 8 <= bytes.length) {
    final fourCc = String.fromCharCodes(bytes.sublist(offset, offset + 4));
    final size = _readUint32LE(bytes, offset + 4);
    if (fourCc == 'ANIM' || fourCc == 'ANMF') return true;
    if (fourCc == 'VP8X' && size >= 1 && offset + 9 <= bytes.length) {
      if ((bytes[offset + 8] & 0x02) != 0) return true;
    }
    final step = 8 + size + (size & 1);
    if (size < 0 || offset + step > bytes.length) return false;
    offset += step;
  }
  return false;
}

bool _isAnimatedGif(Uint8List bytes) {
  if (bytes.length < 6) return false;
  final header = String.fromCharCodes(bytes.sublist(0, 6));
  if (header != 'GIF87a' && header != 'GIF89a') return false;
  try {
    final decoded = img.decodeGif(bytes);
    return decoded != null && decoded.numFrames > 1;
  } catch (_) {
    return false;
  }
}

int _readUint32BE(Uint8List bytes, int offset) =>
    (bytes[offset] << 24) |
    (bytes[offset + 1] << 16) |
    (bytes[offset + 2] << 8) |
    bytes[offset + 3];

int _readUint32LE(Uint8List bytes, int offset) =>
    bytes[offset] |
    (bytes[offset + 1] << 8) |
    (bytes[offset + 2] << 16) |
    (bytes[offset + 3] << 24);

/// Returns `true` as soon as one pixel with alpha below fully opaque is found.
bool hasTransparentPixel(img.Image image) {
  if (!image.hasAlpha && !image.hasPalette) return false;
  for (final pixel in image) {
    if (pixel.a < pixel.maxChannelValue) return true;
  }
  return false;
}

/// Validates and compresses [bytes] into a static PNG/WebP sticker with real
/// transparency fitting within [maxDimension] and [maxBytes].
Future<StickerProcessResult> prepareStickerImage(
  Uint8List bytes, {
  bool allowFirstFrame = false,
  int maxDimension = kStickerMaxDimension,
  int maxBytes = kStickerMaxBytes,
}) async {
  if (bytes.isEmpty) return const StickerInvalidError();

  final animated = isAnimatedStickerBytes(bytes);
  if (animated && !allowFirstFrame) {
    return const StickerAnimatedError();
  }

  img.Image? decoded;
  try {
    decoded = img.decodeImage(bytes);
  } catch (e) {
    _log.warning('prepareStickerImage: decode threw (${bytes.length}B): $e');
    return const StickerInvalidError();
  }
  if (decoded == null) {
    _log.warning('prepareStickerImage: decode failed (${bytes.length}B)');
    return const StickerInvalidError();
  }

  final frame = decoded.numFrames > 1 ? decoded.getFrame(0) : decoded;
  if (!hasTransparentPixel(frame)) {
    return const StickerMissingAlphaError();
  }

  final sniffedMime = sniffStickerMimeType(bytes);
  if (!animated &&
      sniffedMime != null &&
      frame.width <= maxDimension &&
      frame.height <= maxDimension &&
      bytes.length <= maxBytes) {
    return StickerPrepared(
      bytes: bytes,
      base64: base64Encode(bytes),
      mimeType: sniffedMime,
      width: frame.width,
      height: frame.height,
    );
  }

  final steps = _dimensionSteps(frame.width, frame.height, maxDimension);
  for (final targetDim in steps) {
    final resized = _resizeToMax(frame, targetDim);
    final pngBytes = Uint8List.fromList(img.encodePng(resized, level: 9));
    if (pngBytes.length <= maxBytes) {
      return StickerPrepared(
        bytes: pngBytes,
        base64: base64Encode(pngBytes),
        mimeType: 'image/png',
        width: resized.width,
        height: resized.height,
      );
    }

    // On Web, Canvas WebP keeps alpha at much smaller byte sizes than PNG.
    for (final quality in const [0.85, 0.72, 0.6, 0.48]) {
      final webpBytes = await encodeWebpWithAlpha(pngBytes, quality: quality);
      if (webpBytes == null) break;
      if (webpBytes.length <= maxBytes) {
        return StickerPrepared(
          bytes: webpBytes,
          base64: base64Encode(webpBytes),
          mimeType: 'image/webp',
          width: resized.width,
          height: resized.height,
        );
      }
    }
  }

  return const StickerTooLargeError();
}

List<int> _dimensionSteps(int width, int height, int maxDimension) {
  final currentMax = width >= height ? width : height;
  final start = currentMax > maxDimension ? maxDimension : currentMax;
  final candidates = <int>[start, 768, 640, 512, 384, 256, 192];
  return {
    for (final value in candidates)
      if (value <= start) value,
  }.toList();
}

img.Image _resizeToMax(img.Image source, int maxDimension) {
  if (source.width <= maxDimension && source.height <= maxDimension) {
    return source;
  }
  return img.copyResize(
    source,
    width: source.width >= source.height ? maxDimension : null,
    height: source.height >= source.width ? maxDimension : null,
    interpolation: img.Interpolation.linear,
  );
}
