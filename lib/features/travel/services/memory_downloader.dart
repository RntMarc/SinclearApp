import 'dart:typed_data';

import 'memory_downloader_io.dart'
    if (dart.library.js_interop) 'memory_downloader_web.dart'
    as impl;

/// Speichert ein einzelnes Erinnerungsbild auf dem Gerät
/// (Web: Browser-Download, Mobil: direkt in die Fotogalerie via `gal`).
Future<void> saveMemoryImageToDevice({
  required Uint8List bytes,
  required String filename,
  required String mimeType,
}) => impl.saveMemoryImageToDevice(
  bytes: bytes,
  filename: filename,
  mimeType: mimeType,
);

/// Speichert bzw. teilt ein ZIP-Archiv mit Reise-Erinnerungen
/// (Web: Browser-Download, Mobil: Temp-Datei + System-Share-Sheet).
Future<void> saveMemoryZipToDevice({
  required Uint8List bytes,
  required String filename,
}) => impl.saveMemoryZipToDevice(bytes: bytes, filename: filename);
