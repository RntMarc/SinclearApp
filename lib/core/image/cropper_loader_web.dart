import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

const _cropperCssUrl =
    'https://cdnjs.cloudflare.com/ajax/libs/cropperjs/1.6.2/cropper.css';
const _cropperJsUrl =
    'https://cdnjs.cloudflare.com/ajax/libs/cropperjs/1.6.2/cropper.min.js';

Future<void>? _loadingFuture;

/// Injects CropperJS stylesheet and script on demand before opening the
/// web image cropper dialog, keeping initial app startup free of CDN calls.
Future<void> ensureCropperLoaded() {
  if (globalContext.has('Cropper')) {
    return Future<void>.value();
  }
  return _loadingFuture ??= _injectCropper();
}

Future<void> _injectCropper() async {
  try {
    final head = web.document.head;
    if (head == null) return;

    if (web.document.querySelector('link[data-beyond-cropper="1"]') == null) {
      final link = web.document.createElement('link') as web.HTMLLinkElement
        ..rel = 'stylesheet'
        ..href = _cropperCssUrl;
      link.setAttribute('data-beyond-cropper', '1');
      head.appendChild(link);
    }

    final completer = Completer<void>();
    final script = web.document.createElement('script') as web.HTMLScriptElement
      ..src = _cropperJsUrl
      ..async = true;
    script.onload = ((web.Event _) {
      if (!completer.isCompleted) completer.complete();
    }).toJS;
    script.onerror = ((JSAny? _) {
      if (!completer.isCompleted) {
        completer.completeError(StateError('Failed to load CropperJS'));
      }
    }).toJS;
    head.appendChild(script);

    await completer.future.timeout(const Duration(seconds: 10));
  } catch (_) {
    _loadingFuture = null;
    rethrow;
  }
}
