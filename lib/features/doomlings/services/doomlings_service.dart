// ignore_for_file: prefer_initializing_formals

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:centrifuge/centrifuge.dart' as centrifuge;
import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';

import '../../../core/network/api_client.dart';
import '../../auth/services/auth_service.dart';
import '../models/doomlings_models.dart';
import 'doomlings_card_cache_service.dart';

final _log = Logger('doomlings.service');

/// API-, Cache- und Echtzeit-Service für Doomlings (Arcade + Karriere + Admin).
class DoomlingsService {
  DoomlingsService({
    required ApiClient api,
    required AuthService auth,
    required DoomlingsCardCacheService cardCache,
    http.Client? httpClient,
  }) : _api = api,
       _auth = auth,
       cardCache = cardCache,
       _http = httpClient ?? http.Client();

  final ApiClient _api;
  final AuthService _auth;
  final DoomlingsCardCacheService cardCache;
  final http.Client _http;

  DoomlingsCatalog? _catalog;
  DateTime? _lastMetaCheck;

  Future<String> _token() => _auth.getAccessToken();

  // ---------------------------------------------------------------------------
  // Catalog & Remote Cache Invalidation
  // ---------------------------------------------------------------------------

  Future<DoomlingsPackMeta> fetchPackMeta() async {
    final json = await _api.get(
      '/arcade/doomlings/pack-meta',
      token: await _token(),
    );
    final meta = DoomlingsPackMeta.fromJson(
      json['data'] as Map<String, dynamic>? ?? const {},
    );
    final invalidated = await cardCache.syncCacheGeneration(
      meta.cacheGeneration,
    );
    if (invalidated) {
      _catalog = null;
    }
    _lastMetaCheck = DateTime.now();
    return meta;
  }

  /// Lädt den Kartenkatalog und prüft dabei remote auf Cache-Invalidierung.
  Future<DoomlingsCatalog> getCatalog({bool forceRefresh = false}) async {
    await cardCache.ensureInitialized();

    // Regelmäßig gegen Server-Meta prüfen, ob der Admin den Cache invalidiert hat.
    final shouldCheckRemote =
        forceRefresh ||
        _lastMetaCheck == null ||
        DateTime.now().difference(_lastMetaCheck!) >
            const Duration(seconds: 30);

    if (shouldCheckRemote) {
      try {
        final meta = await fetchPackMeta();
        if (_catalog != null &&
            !forceRefresh &&
            _catalog!.meta.packHash == meta.packHash &&
            _catalog!.meta.cacheGeneration == meta.cacheGeneration) {
          return _catalog!;
        }
      } catch (e) {
        _log.fine('Pack meta check failed, trying cached catalog: $e');
        if (_catalog != null) return _catalog!;
      }
    }

    if (!forceRefresh && _catalog != null) {
      return _catalog!;
    }

    if (!forceRefresh) {
      final cached = await cardCache.readCachedCatalog();
      if (cached != null &&
          cached.cards.isNotEmpty &&
          cached.meta.cacheGeneration == cardCache.cacheGeneration) {
        _catalog = cached;
        return cached;
      }
    }

    final json = await _api.get(
      '/arcade/doomlings/cards',
      token: await _token(),
    );
    final data = json['data'] as Map<String, dynamic>? ?? const {};
    final catalog = DoomlingsCatalog.fromJson(data);
    await cardCache.syncCacheGeneration(catalog.meta.cacheGeneration);
    await cardCache.writeCachedCatalog(data);
    _catalog = catalog;
    _lastMetaCheck = DateTime.now();
    return catalog;
  }

  // ---------------------------------------------------------------------------
  // Online Multiplayer Matches (Live & Async)
  // ---------------------------------------------------------------------------

  Future<List<DoomlingsMatchSummary>> listMatches({
    String filter = 'mine',
    int page = 1,
    int limit = 25,
  }) async {
    final json = await _api.get(
      '/arcade/doomlings/matches',
      queryParams: {'filter': filter, 'page': '$page', 'limit': '$limit'},
      token: await _token(),
    );
    final data = json['data'] as List<dynamic>? ?? const [];
    return data
        .map((e) => DoomlingsMatchSummary.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<DoomlingsMatchDetail> createMatch({
    required String title,
    required String mode,
    required String timezone,
    List<String> inviteUserIds = const [],
  }) async {
    final json = await _api.post(
      '/arcade/doomlings/matches',
      body: {
        'title': title,
        'mode': mode,
        'timezone': timezone,
        'inviteUserIds': inviteUserIds,
      },
      token: await _token(),
    );
    return DoomlingsMatchDetail.fromJson(json['data'] as Map<String, dynamic>);
  }

  Future<DoomlingsMatchDetail> getMatch(String matchId) async {
    final json = await _api.get(
      '/arcade/doomlings/matches/$matchId',
      token: await _token(),
    );
    return DoomlingsMatchDetail.fromJson(json['data'] as Map<String, dynamic>);
  }

  Future<DoomlingsMatchDetail> joinMatch(String matchId) async {
    final json = await _api.post(
      '/arcade/doomlings/matches/$matchId/join',
      token: await _token(),
    );
    return DoomlingsMatchDetail.fromJson(json['data'] as Map<String, dynamic>);
  }

  Future<void> declineMatch(String matchId) async {
    await _api.post(
      '/arcade/doomlings/matches/$matchId/decline',
      token: await _token(),
    );
  }

  Future<void> leaveMatch(String matchId) async {
    await _api.post(
      '/arcade/doomlings/matches/$matchId/leave',
      token: await _token(),
    );
  }

  Future<DoomlingsMatchDetail> inviteUsers(
    String matchId,
    List<String> userIds,
  ) async {
    final json = await _api.post(
      '/arcade/doomlings/matches/$matchId/invite',
      body: {'userIds': userIds},
      token: await _token(),
    );
    return DoomlingsMatchDetail.fromJson(json['data'] as Map<String, dynamic>);
  }

  Future<DoomlingsMatchDetail> startMatch(String matchId) async {
    final json = await _api.post(
      '/arcade/doomlings/matches/$matchId/start',
      token: await _token(),
    );
    return DoomlingsMatchDetail.fromJson(json['data'] as Map<String, dynamic>);
  }

  Future<DoomlingsMatchDetail> applyAction(
    String matchId, {
    required int expectedVersion,
    required String type,
    String? cardKey,
    int? targetSeat,
    dynamic selection,
  }) async {
    final body = <String, dynamic>{
      'expectedVersion': expectedVersion,
      'type': type,
      'cardKey': ?cardKey,
      'targetSeat': ?targetSeat,
      'selection': ?selection,
    };
    final json = await _api.post(
      '/arcade/doomlings/matches/$matchId/actions',
      body: body,
      token: await _token(),
    );
    return DoomlingsMatchDetail.fromJson(json['data'] as Map<String, dynamic>);
  }

  Future<void> deleteMatch(String matchId) async {
    await _api.delete(
      '/arcade/doomlings/matches/$matchId',
      token: await _token(),
    );
  }

  /// Entscheidet, ob ein eingehendes Echtzeit-Event einen Reload auslösen muss.
  ///
  /// Lobby-Events (`player_joined`, `player_left`, `player_declined`,
  /// `players_invited`) erhöhen `stateVersion` serverseitig nicht, müssen aber
  /// trotzdem sofort neu geladen werden.
  static bool shouldReloadMatch({
    required DoomlingsMatchDetail? current,
    required int remoteVersion,
    required String eventType,
  }) {
    if (current == null) return true;
    if (remoteVersion > current.stateVersion) return true;
    if (current.status == 'lobby') return true;
    return eventType == 'match_deleted';
  }

  /// Öffnet eine Echtzeit-Subscription auf `doomlings:<matchId>` über Centrifugo.
  ///
  /// Meldet Spielzug-Updates (`stateVersion`) und Lobby-Events (`eventType`).
  /// Nach Reconnects oder Recovery-Lücken wird [onResync] aufgerufen.
  /// Gibt ein Cleanup-Callback zurück. Fehler degradieren still auf Pull/Polling.
  Future<Future<void> Function()> watchMatch(
    String matchId,
    void Function(int stateVersion, String eventType) onUpdate, {
    void Function()? onResync,
  }) => _watchChannel(
    'doomlings:$matchId',
    onPublication: (data) {
      final ver = (data['stateVersion'] as num?)?.toInt() ?? 0;
      final eventType = data['eventType'] as String? ?? '';
      onUpdate(ver, eventType);
    },
    onResync: onResync,
  );

  /// Öffnet eine Echtzeit-Subscription auf `user:<userId>` für Lobby-Einladungen
  /// und Zug-Updates in der Partien-Übersicht.
  Future<Future<void> Function()> watchUserMatches(
    String userId,
    void Function() onUpdate, {
    void Function()? onResync,
  }) => _watchChannel(
    'user:$userId',
    onPublication: (data) {
      if (data['type'] == 'doomlings_match_updated') {
        onUpdate();
      }
    },
    onResync: onResync,
  );

  Future<Future<void> Function()> _watchChannel(
    String channel, {
    required void Function(Map<String, dynamic> data) onPublication,
    void Function()? onResync,
  }) async {
    centrifuge.Client? client;
    var closed = false;
    var everConnected = false;

    try {
      final tokenInfo = await _auth.getCentrifugoToken();
      if (tokenInfo.url.isEmpty || tokenInfo.token.isEmpty) {
        return () async {};
      }
      client = centrifuge.createClient(
        tokenInfo.url,
        centrifuge.ClientConfig(
          token: tokenInfo.token,
          getToken: (_) async {
            final refreshed = await _auth.getCentrifugoToken();
            return refreshed.token;
          },
        ),
      );

      client.connected.listen((_) {
        if (closed) return;
        if (everConnected) {
          _log.info('Reconnected to Centrifugo ($channel)');
          onResync?.call();
        } else {
          _log.info('Connected to Centrifugo ($channel)');
        }
        everConnected = true;
      });
      client.disconnected.listen((event) {
        if (closed) return;
        _log.warning(
          'Disconnected from Centrifugo ($channel): '
          'code=${event.code} reason=${event.reason}',
        );
      });
      client.error.listen((event) {
        if (closed) return;
        _log.warning('Centrifugo client error ($channel): ${event.error}');
      });

      final sub = client.newSubscription(channel);
      sub.publication.listen((event) {
        if (closed) return;
        try {
          final decoded = jsonDecode(utf8.decode(event.data));
          if (decoded is Map<String, dynamic>) {
            onPublication(decoded);
          }
        } catch (e) {
          _log.fine('Failed to parse doomlings realtime event ($channel): $e');
        }
      });
      sub.subscribed.listen((event) {
        if (closed) return;
        _log.info(
          'Subscribed to $channel '
          '(wasRecovering=${event.wasRecovering}, '
          'recovered=${event.recovered})',
        );
        if (event.wasRecovering && !event.recovered) {
          onResync?.call();
        }
      });
      sub.unsubscribed.listen((event) {
        if (closed) return;
        _log.warning(
          'Unsubscribed from $channel: '
          'code=${event.code} reason=${event.reason}',
        );
      });
      sub.error.listen((event) {
        if (closed) return;
        _log.warning('Subscription error on $channel: ${event.error}');
      });

      unawaited(sub.subscribe());
      unawaited(client.connect());
    } catch (e, st) {
      _log.warning('Centrifugo doomlings watch failed ($channel)', e, st);
    }

    return () async {
      closed = true;
      try {
        await client?.close();
      } catch (_) {}
    };
  }

  // ---------------------------------------------------------------------------
  // Tabletop Score Calculator & Career Stats (/games/doomlings/...)
  // ---------------------------------------------------------------------------

  Future<Map<String, dynamic>> previewScores({
    String? finalCatastropheKey,
    required List<Map<String, dynamic>> players,
  }) async {
    final json = await _api.post(
      '/games/doomlings/score-preview',
      body: {'finalCatastropheKey': ?finalCatastropheKey, 'players': players},
      token: await _token(),
    );
    return json['data'] as Map<String, dynamic>? ?? const {};
  }

  Future<List<Map<String, dynamic>>> listTabletopMatches({
    int limit = 25,
    int offset = 0,
    String? userId,
  }) async {
    final json = await _api.get(
      '/games/doomlings/tabletop-matches',
      queryParams: {'limit': '$limit', 'offset': '$offset', 'userId': ?userId},
      token: await _token(),
    );
    final data = json['data'] as List<dynamic>? ?? const [];
    return data.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<Map<String, dynamic>> getTabletopMatch(String matchId) async {
    final json = await _api.get(
      '/games/doomlings/tabletop-matches/$matchId',
      token: await _token(),
    );
    return json['data'] as Map<String, dynamic>? ?? const {};
  }

  Future<Map<String, dynamic>> createTabletopMatch(
    Map<String, dynamic> payload,
  ) async {
    final json = await _api.post(
      '/games/doomlings/tabletop-matches',
      body: payload,
      token: await _token(),
    );
    return json['data'] as Map<String, dynamic>? ?? const {};
  }

  Future<void> deleteTabletopMatch(String matchId) async {
    await _api.delete(
      '/games/doomlings/tabletop-matches/$matchId',
      token: await _token(),
    );
  }

  Future<List<DoomlingsLeaderboardEntry>> leaderboard({
    String source = 'all',
    String sort = 'wins',
  }) async {
    final json = await _api.get(
      '/games/doomlings/leaderboard',
      queryParams: {'source': source, 'sort': sort},
      token: await _token(),
    );
    final data = json['data'] as List<dynamic>? ?? const [];
    return data
        .map(
          (e) => DoomlingsLeaderboardEntry.fromJson(e as Map<String, dynamic>),
        )
        .toList();
  }

  Future<DoomlingsUserStats> userStats(
    String userId, {
    String source = 'all',
  }) async {
    final json = await _api.get(
      '/games/doomlings/stats/$userId',
      queryParams: {'source': source},
      token: await _token(),
    );
    return DoomlingsUserStats.fromJson(
      json['data'] as Map<String, dynamic>? ?? const {},
    );
  }

  Future<Map<String, dynamic>> compare(
    String userA,
    String userB, {
    String source = 'all',
  }) async {
    final json = await _api.get(
      '/games/doomlings/compare',
      queryParams: {'userIds': '$userA,$userB', 'source': source},
      token: await _token(),
    );
    return json['data'] as Map<String, dynamic>? ?? const {};
  }

  // ---------------------------------------------------------------------------
  // Admin Pack Management (/admin-api/doomlings/...)
  // ---------------------------------------------------------------------------

  Future<DoomlingsAdminPackStatus> getAdminPackStatus() async {
    final json = await _api.get(
      '/admin-api/doomlings/pack/status',
      token: await _token(),
    );
    return DoomlingsAdminPackStatus.fromJson(
      json['data'] as Map<String, dynamic>? ?? const {},
    );
  }

  Future<Uint8List> exportAdminPackZip() async {
    final token = await _token();
    final uri = Uri.parse('${_api.baseUrl}/admin-api/doomlings/pack/export');
    final resp = await _http
        .get(uri, headers: {'Authorization': 'Bearer $token'})
        .timeout(const Duration(seconds: 60));
    if (resp.statusCode != 200) {
      throw ApiException(
        errorCode: 'export_failed',
        statusCode: resp.statusCode,
      );
    }
    return resp.bodyBytes;
  }

  Future<Map<String, dynamic>> importAdminPackZip(
    Uint8List zipBytes, {
    required String adminStepUpToken,
  }) async {
    final json = await _api.post(
      '/admin-api/doomlings/pack/import',
      body: {'zipBase64': base64Encode(zipBytes)},
      token: adminStepUpToken,
    );
    await fetchPackMeta();
    return json['data'] as Map<String, dynamic>? ?? const {};
  }

  Future<DoomlingsPackMeta> invalidateRemoteCaches({
    required String adminStepUpToken,
  }) async {
    final json = await _api.post(
      '/admin-api/doomlings/pack/invalidate-cache',
      token: adminStepUpToken,
    );
    final meta = DoomlingsPackMeta.fromJson(
      json['data'] as Map<String, dynamic>? ?? const {},
    );
    await cardCache.syncCacheGeneration(meta.cacheGeneration);
    return meta;
  }
}
