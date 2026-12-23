import 'dart:typed_data';

import 'memory_downloader_io.dart'
    if (dart.library.js_interop) 'memory_downloader_web.dart'
    as impl;

/// Ermittelt Dateiendung und MIME-Type eines Bilds anhand der Magic Bytes.
({String extension, String mimeType}) detectImageFormat(Uint8List bytes) {
  if (bytes.length >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47) {
    return (extension: 'png', mimeType: 'image/png');
  }
  if (bytes.length >= 12 &&
      bytes[0] == 0x52 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x46 &&
      bytes[8] == 0x57 &&
      bytes[9] == 0x45 &&
      bytes[10] == 0x42 &&
      bytes[11] == 0x50) {
    return (extension: 'webp', mimeType: 'image/webp');
  }
  return (extension: 'jpg', mimeType: 'image/jpeg');
}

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
