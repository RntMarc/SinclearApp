import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'sticker_cache_backend.dart';

/// Maximum number of locally cached stickers per device/browser.
const int kMaxCachedStickers = 50;

/// Metadata and encoded payload of a locally cached sticker.
class CachedSticker {
  final String id;
  final String mimeType;
  final int width;
  final int height;
  final int sizeBytes;
  final String base64;
  final DateTime addedAt;
  final DateTime lastUsedAt;

  const CachedSticker({
    required this.id,
    required this.mimeType,
    required this.width,
    required this.height,
    required this.sizeBytes,
    required this.base64,
    required this.addedAt,
    required this.lastUsedAt,
  });

  String get dataUri => 'data:$mimeType;base64,$base64';

  CachedSticker copyWith({DateTime? lastUsedAt}) => CachedSticker(
    id: id,
    mimeType: mimeType,
    width: width,
    height: height,
    sizeBytes: sizeBytes,
    base64: base64,
    addedAt: addedAt,
    lastUsedAt: lastUsedAt ?? this.lastUsedAt,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'mimeType': mimeType,
    'width': width,
    'height': height,
    'sizeBytes': sizeBytes,
    'base64': base64,
    'addedAt': addedAt.toIso8601String(),
    'lastUsedAt': lastUsedAt.toIso8601String(),
  };

  static CachedSticker? fromJson(Map<String, dynamic> json) {
    final id = json['id'] as String?;
    final mimeType = json['mimeType'] as String?;
    final base64 = json['base64'] as String?;
    final addedRaw = json['addedAt'] as String?;
    final usedRaw = json['lastUsedAt'] as String?;
    if (id == null || mimeType == null || base64 == null) return null;
    final addedAt = DateTime.tryParse(addedRaw ?? '') ?? DateTime.now().toUtc();
    final lastUsedAt = DateTime.tryParse(usedRaw ?? '') ?? addedAt;
    return CachedSticker(
      id: id,
      mimeType: mimeType,
      width: (json['width'] as num?)?.toInt() ?? 0,
      height: (json['height'] as num?)?.toInt() ?? 0,
      sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
      base64: base64,
      addedAt: addedAt,
      lastUsedAt: lastUsedAt,
    );
  }
}

/// Device-local LRU cache for reusable chat stickers.
///
/// Stickers are never stored as a collection on the API server; persistence
/// uses the app support directory on IO platforms and IndexedDB on Web.
class StickerCacheService extends ChangeNotifier {
  final Future<List<Map<String, dynamic>>> Function() _load;
  final Future<void> Function(List<Map<String, dynamic>>) _save;
  final int maxEntries;

  bool _initialized = false;
  List<CachedSticker> _stickers = const [];

  StickerCacheService({
    Future<List<Map<String, dynamic>>> Function()? load,
    Future<void> Function(List<Map<String, dynamic>>)? save,
    this.maxEntries = kMaxCachedStickers,
  }) : _load = load ?? loadStickerRecords,
       _save = save ?? saveStickerRecords;

  List<CachedSticker> get stickers => _stickers;

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    final records = await _load();
    final parsed = <CachedSticker>[];
    for (final record in records) {
      final sticker = CachedSticker.fromJson(record);
      if (sticker != null) parsed.add(sticker);
    }
    parsed.sort((a, b) => b.lastUsedAt.compareTo(a.lastUsedAt));
    _stickers = List.unmodifiable(parsed.take(maxEntries));
    notifyListeners();
  }

  /// Saves (or refreshes `lastUsedAt` for) a sticker and enforces LRU limit.
  Future<CachedSticker> save({
    required Uint8List bytes,
    required String mimeType,
    required int width,
    required int height,
    String? base64Data,
    DateTime? now,
  }) async {
    await init();
    final id = stickerFingerprint(bytes);
    final timestamp = (now ?? DateTime.now()).toUtc();
    final existingIndex = _stickers.indexWhere((s) => s.id == id);
    final next = List<CachedSticker>.from(_stickers);
    late final CachedSticker entry;

    if (existingIndex >= 0) {
      entry = next.removeAt(existingIndex).copyWith(lastUsedAt: timestamp);
    } else {
      entry = CachedSticker(
        id: id,
        mimeType: mimeType,
        width: width,
        height: height,
        sizeBytes: bytes.length,
        base64: base64Data ?? base64Encode(bytes),
        addedAt: timestamp,
        lastUsedAt: timestamp,
      );
    }

    next.insert(0, entry);
    if (next.length > maxEntries) {
      next.removeRange(maxEntries, next.length);
    }
    _stickers = List.unmodifiable(next);
    notifyListeners();
    await _persist();
    return entry;
  }

  Future<void> markUsed(String id, {DateTime? now}) async {
    await init();
    final index = _stickers.indexWhere((s) => s.id == id);
    if (index < 0) return;
    final next = List<CachedSticker>.from(_stickers);
    final updated = next
        .removeAt(index)
        .copyWith(lastUsedAt: (now ?? DateTime.now()).toUtc());
    next.insert(0, updated);
    _stickers = List.unmodifiable(next);
    notifyListeners();
    await _persist();
  }

  Future<void> remove(String id) async {
    await init();
    final next = _stickers.where((s) => s.id != id).toList();
    if (next.length == _stickers.length) return;
    _stickers = List.unmodifiable(next);
    notifyListeners();
    await _persist();
  }

  bool containsBytes(Uint8List bytes) {
    final id = stickerFingerprint(bytes);
    return _stickers.any((s) => s.id == id);
  }

  Future<void> _persist() => _save([for (final s in _stickers) s.toJson()]);
}

/// Fast deterministic content key (length + dual 32-bit FNV-1a lanes; JS/Wasm-safe).
/// ponytail: replace with SHA-256 if a crypto dependency is ever added.
String stickerFingerprint(Uint8List bytes) {
  var h1 = 0x811c9dc5;
  var h2 = 0x01000193;
  for (final byte in bytes) {
    h1 ^= byte;
    h1 = ((h1 * 0x0193) + ((h1 & 0xFF) << 24)) & 0xFFFFFFFF;
    h2 ^= byte ^ 0x5A;
    h2 = ((h2 * 0x0193) + ((h2 & 0xFF) << 24)) & 0xFFFFFFFF;
  }
  return '${bytes.length.toRadixString(16)}'
      '-${h1.toRadixString(16).padLeft(8, '0')}'
      '-${h2.toRadixString(16).padLeft(8, '0')}';
}
