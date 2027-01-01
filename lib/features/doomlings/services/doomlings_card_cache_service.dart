// ignore_for_file: prefer_initializing_formals

import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../auth/services/auth_service.dart';
import '../models/doomlings_models.dart';

final _log = Logger('doomlings.cache');

/// Lokaler Karten- und Katalog-Cache für Doomlings mit Remote-Invalidierung.
///
/// Speichert den Kartenkatalog und die geschützt über die API geladenen
/// Original-Kartenbilder lokal auf dem Gerät (`flutter_cache_manager` + RAM).
/// Sobald der Server eine höhere [cacheGeneration] meldet (z. B. nach einem
/// Admin-ZIP-Import oder explizitem „Client-Caches leeren“), werden alle
/// lokalen Kartenbilder und der Katalog sofort geleert und frisch geladen.
class DoomlingsCardCacheService extends ChangeNotifier {
  DoomlingsCardCacheService({
    required this.apiBaseUrl,
    required AuthService auth,
    http.Client? httpClient,
    bool enableDiskCache = !kIsWeb,
  }) : _auth = auth,
       _http = httpClient ?? http.Client(),
       _enableDiskCache = enableDiskCache;

  static const _prefCacheGen = 'doomlings_cache_generation_v1';
  static const _prefCatalogJson = 'doomlings_catalog_json_v1';
  static const _prefCardLang = 'doomlings_card_language_v1';

  final String apiBaseUrl;
  final AuthService _auth;
  final http.Client _http;
  final bool _enableDiskCache;

  CacheManager? _diskCache;
  final Map<String, Uint8List> _memoryImages = <String, Uint8List>{};
  final Map<String, Future<Uint8List?>> _inFlight =
      <String, Future<Uint8List?>>{};

  int _cacheGeneration = 1;
  DoomlingsCardLanguage _language = DoomlingsCardLanguage.english;
  bool _prefsLoaded = false;

  int get cacheGeneration => _cacheGeneration;
  DoomlingsCardLanguage get language => _language;

  CacheManager? _getDiskCache() {
    if (!_enableDiskCache || kIsWeb) return null;
    return _diskCache ??= CacheManager(
      Config(
        'doomlings_cards_cache',
        stalePeriod: const Duration(days: 90),
        maxNrOfCacheObjects: 400,
      ),
    );
  }

  Future<void> ensureInitialized() async {
    if (_prefsLoaded) return;
    _prefsLoaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      _cacheGeneration = prefs.getInt(_prefCacheGen) ?? 1;
      _language = DoomlingsCardLanguage.fromCode(
        prefs.getString(_prefCardLang),
      );
    } catch (e) {
      _log.warning('Failed to read Doomlings prefs: $e');
    }
  }

  Future<void> setLanguage(DoomlingsCardLanguage lang) async {
    await ensureInitialized();
    if (_language == lang) return;
    _language = lang;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefCardLang, lang.code);
    } catch (e) {
      _log.warning('Failed to persist Doomlings card language: $e');
    }
  }

  /// Prüft die vom Server gemeldete [remoteGeneration].
  ///
  /// Ist sie höher als der lokale Stand, wird der gesamte lokale Karten- und
  /// Bildcache geleert (`true` zurückgegeben), sodass alle Karten neu geladen
  /// werden.
  Future<bool> syncCacheGeneration(int remoteGeneration) async {
    await ensureInitialized();
    if (remoteGeneration <= _cacheGeneration) {
      return false;
    }
    _log.info(
      'Remote Doomlings cache invalidation detected: $_cacheGeneration -> $remoteGeneration',
    );
    await clearLocalCache(newGeneration: remoteGeneration);
    return true;
  }

  /// Leert den gesamten lokalen Doomlings-Cache (RAM, Disk-Bilder, Katalog).
  Future<void> clearLocalCache({int? newGeneration}) async {
    await ensureInitialized();
    _memoryImages.clear();
    _inFlight.clear();
    if (newGeneration != null) {
      _cacheGeneration = newGeneration;
    }
    try {
      await _getDiskCache()?.emptyCache();
    } catch (e) {
      _log.warning('Failed to empty Doomlings disk cache: $e');
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefCatalogJson);
      await prefs.setInt(_prefCacheGen, _cacheGeneration);
    } catch (e) {
      _log.warning('Failed to update Doomlings cache generation pref: $e');
    }
    notifyListeners();
  }

  Future<DoomlingsCatalog?> readCachedCatalog() async {
    await ensureInitialized();
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefCatalogJson);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return DoomlingsCatalog.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }

  Future<void> writeCachedCatalog(Map<String, dynamic> rawCatalogJson) async {
    await ensureInitialized();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefCatalogJson, jsonEncode(rawCatalogJson));
      await prefs.setInt(_prefCacheGen, _cacheGeneration);
    } catch (e) {
      _log.warning('Failed to write Doomlings catalog cache: $e');
    }
  }

  /// Liefert die geschützt geladenen Bild-Bytes einer Karte aus RAM/Disk-Cache
  /// oder lädt sie authentifiziert über die API nach.
  Future<Uint8List?> getCardImage(
    String cardKey, {
    String imageHash = '',
    bool thumb = false,
  }) async {
    await ensureInitialized();
    final hashPrefix = imageHash.length >= 10
        ? imageHash.substring(0, 10)
        : imageHash;
    final cacheKey =
        'dl_g${_cacheGeneration}_${cardKey}_${thumb ? 't' : 'f'}_$hashPrefix';

    final mem = _memoryImages[cacheKey];
    if (mem != null) return mem;

    final existing = _inFlight[cacheKey];
    if (existing != null) return existing;

    final future = _fetchOrLoad(cardKey, cacheKey, thumb);
    _inFlight[cacheKey] = future;
    try {
      return await future;
    } finally {
      _inFlight.remove(cacheKey);
    }
  }

  Future<Uint8List?> _fetchOrLoad(
    String cardKey,
    String cacheKey,
    bool thumb,
  ) async {
    final disk = _getDiskCache();
    if (disk != null) {
      try {
        final fileInfo = await disk.getFileFromCache(cacheKey);
        if (fileInfo != null && await fileInfo.file.exists()) {
          final bytes = await fileInfo.file.readAsBytes();
          if (bytes.isNotEmpty) {
            _memoryImages[cacheKey] = bytes;
            return bytes;
          }
        }
      } catch (e) {
        _log.fine('Disk cache lookup failed for $cacheKey: $e');
      }
    }

    try {
      final token = await _auth.getAccessToken();
      final variant = thumb ? 'thumb' : 'full';
      final uri = Uri.parse(
        '$apiBaseUrl/arcade/doomlings/cards/$cardKey/image?variant=$variant&g=$_cacheGeneration',
      );
      final resp = await _http
          .get(uri, headers: {'Authorization': 'Bearer $token'})
          .timeout(const Duration(seconds: 20));
      if (resp.statusCode != 200 || resp.bodyBytes.isEmpty) {
        return null;
      }

      // Falls der Server bereits eine neuere Generation im Header meldet, synchronisieren.
      final headerGen = int.tryParse(
        resp.headers['x-doomlings-cache-generation'] ?? '',
      );
      if (headerGen != null && headerGen > _cacheGeneration) {
        await syncCacheGeneration(headerGen);
      }

      final bytes = resp.bodyBytes;
      _memoryImages[cacheKey] = bytes;
      if (disk != null) {
        try {
          await disk.putFile(
            uri.toString(),
            bytes,
            key: cacheKey,
            fileExtension: thumb ? 'webp' : 'png',
          );
        } catch (e) {
          _log.fine('Disk cache write failed for $cacheKey: $e');
        }
      }
      return bytes;
    } catch (e) {
      _log.warning('Failed to load Doomlings card image $cardKey: $e');
      return null;
    }
  }
}
