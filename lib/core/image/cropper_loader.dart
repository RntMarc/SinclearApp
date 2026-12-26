/// Lazy loader for CropperJS assets required by `image_cropper` on Web.
library;

export 'cropper_loader_stub.dart'
    if (dart.library.js_interop) 'cropper_loader_web.dart';
