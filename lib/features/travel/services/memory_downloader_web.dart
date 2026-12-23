import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

Future<void> saveMemoryImageToDevice({
  required Uint8List bytes,
  required String filename,
  required String mimeType,
}) async {
  _triggerDownload(bytes, filename, mimeType);
}

Future<void> saveMemoryZipToDevice({
  required Uint8List bytes,
  required String filename,
}) async {
  _triggerDownload(bytes, filename, 'application/zip');
}

void _triggerDownload(Uint8List bytes, String filename, String mimeType) {
  final blob = web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: mimeType));
  final url = web.URL.createObjectURL(blob);
  final anchor = web.document.createElement('a') as web.HTMLAnchorElement
    ..href = url
    ..download = filename
    ..style.display = 'none';
  web.document.body?.appendChild(anchor);
  anchor.click();
  anchor.remove();
  web.URL.revokeObjectURL(url);
}
