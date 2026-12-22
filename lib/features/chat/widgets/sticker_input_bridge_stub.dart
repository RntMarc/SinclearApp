import 'dart:typed_data';

typedef StickerBytesCallback = void Function(Uint8List bytes, String? mimeType);

/// Native/VM no-op stub: Android uses `TextField.contentInsertionConfiguration`
/// directly. Web registers global paste & drag-and-drop listeners.
void Function() registerStickerInputListeners(
  StickerBytesCallback onImageBytes,
) => () {};
