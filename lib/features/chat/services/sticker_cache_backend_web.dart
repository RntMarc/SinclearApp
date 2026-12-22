import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

const String _dbName = 'sinclear_stickers_v1';
const String _storeName = 'stickers';
const int _dbVersion = 1;

Future<web.IDBDatabase?> _openDb() async {
  try {
    final completer = Completer<web.IDBDatabase>();
    final request = web.window.indexedDB.open(_dbName, _dbVersion);

    request.onupgradeneeded = ((web.Event _) {
      final db = request.result as web.IDBDatabase;
      if (!db.objectStoreNames.contains(_storeName)) {
        db.createObjectStore(_storeName);
      }
    }).toJS;

    request.onsuccess = ((web.Event _) {
      if (!completer.isCompleted) {
        completer.complete(request.result as web.IDBDatabase);
      }
    }).toJS;

    request.onerror = ((web.Event _) {
      if (!completer.isCompleted) {
        completer.completeError(StateError('IndexedDB open failed'));
      }
    }).toJS;

    return await completer.future;
  } catch (_) {
    return null;
  }
}

/// Reads all persisted sticker JSON records from IndexedDB.
Future<List<Map<String, dynamic>>> loadStickerRecords() async {
  final db = await _openDb();
  if (db == null) return [];
  try {
    final tx = db.transaction(_storeName.toJS, 'readonly');
    final store = tx.objectStore(_storeName);
    final req = store.getAll();
    final completer = Completer<List<Map<String, dynamic>>>();

    req.onsuccess = ((web.Event _) {
      final result = <Map<String, dynamic>>[];
      final values = (req.result as JSArray<JSAny?>).toDart;
      for (final item in values) {
        if (item == null) continue;
        final raw = (item as JSString).toDart;
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          result.add(decoded);
        }
      }
      if (!completer.isCompleted) completer.complete(result);
    }).toJS;

    req.onerror = ((web.Event _) {
      if (!completer.isCompleted) completer.complete([]);
    }).toJS;

    return await completer.future;
  } catch (_) {
    return [];
  } finally {
    db.close();
  }
}

/// Replaces all persisted sticker JSON records in IndexedDB.
Future<void> saveStickerRecords(List<Map<String, dynamic>> records) async {
  final db = await _openDb();
  if (db == null) return;
  try {
    final tx = db.transaction(_storeName.toJS, 'readwrite');
    final store = tx.objectStore(_storeName);
    final completer = Completer<void>();

    store.clear();
    for (final record in records) {
      final id = record['id'] as String?;
      if (id == null || id.isEmpty) continue;
      store.put(jsonEncode(record).toJS, id.toJS);
    }

    tx.oncomplete = ((web.Event _) {
      if (!completer.isCompleted) completer.complete();
    }).toJS;
    tx.onerror = ((web.Event _) {
      if (!completer.isCompleted) completer.complete();
    }).toJS;

    await completer.future;
  } catch (_) {
    // Cache persistence is best-effort.
  } finally {
    db.close();
  }
}
