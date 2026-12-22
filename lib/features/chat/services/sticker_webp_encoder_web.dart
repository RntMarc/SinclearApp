import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// Encodes [pngBytes] as WebP (preserving alpha) using the browser's Canvas
/// encoder. Returns `null` if the browser does not support WebP encoding (e.g.
/// older Safari silently falling back to PNG).
Future<Uint8List?> encodeWebpWithAlpha(
  Uint8List pngBytes, {
  required double quality,
}) async {
  try {
    final img = web.HTMLImageElement();
    final completer = Completer<void>();

    img.onload = ((web.Event _) {
      if (!completer.isCompleted) completer.complete();
    }).toJS;
    img.onerror = ((JSAny? _) {
      if (!completer.isCompleted) {
        completer.completeError(StateError('Image decode failed'));
      }
    }).toJS;

    img.src = 'data:image/png;base64,${base64Encode(pngBytes)}';
    await completer.future.timeout(const Duration(seconds: 5));

    final width = img.naturalWidth;
    final height = img.naturalHeight;
    if (width <= 0 || height <= 0) return null;

    final canvas = web.HTMLCanvasElement()
      ..width = width
      ..height = height;
    final ctx = canvas.context2D;
    ctx.clearRect(0, 0, width, height);
    ctx.drawImage(img, 0, 0);

    final dataUrl = canvas.toDataURL('image/webp', quality.toJS);
    const prefix = 'data:image/webp;base64,';
    if (!dataUrl.startsWith(prefix)) return null;
    return base64Decode(dataUrl.substring(prefix.length));
  } catch (_) {
    return null;
  }
}
