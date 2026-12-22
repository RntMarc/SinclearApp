import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Reads all persisted sticker JSON records from the app support directory.
Future<List<Map<String, dynamic>>> loadStickerRecords() async {
  try {
    final file = await _indexFile();
    if (!await file.exists()) return [];
    final raw = await file.readAsString();
    final decoded = jsonDecode(raw);
    if (decoded is! List) return [];
    return decoded.whereType<Map<String, dynamic>>().toList();
  } catch (_) {
    return [];
  }
}

/// Persists all sticker JSON records to the app support directory.
Future<void> saveStickerRecords(List<Map<String, dynamic>> records) async {
  try {
    final file = await _indexFile();
    await file.parent.create(recursive: true);
    await file.writeAsString(jsonEncode(records), flush: true);
  } catch (_) {
    // Cache persistence is best-effort.
  }
}

Future<File> _indexFile() async {
  final dir = await getApplicationSupportDirectory();
  return File('${dir.path}/stickers/index.json');
}
