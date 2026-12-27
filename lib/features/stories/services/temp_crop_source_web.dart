import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

Future<String> materializeCropSourcePath(
  Uint8List bytes,
  String fallbackPath,
) async {
  try {
    final blob = web.Blob(
      <JSAny>[bytes.toJS].toJS,
      web.BlobPropertyBag(type: 'image/jpeg'),
    );
    return web.URL.createObjectURL(blob);
  } catch (_) {
    return fallbackPath;
  }
}
