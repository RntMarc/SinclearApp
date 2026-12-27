import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

Future<String> materializeCropSourcePath(
  Uint8List bytes,
  String fallbackPath,
) async {
  try {
    final dir = await getTemporaryDirectory();
    final ts = DateTime.now().microsecondsSinceEpoch;
    final file = File('${dir.path}/story_edit_base_$ts.jpg');
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  } catch (_) {
    return fallbackPath;
  }
}
