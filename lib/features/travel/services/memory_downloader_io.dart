import 'dart:io';
import 'dart:typed_data';

import 'package:gal/gal.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

Future<void> saveMemoryImageToDevice({
  required Uint8List bytes,
  required String filename,
  required String mimeType,
}) async {
  final hasPermission = await Gal.hasPermission(toAlbum: false);
  if (!hasPermission) {
    final granted = await Gal.requestPermission(toAlbum: false);
    if (!granted) {
      throw StateError('Kein Zugriff auf die Fotogalerie.');
    }
  }
  await Gal.putImageBytes(bytes, name: _stripExtension(filename));
}

Future<void> saveMemoryZipToDevice({
  required Uint8List bytes,
  required String filename,
}) async {
  final dir = await getTemporaryDirectory();
  final safeName = filename.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
  final file = File('${dir.path}/$safeName');
  await file.writeAsBytes(bytes, flush: true);
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile(file.path, mimeType: 'application/zip', name: safeName)],
    ),
  );
}

String _stripExtension(String filename) {
  final dot = filename.lastIndexOf('.');
  return dot > 0 ? filename.substring(0, dot) : filename;
}
