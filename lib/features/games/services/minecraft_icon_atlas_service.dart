// ignore_for_file: prefer_initializing_formals

import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show ChangeNotifier, kIsWeb;
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/minecraft_icon_resolver.dart';

/// Beschreibung eines einzelnen Sprite-Atlas innerhalb von `manifest.json`.
class MinecraftAtlasSheet {
  const MinecraftAtlasSheet({
    required this.file,
    required this.tileSize,
    required this.columns,
    required this.tiles,
  });

  final String file;
  final int tileSize;
  final int columns;
  final Map<String, int> tiles;

  /// Liefert das Quell-Rechteck innerhalb des Atlas-Bildes für [id], oder
  /// `null`, wenn die ID nicht im Atlas enthalten ist.
  ui.Rect? rectFor(String id) {
    final index = tiles[id];
    if (index == null || index < 0 || columns <= 0 || tileSize <= 0) {
      return null;
    }
    final col = index % columns;
    final row = index ~/ columns;
    return ui.Rect.fromLTWH(
      (col * tileSize).toDouble(),
      (row * tileSize).toDouble(),
      tileSize.toDouble(),
      tileSize.toDouble(),
    );
  }

  static MinecraftAtlasSheet? tryParse(Object? raw) {
    if (raw is! Map<String, dynamic>) return null;
    final file = raw['file'];
    final tileSize = (raw['tileSize'] as num?)?.toInt();
    final columns = (raw['columns'] as num?)?.toInt();
    final rawTiles = raw['tiles'];
    if (file is! String ||
        file.isEmpty ||
        tileSize == null ||
        tileSize <= 0 ||
        columns == null ||
        columns <= 0 ||
        rawTiles is! Map) {
      return null;
    }
    final tiles = <String, int>{};
    for (final entry in rawTiles.entries) {
      final key = entry.key;
      final value = entry.value;
      if (key is String && value is num) {
        tiles[key] = value.toInt();
      }
    }
    return MinecraftAtlasSheet(
      file: file,
      tileSize: tileSize,
      columns: columns,
      tiles: tiles,
    );
  }
}

/// Geparstes `manifest.json` der selbst gehosteten Minecraft-Icon-Atlanten.
class MinecraftAtlasManifest {
  const MinecraftAtlasManifest({
    required this.minecraftVersion,
    required this.atlases,
  });

  final String minecraftVersion;
  final Map<String, MinecraftAtlasSheet> atlases;

  /// Sucht den passenden Atlas + Kachel-Ausschnitt für [rawId] und [category].
  ({String atlasKey, ui.Rect srcRect})? resolve(
    String? rawId, {
    String? category,
  }) {
    final id = MinecraftIconResolver.normalizeVanillaId(rawId);
    if (id == null) return null;

    for (final atlasKey in MinecraftIconResolver.atlasOrderForCategory(
      category,
    )) {
      final sheet = atlases[atlasKey];
      if (sheet == null) continue;
      final rect = sheet.rectFor(id);
      if (rect != null) {
        return (atlasKey: atlasKey, srcRect: rect);
      }
    }
    return null;
  }

  static MinecraftAtlasManifest? tryParse(Object? raw) {
    if (raw is! Map<String, dynamic>) return null;
    final rawAtlases = raw['atlases'];
    if (rawAtlases is! Map<String, dynamic>) return null;

    final atlases = <String, MinecraftAtlasSheet>{};
    for (final entry in rawAtlases.entries) {
      final parsed = MinecraftAtlasSheet.tryParse(entry.value);
      if (parsed != null) {
        atlases[entry.key] = parsed;
      }
    }
    if (atlases.isEmpty) return null;

    return MinecraftAtlasManifest(
      minecraftVersion: raw['minecraftVersion'] as String? ?? '',
      atlases: atlases,
    );
  }
}

/// Aufgelöstes Sprite-Tile (dekodiertes Atlas-Bild + Kachel-Ausschnitt).
class MinecraftSpriteTile {
  const MinecraftSpriteTile({required this.image, required this.srcRect});

  final ui.Image image;
  final ui.Rect srcRect;
}

/// Lädt und cached die vom API-Server statisch ausgelieferten Minecraft-Icon-
/// Sprite-Atlanten (`manifest.json`, `blocks.<hash>.png`, `items.<hash>.png`,
/// `mobs.<hash>.png`) einmalig für die gesamte App-Sitzung.
///
/// Da alle ~1.700 Icons aus 3 einmalig dekodierten `ui.Image`-Atlanten
/// gezeichnet werden, entstehen beim Scrollen langer Listen **0 HTTP-Requests**
/// und keinerlei CDN-Rate-Limits.
class MinecraftIconAtlasService extends ChangeNotifier {
  MinecraftIconAtlasService({
    required String baseUrl,
    http.Client? client,
    CacheManager? cacheManager,
    this.timeout = const Duration(seconds: 12),
    this.retryCooldown = const Duration(seconds: 60),
  }) : baseUrl = baseUrl.replaceFirst(RegExp(r'/+$'), ''),
       _client = client ?? http.Client(),
       _cacheManager = cacheManager;

  factory MinecraftIconAtlasService.fromApiBaseUrl(
    String apiBaseUrl, {
    http.Client? client,
  }) {
    return MinecraftIconAtlasService(
      baseUrl: assetsBaseUrlFromApi(apiBaseUrl),
      client: client,
    );
  }

  /// Test-Konstruktor mit vorbefülltem Manifest und dekodierten Bildern.
  MinecraftIconAtlasService.preloaded({
    required MinecraftAtlasManifest manifest,
    required Map<String, ui.Image> images,
    this.baseUrl = '',
  }) : _client = http.Client(),
       _cacheManager = null,
       timeout = const Duration(seconds: 1),
       retryCooldown = const Duration(seconds: 1),
       _manifest = manifest {
    _images.addAll(images);
    _loaded = true;
  }

  static const String _manifestCacheKey = 'minecraft_icon_atlas_manifest_v1';

  /// Leitet aus `https://domain.de/api/v2` → `https://domain.de/api/minecraft-assets` ab.
  static String assetsBaseUrlFromApi(String apiBaseUrl) {
    final trimmed = apiBaseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
    if (trimmed.isEmpty) return '';
    final stripped = trimmed.replaceFirst(RegExp(r'/v\d+$'), '');
    return '$stripped/minecraft-assets';
  }

  final String baseUrl;
  final http.Client _client;
  CacheManager? _cacheManager;
  final Duration timeout;
  final Duration retryCooldown;

  MinecraftAtlasManifest? _manifest;
  final Map<String, ui.Image> _images = <String, ui.Image>{};
  Future<void>? _inFlight;
  bool _loaded = false;
  DateTime? _lastFailureAt;

  MinecraftAtlasManifest? get manifest => _manifest;
  bool get isReady => _loaded && _manifest != null && _images.isNotEmpty;

  CacheManager _getCacheManager() {
    return _cacheManager ??= CacheManager(
      Config(
        'minecraft_icon_atlases_v1',
        stalePeriod: const Duration(days: 90),
        maxNrOfCacheObjects: 12,
      ),
    );
  }

  /// Liefert das dekodierte Sprite-Tile für [rawId] / [category] oder `null`,
  /// falls der Atlas noch lädt oder die ID nicht enthalten ist (z. B. Mod-ID).
  MinecraftSpriteTile? tileFor(String? rawId, {String? category}) {
    final manifest = _manifest;
    if (manifest == null) return null;
    final resolved = manifest.resolve(rawId, category: category);
    if (resolved == null) return null;
    final image = _images[resolved.atlasKey];
    if (image == null) return null;
    return MinecraftSpriteTile(image: image, srcRect: resolved.srcRect);
  }

  /// Startet das einmalige Laden von Manifest und Sprite-Atlanten (idempotent).
  Future<void> ensureLoaded() {
    if (_loaded) return Future<void>.value();
    if (_inFlight != null) return _inFlight!;
    if (baseUrl.isEmpty) return Future<void>.value();

    final lastFailure = _lastFailureAt;
    if (lastFailure != null &&
        DateTime.now().difference(lastFailure) < retryCooldown) {
      return Future<void>.value();
    }

    final future = _load().whenComplete(() => _inFlight = null);
    _inFlight = future;
    return future;
  }

  Future<void> _load() async {
    try {
      final manifest = await _loadManifest();
      if (manifest == null) {
        _lastFailureAt = DateTime.now();
        return;
      }
      _manifest = manifest;

      final entries = manifest.atlases.entries.toList(growable: false);
      final decoded = await Future.wait<MapEntry<String, ui.Image?>>(
        entries.map((entry) async {
          final image = await _loadAtlasImage(entry.value.file);
          return MapEntry<String, ui.Image?>(entry.key, image);
        }),
      );

      var loadedAny = false;
      for (final entry in decoded) {
        final image = entry.value;
        if (image != null) {
          _images[entry.key] = image;
          loadedAny = true;
        }
      }

      if (loadedAny) {
        _loaded = true;
        _lastFailureAt = null;
        notifyListeners();
      } else {
        _lastFailureAt = DateTime.now();
      }
    } catch (error, stackTrace) {
      _lastFailureAt = DateTime.now();
      developer.log(
        'Failed to load minecraft icon atlases',
        error: error,
        stackTrace: stackTrace,
        name: 'games.minecraft_icons',
      );
    }
  }

  Future<MinecraftAtlasManifest?> _loadManifest() async {
    // 1. Live-Manifest abrufen (ETag / no-cache auf dem Server).
    try {
      final response = await _client
          .get(
            Uri.parse('$baseUrl/manifest.json'),
            headers: const <String, String>{'accept': 'application/json'},
          )
          .timeout(timeout);
      if (response.statusCode == 200) {
        final parsed = MinecraftAtlasManifest.tryParse(
          jsonDecode(response.body),
        );
        if (parsed != null) {
          unawaited(_persistManifest(response.body));
          return parsed;
        }
      }
    } catch (error) {
      developer.log(
        'Manifest fetch failed, trying local cache: $error',
        name: 'games.minecraft_icons',
      );
    }

    // 2. Offline-Fallback auf lokal gespeichertes Manifest.
    try {
      final prefs = await SharedPreferences.getInstance();
      final cached = prefs.getString(_manifestCacheKey);
      if (cached != null && cached.isNotEmpty) {
        return MinecraftAtlasManifest.tryParse(jsonDecode(cached));
      }
    } catch (_) {
      // SharedPreferences ist in isolierten Tests ggf. nicht initialisiert.
    }
    return null;
  }

  Future<void> _persistManifest(String rawJson) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_manifestCacheKey, rawJson);
    } catch (_) {
      // Best effort.
    }
  }

  Future<ui.Image?> _loadAtlasImage(String filename) async {
    final url = '$baseUrl/$filename';
    try {
      final bytes = await _fetchBytes(url);
      if (bytes == null || bytes.isEmpty) return null;
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      codec.dispose();
      return frame.image;
    } catch (error, stackTrace) {
      developer.log(
        'Failed to decode minecraft atlas $filename',
        error: error,
        stackTrace: stackTrace,
        name: 'games.minecraft_icons',
      );
      return null;
    }
  }

  Future<Uint8List?> _fetchBytes(String url) async {
    // Im Web übernimmt der Browser-Cache die immutable-Header von Apache;
    // auf nativen Plattformen speichert flutter_cache_manager die Datei lokal.
    if (!kIsWeb && _cacheManager != null) {
      final file = await _cacheManager!.getSingleFile(url);
      return file.readAsBytes();
    }
    if (!kIsWeb) {
      try {
        final file = await _getCacheManager().getSingleFile(url);
        return await file.readAsBytes();
      } catch (_) {
        // Fallback auf direkten HTTP-Abruf (z. B. in Test-Umgebungen ohne
        // path_provider).
      }
    }
    final response = await _client.get(Uri.parse(url)).timeout(timeout);
    if (response.statusCode != 200) return null;
    return response.bodyBytes;
  }

  @override
  void dispose() {
    for (final image in _images.values) {
      image.dispose();
    }
    _images.clear();
    super.dispose();
  }
}
