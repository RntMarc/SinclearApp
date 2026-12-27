/// Plattformabhängige Hilfsfunktion, um geänderte Bildbytes (z. B. nach einer
/// 90°-Drehung) als Quellpfad bzw. Blob-URL für `image_cropper` bereitzustellen.
library;

export 'temp_crop_source_stub.dart'
    if (dart.library.io) 'temp_crop_source_io.dart'
    if (dart.library.js_interop) 'temp_crop_source_web.dart';
