import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

typedef StickerBytesCallback = void Function(Uint8List bytes, String? mimeType);

/// Registers broad browser `paste` and `drop` listeners so stickers pasted
/// from keyboard apps (e.g. iOS Safari Memojis, desktop clipboards) or dragged
/// into the chat flow through the shared sticker pipeline.
void Function() registerStickerInputListeners(
  StickerBytesCallback onImageBytes,
) {
  final pasteHandler = ((web.Event rawEvent) {
    final event = rawEvent as web.ClipboardEvent;
    final data = event.clipboardData;
    if (data == null) return;
    if (_handleDataTransfer(data, onImageBytes)) {
      event.preventDefault();
      return;
    }
    // Fallback for Safari/HTML pastes containing <img src="data:image/...">.
    final html = data.getData('text/html');
    final dataUri = _extractFirstImageDataUri(html);
    if (dataUri != null) {
      final decoded = _decodeDataUri(dataUri);
      if (decoded != null) {
        event.preventDefault();
        onImageBytes(decoded.$1, decoded.$2);
      }
    }
  }).toJS;

  final dragOverHandler = ((web.Event rawEvent) {
    final event = rawEvent as web.DragEvent;
    final data = event.dataTransfer;
    if (data != null && _hasFileType(data)) {
      event.preventDefault();
    }
  }).toJS;

  final dropHandler = ((web.Event rawEvent) {
    final event = rawEvent as web.DragEvent;
    final data = event.dataTransfer;
    if (data == null) return;
    if (_handleDataTransfer(data, onImageBytes)) {
      event.preventDefault();
    }
  }).toJS;

  web.window.addEventListener('paste', pasteHandler);
  web.window.addEventListener('dragover', dragOverHandler);
  web.window.addEventListener('drop', dropHandler);

  return () {
    web.window.removeEventListener('paste', pasteHandler);
    web.window.removeEventListener('dragover', dragOverHandler);
    web.window.removeEventListener('drop', dropHandler);
  };
}

bool _hasFileType(web.DataTransfer data) {
  final types = data.types.toDart;
  for (final type in types) {
    if (type.toDart == 'Files') return true;
  }
  return false;
}

bool _handleDataTransfer(
  web.DataTransfer data,
  StickerBytesCallback onImageBytes,
) {
  final files = data.files;
  for (var i = 0; i < files.length; i++) {
    final file = files.item(i);
    if (file == null) continue;
    final mime = file.type;
    if (!mime.startsWith('image/')) continue;
    unawaited(_readFile(file, mime, onImageBytes));
    return true;
  }

  final items = data.items;
  for (var i = 0; i < items.length; i++) {
    final item = items[i];
    if (item.kind != 'file' || !item.type.startsWith('image/')) continue;
    final file = item.getAsFile();
    if (file == null) continue;
    unawaited(_readFile(file, item.type, onImageBytes));
    return true;
  }
  return false;
}

Future<void> _readFile(
  web.File file,
  String mime,
  StickerBytesCallback onImageBytes,
) async {
  try {
    final buffer = await file.arrayBuffer().toDart;
    final bytes = buffer.toDart.asUint8List();
    if (bytes.isNotEmpty) {
      onImageBytes(bytes, mime);
    }
  } catch (_) {
    // Ignore unreadable clipboard/drop payloads.
  }
}

String? _extractFirstImageDataUri(String html) {
  if (html.isEmpty) return null;
  final match = RegExp(
    r'''src=["'](data:image/[^"']+)["']''',
    caseSensitive: false,
  ).firstMatch(html);
  return match?.group(1);
}

(Uint8List, String)? _decodeDataUri(String uri) {
  final comma = uri.indexOf(',');
  if (comma < 0) return null;
  final meta = uri.substring(5, comma);
  if (!meta.contains(';base64')) return null;
  final mime = meta.split(';').first;
  try {
    return (base64Decode(uri.substring(comma + 1).trim()), mime);
  } catch (_) {
    return null;
  }
}
