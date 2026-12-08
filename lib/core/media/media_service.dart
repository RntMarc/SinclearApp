import 'dart:typed_data';

import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import '../../features/auth/services/auth_service.dart';
import '../network/api_client.dart';
import '../utils/base64_helper.dart';

/// Lädt volle Bildqualität für Vorschaubilder nach und cached sie lokal.
///
/// Zwei Adressen: [loadFullQuality] für inhaltsadressierte Bilder über
/// `GET /media/{hash}` und [loadChatAttachment] für Chat-Anhänge über
/// `GET /chat/attachments/{id}/full`. Beide sind unveränderlich, werden also
/// über die App-Laufzeit im Speicher und über Neustarts hinweg im Disk-Cache
/// (`DefaultCacheManager`) vorgehalten.
class MediaService {
  final ApiClient api;
  final AuthService auth;

  final Map<String, Uint8List> _memory = {};

  MediaService({required this.api, required this.auth});

  static const int _maxMemoryEntries = 128;

  /// Volle Qualität eines Vorschaubildes (`GET /media/{hash}`).
  Future<Uint8List?> loadFullQuality(String hash) => _load(
    _key(hash),
    () async => api.fullImage(hash, token: await auth.getAccessToken()),
  );

  /// Original eines Chat-Anhangs (`GET /chat/attachments/{id}/full`).
  ///
  /// Der Endpoint ignoriert Low-Data bewusst und liefert immer das Original;
  /// ein Anhang ist nach dem Senden unveränderlich.
  Future<Uint8List?> loadChatAttachment(String attachmentId) => _load(
    _chatKey(attachmentId),
    () async => api.chatAttachmentFull(
      attachmentId,
      token: await auth.getAccessToken(),
    ),
  );

  /// Gemeinsamer Lade-/Cache-Pfad: Speicher → Disk → [fetchBase64].
  Future<Uint8List?> _load(
    String key,
    Future<String?> Function() fetchBase64,
  ) async {
    final cachedMem = _memory[key];
    if (cachedMem != null) return cachedMem;

    // Disk-Cache (persistiert über Neustarts; auf Web IndexedDB).
    try {
      final info = await DefaultCacheManager().getFileFromCache(key);
      if (info != null && await info.file.exists()) {
        final bytes = await info.file.readAsBytes();
        _remember(key, bytes);
        return bytes;
      }
    } catch (_) {
      // Cache-Zugriff ist optional; im Fehlerfall normal nachladen.
    }

    final base64 = await fetchBase64();
    if (base64 == null || base64.isEmpty) return null;

    final bytes = decodeBase64Image(base64);
    _remember(key, bytes);

    try {
      await DefaultCacheManager().putFile(
        key,
        bytes,
        key: key,
        maxAge: const Duration(days: 365),
      );
    } catch (_) {
      // Disk-Cache ist optional.
    }

    return bytes;
  }

  void _remember(String key, Uint8List bytes) {
    if (_memory.length >= _maxMemoryEntries) {
      _memory.remove(_memory.keys.first);
    }
    _memory[key] = bytes;
  }

  String _key(String hash) => 'sinclear_media_$hash';

  String _chatKey(String attachmentId) =>
      'sinclear_chat_attachment_$attachmentId';
}
