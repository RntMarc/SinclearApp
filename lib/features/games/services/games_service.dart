// ignore_for_file: prefer_initializing_formals

import 'package:flutter/foundation.dart' show Listenable;

import '../../../core/network/api_client.dart';
import '../../auth/services/auth_service.dart';
import '../models/game_models.dart';
import '../models/minecraft_overview.dart';
import '../models/minecraft_server_status.dart';
import '../models/minecraft_telemetry.dart';
import 'bowling_service.dart';
import 'minecraft_icon_atlas_service.dart';
import 'minecraft_status_service.dart';

/// Zugriff auf verknüpfte Spiele-Accounts und Spielstatistiken.
class GamesService {
  GamesService({
    required ApiClient api,
    required AuthService auth,
    MinecraftStatusService? minecraftStatus,
    MinecraftIconAtlasService? minecraftIcons,
  }) : _api = api,
       _auth = auth,
       _minecraftStatus = minecraftStatus ?? MinecraftStatusService(),
       minecraftIcons =
           minecraftIcons ??
           MinecraftIconAtlasService.fromApiBaseUrl(api.baseUrl);

  final ApiClient _api;
  final AuthService _auth;
  final MinecraftStatusService _minecraftStatus;

  /// Selbst gehostete Sprite-Atlanten (Blöcke, Items & Mob-Köpfe) vom API-Server.
  final MinecraftIconAtlasService minecraftIcons;

  /// Manuelle Bowling-Matches, Ranglisten, Vergleiche und Statistiken.
  late final BowlingService bowling = BowlingService(api: _api, auth: _auth);

  /// Die API akzeptiert höchstens 100 Nutzer-IDs pro Batch-Abfrage.
  static const int maxBatchUsers = 100;

  Future<String> _token() => _auth.getAccessToken();

  /// Eigene verknüpfte Accounts.
  Future<List<GameAccount>> listMine() async {
    final data = await _api.get('/user/me/games', token: await _token());
    return _parseAccounts(data);
  }

  /// Verknüpft (oder ersetzt) den Account für ein Spiel.
  Future<GameAccount> link(String game, String accountId) async {
    final data = await _api.put(
      '/user/me/games/$game',
      body: <String, dynamic>{'accountId': accountId},
      token: await _token(),
    );
    return GameAccount.fromJson(data['data'] as Map<String, dynamic>);
  }

  /// Löst die Verknüpfung eines Spiels.
  Future<void> unlink(String game) async {
    await _api.delete('/user/me/games/$game', token: await _token());
  }

  /// Öffentliche Liste der verknüpften Accounts eines anderen Nutzers.
  Future<List<GameAccount>> listForUser(String userId) async {
    final data = await _api.get('/user/$userId/games', token: await _token());
    return _parseAccounts(data);
  }

  /// Statistiken eines einzelnen Nutzers.
  Future<GameStatsResponse> stats(String game, String userId) async {
    final data = await _api.get(
      '/games/$game/stats/$userId',
      token: await _token(),
    );
    return GameStatsResponse.fromJson(data['data'] as Map<String, dynamic>);
  }

  /// Statistiken des aktuell angemeldeten Nutzers (oder `null`, falls nicht
  /// angemeldet).
  Future<GameStatsResponse?> ownStats(String game) async {
    final userId = _auth.userId;
    if (userId == null || userId.isEmpty) return null;
    return stats(game, userId);
  }

  /// Batch-Statistiken (max. 100 IDs pro Aufruf, wird automatisch gechunkt).
  Future<List<GameStatsResponse>> batchStats(
    String game,
    List<String> userIds,
  ) async {
    final unique = userIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList();
    final result = <GameStatsResponse>[];
    for (var start = 0; start < unique.length; start += maxBatchUsers) {
      final end = (start + maxBatchUsers).clamp(0, unique.length);
      final chunk = unique.sublist(start, end);
      final data = await _api.get(
        '/games/$game/stats',
        queryParams: <String, String>{'userIds': chunk.join(',')},
        token: await _token(),
      );
      final list = data['data'];
      if (list is List) {
        result.addAll(
          list.whereType<Map<String, dynamic>>().map(
            GameStatsResponse.fromJson,
          ),
        );
      }
    }
    return result;
  }

  /// Detaillierte Match-Metadaten (Scoreboard, Team-Werte, Items) eines
  /// Deadlock-Matches (`GET /games/deadlock/matches/{matchId}`).
  Future<DeadlockMatchDetail> deadlockMatchDetail(String matchId) async {
    final data = await _api.get(
      '/games/deadlock/matches/$matchId',
      token: await _token(),
    );
    final payload = data['data'];
    return DeadlockMatchDetail.fromJson(
      payload is Map<String, dynamic> ? payload : const <String, dynamic>{},
    );
  }

  /// Detaillierte Match-Daten (Scoreboard, Runden, Operator-Picks) eines
  /// Rainbow Six Siege Matches (`GET /games/siege/matches/{matchId}`).
  Future<SiegeMatchDetail> siegeMatchDetail(String matchId) async {
    final data = await _api.get(
      '/games/siege/matches/$matchId',
      token: await _token(),
    );
    final payload = data['data'];
    return SiegeMatchDetail.fromJson(
      payload is Map<String, dynamic> ? payload : const <String, dynamic>{},
    );
  }

  /// Aggregierte Übersicht aller getrackten Minecraft-Spieler.
  ///
  /// Ohne [serverId] über alle Server; mit [serverId] nur dieser Server.
  /// [limit] trimmt ausschließlich die Rangliste (1–500).
  Future<MinecraftOverview> minecraftOverview({
    String? serverId,
    String? world,
    String? sortCategory,
    String? sortStat,
    int? limit,
  }) async {
    final query = <String, String>{
      if (serverId != null && serverId.isNotEmpty) 'serverId': serverId,
      if (world != null && world.isNotEmpty) 'world': world,
      if (sortCategory != null && sortCategory.isNotEmpty)
        'sortCategory': sortCategory,
      if (sortStat != null && sortStat.isNotEmpty) 'sortStat': sortStat,
      if (limit != null) 'limit': '$limit',
    };
    final data = await _api.get(
      '/minecraft/sources',
      queryParams: query.isEmpty ? null : query,
      token: await _token(),
    );
    final overview = data['data'];
    return MinecraftOverview.fromJson(
      overview is Map<String, dynamic> ? overview : const <String, dynamic>{},
    );
  }

  /// Abgeschlossene Sessions eines Minecraft-Spielers (höchstens [limit]).
  Future<MinecraftPlayerSessions> minecraftPlayerSessions(
    String uuid, {
    String? serverId,
    String? world,
    int limit = 20,
  }) async {
    final query = <String, String>{
      if (serverId != null && serverId.isNotEmpty) 'serverId': serverId,
      if (world != null && world.isNotEmpty) 'world': world,
      'limit': '$limit',
    };
    final data = await _api.get(
      '/minecraft/players/$uuid/sessions',
      queryParams: query,
      token: await _token(),
    );
    final payload = data['data'];
    return MinecraftPlayerSessions.fromJson(
      payload is Map<String, dynamic> ? payload : const <String, dynamic>{},
    );
  }

  /// Zuletzt abgeschlossene Sessions aller getrackten Spieler eines Servers.
  Future<List<MinecraftSession>> minecraftRecentSessions({
    String? serverId,
    String? world,
    int limit = 20,
  }) async {
    final query = <String, String>{
      if (serverId != null && serverId.isNotEmpty) 'serverId': serverId,
      if (world != null && world.isNotEmpty) 'world': world,
      'limit': '$limit',
    };
    final data = await _api.get(
      '/minecraft/sessions',
      queryParams: query,
      token: await _token(),
    );
    final payload = data['data'];
    if (payload is! Map<String, dynamic>) {
      return const <MinecraftSession>[];
    }
    return MinecraftSession.listFromJson(payload['sessions']);
  }

  /// Tagesgenaue Spielzeit- und Session-Aktivität (`GET /minecraft/activity`).
  Future<MinecraftActivity> minecraftActivity({
    String? serverId,
    String? world,
    String? playerUuid,
    int days = 180,
    String? timezone,
  }) async {
    final query = <String, String>{
      if (serverId != null && serverId.isNotEmpty) 'serverId': serverId,
      if (world != null && world.isNotEmpty) 'world': world,
      if (playerUuid != null && playerUuid.isNotEmpty) 'playerUuid': playerUuid,
      'days': '$days',
      if (timezone != null && timezone.isNotEmpty) 'timezone': timezone,
    };
    final data = await _api.get(
      '/minecraft/activity',
      queryParams: query,
      token: await _token(),
    );
    final payload = data['data'];
    return MinecraftActivity.fromJson(
      payload is Map<String, dynamic> ? payload : const <String, dynamic>{},
    );
  }

  /// Erfolge eines Minecraft-Spielers inklusive Katalog und Fehlend-Liste.
  Future<MinecraftPlayerAdvancements> minecraftPlayerAdvancements(
    String uuid, {
    String? serverId,
    String? world,
  }) async {
    final query = <String, String>{
      if (serverId != null && serverId.isNotEmpty) 'serverId': serverId,
      if (world != null && world.isNotEmpty) 'world': world,
    };
    final data = await _api.get(
      '/minecraft/players/$uuid/advancements',
      queryParams: query.isEmpty ? null : query,
      token: await _token(),
    );
    final payload = data['data'];
    return MinecraftPlayerAdvancements.fromJson(
      payload is Map<String, dynamic> ? payload : const <String, dynamic>{},
    );
  }

  /// Erfolge-Rangliste eines Servers (wer hat wie viele).
  Future<MinecraftAdvancementRanking> minecraftAdvancementRanking({
    String? serverId,
    String? world,
    int? limit,
  }) async {
    final query = <String, String>{
      if (serverId != null && serverId.isNotEmpty) 'serverId': serverId,
      if (world != null && world.isNotEmpty) 'world': world,
      if (limit != null) 'limit': '$limit',
    };
    final data = await _api.get(
      '/minecraft/advancements/ranking',
      queryParams: query.isEmpty ? null : query,
      token: await _token(),
    );
    final payload = data['data'];
    return MinecraftAdvancementRanking.fromJson(
      payload is Map<String, dynamic> ? payload : const <String, dynamic>{},
    );
  }

  /// Benachrichtigt Zuhörer, sobald ein neuer Server-Status geladen wurde.
  Listenable get minecraftStatusListenable => _minecraftStatus;

  /// Zuletzt bekannter Status eines Servers aus dem In-Memory-Cache.
  MinecraftServerStatus? cachedMinecraftServerStatus(String? address) =>
      _minecraftStatus.cached(address);

  /// Live-Status eines Servers direkt beim Status-Anbieter.
  ///
  /// [address] ist die von der API gelieferte öffentliche Adresse
  /// (`host[:port]`); ohne Adresse gibt es keinen Status. Der Service cached
  /// kurzzeitig, damit mehrere Widgets denselben Server teilen.
  Future<MinecraftServerStatus?> minecraftServerStatus(
    String? address, {
    bool force = false,
  }) {
    if (address == null || address.trim().isEmpty) {
      return Future<MinecraftServerStatus?>.value();
    }
    return _minecraftStatus.fetch(address, force: force);
  }

  List<GameAccount> _parseAccounts(Map<String, dynamic> data) {
    final list = data['data'];
    if (list is! List) return const <GameAccount>[];
    return list
        .whereType<Map<String, dynamic>>()
        .map(GameAccount.fromJson)
        .toList();
  }
}
