import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart' show ChangeNotifier, kIsWeb;
import 'package:http/http.dart' as http;

import '../models/minecraft_server_status.dart';

/// Ruft den Live-Status eines Minecraft-Servers direkt beim Status-Anbieter ab.
///
/// Bewusst **nicht** über die Sinclear-API: Status-Aktualisierungen passieren
/// häufiger als die Statistik-Snapshots und würden dort nur unnötige Last
/// erzeugen. Ein kleiner In-Memory-Cache verhindert doppelte Requests, wenn
/// mehrere Widgets denselben Server anzeigen.
class MinecraftStatusService extends ChangeNotifier {
  MinecraftStatusService({
    http.Client? client,
    this.baseUrl = 'https://api.mcstatus.io/v2/status/java',
    this.timeout = const Duration(seconds: 8),
    this.cacheTtl = const Duration(seconds: 15),
  }) : _client = client ?? http.Client();

  final http.Client _client;
  final String baseUrl;
  final Duration timeout;
  final Duration cacheTtl;

  static const String _userAgent = 'SinclearBeyond/1.0 (+https://sinclear.de)';

  final Map<String, _CachedStatus> _cache = <String, _CachedStatus>{};
  final Map<String, Future<MinecraftServerStatus?>> _inFlight =
      <String, Future<MinecraftServerStatus?>>{};

  /// Zuletzt bekannter Status aus dem In-Memory-Cache (auch nach Ablauf der
  /// TTL), damit Widgets synchron dieselbe Quelle anzeigen koennen.
  MinecraftServerStatus? cached(String? address) {
    final key = address?.trim().toLowerCase() ?? '';
    if (key.isEmpty) return null;
    return _cache[key]?.status;
  }

  /// Status für [address] (`host[:port]`), `null` bei Netzwerk-/Formatfehlern.
  ///
  /// Ein Server, der erreichbar aber offline ist, liefert einen Status mit
  /// `online == false` – nur echte Fehler ergeben `null`. Mit [force] wird der
  /// Cache ignoriert (Pull-to-refresh).
  Future<MinecraftServerStatus?> fetch(String address, {bool force = false}) {
    final key = address.trim().toLowerCase();
    if (key.isEmpty) return Future<MinecraftServerStatus?>.value();

    final cached = _cache[key];
    if (!force && cached != null && !cached.isExpired(cacheTtl)) {
      return Future<MinecraftServerStatus?>.value(cached.status);
    }

    final running = _inFlight[key];
    if (running != null) return running;

    final request = _request(key, address.trim()).whenComplete(() {
      _inFlight.remove(key);
    });
    _inFlight[key] = request;
    return request;
  }

  Future<MinecraftServerStatus?> _request(String key, String address) async {
    try {
      final uri = Uri.parse('$baseUrl/${Uri.encodeComponent(address)}');
      final response = await _client
          .get(
            uri,
            headers: <String, String>{
              'accept': 'application/json',
              // Browser verbieten das Setzen des User-Agent; mcstatus.io
              // verlangt ihn nicht (anders als mcsrvstat.us).
              if (!kIsWeb) 'user-agent': _userAgent,
              if (!kIsWeb) 'cache-control': 'no-cache',
            },
          )
          .timeout(timeout);

      if (response.statusCode != 200) {
        developer.log(
          'Minecraft status request failed with ${response.statusCode}',
          name: 'games.minecraft_status',
        );
        return null;
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) return null;

      final status = MinecraftServerStatus.fromJson(decoded);
      _cache[key] = _CachedStatus(status: status, fetchedAt: DateTime.now());
      notifyListeners();
      return status;
    } catch (error, stackTrace) {
      developer.log(
        'Failed to fetch minecraft server status',
        error: error,
        stackTrace: stackTrace,
        name: 'games.minecraft_status',
      );
      return null;
    }
  }
}

class _CachedStatus {
  const _CachedStatus({required this.status, required this.fetchedAt});

  final MinecraftServerStatus status;
  final DateTime fetchedAt;

  bool isExpired(Duration ttl) => DateTime.now().difference(fetchedAt) > ttl;
}
