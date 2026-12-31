// ignore_for_file: prefer_initializing_formals

import '../../../core/network/api_client.dart';
import '../../auth/services/auth_service.dart';
import '../models/bowling_models.dart';

/// API-Client für alle Bowling-Endpunkte unter `/games/bowling/*`.
class BowlingService {
  BowlingService({required ApiClient api, required AuthService auth})
    : _api = api,
      _auth = auth;

  final ApiClient _api;
  final AuthService _auth;

  Future<String> _token() => _auth.getAccessToken();

  Future<BowlingMatchListResponse> listMatches({
    BowlingMode? mode,
    String? userId,
    String? placeId,
    String? from,
    String? to,
    String sort = 'date_desc',
    int limit = 30,
    int offset = 0,
  }) async {
    final query = <String, String>{
      if (mode != null) 'mode': mode.slug,
      if (userId != null && userId.isNotEmpty) 'userId': userId,
      if (placeId != null && placeId.isNotEmpty) 'placeId': placeId,
      if (from != null && from.isNotEmpty) 'from': from,
      if (to != null && to.isNotEmpty) 'to': to,
      'sort': sort,
      'limit': '$limit',
      'offset': '$offset',
    };
    final path = Uri(
      path: '/games/bowling/matches',
      queryParameters: query,
    ).toString();
    final data = await _api.get(path, token: await _token());
    final rawItems = data['items'] as List<dynamic>? ?? const <dynamic>[];
    return BowlingMatchListResponse(
      items: rawItems
          .whereType<Map<String, dynamic>>()
          .map(BowlingMatch.fromJson)
          .toList(),
      total: (data['total'] as num?)?.toInt() ?? rawItems.length,
    );
  }

  Future<BowlingMatch> getMatch(String matchId) async {
    final data = await _api.get(
      '/games/bowling/matches/$matchId',
      token: await _token(),
    );
    return BowlingMatch.fromJson(data['data'] as Map<String, dynamic>);
  }

  Future<BowlingMatch> createMatch(Map<String, dynamic> payload) async {
    final data = await _api.post(
      '/games/bowling/matches',
      body: payload,
      token: await _token(),
    );
    return BowlingMatch.fromJson(data['data'] as Map<String, dynamic>);
  }

  Future<BowlingMatch> updateMatch(
    String matchId,
    Map<String, dynamic> payload,
  ) async {
    final data = await _api.put(
      '/games/bowling/matches/$matchId',
      body: payload,
      token: await _token(),
    );
    return BowlingMatch.fromJson(data['data'] as Map<String, dynamic>);
  }

  Future<void> deleteMatch(String matchId) async {
    await _api.delete(
      '/games/bowling/matches/$matchId',
      token: await _token(),
    );
  }

  Future<BowlingMatchPhoto> getMatchPhoto(
    String matchId, {
    bool lowData = false,
  }) async {
    final path = lowData
        ? '/games/bowling/matches/$matchId/photo?media=low'
        : '/games/bowling/matches/$matchId/photo';
    final data = await _api.get(path, token: await _token());
    return BowlingMatchPhoto.fromJson(data['data'] as Map<String, dynamic>);
  }

  Future<List<BowlingLeaderboardEntry>> leaderboard({
    BowlingMode? mode,
    String? placeId,
    String? from,
    String? to,
    int minRounds = 1,
    String sort = 'avg',
  }) async {
    final query = <String, String>{
      if (mode != null) 'mode': mode.slug,
      if (placeId != null && placeId.isNotEmpty) 'placeId': placeId,
      if (from != null && from.isNotEmpty) 'from': from,
      if (to != null && to.isNotEmpty) 'to': to,
      'minRounds': '$minRounds',
      'sort': sort,
    };
    final path = Uri(
      path: '/games/bowling/leaderboard',
      queryParameters: query,
    ).toString();
    final data = await _api.get(path, token: await _token());
    final rawItems = data['items'] as List<dynamic>? ?? const <dynamic>[];
    return rawItems
        .whereType<Map<String, dynamic>>()
        .map(BowlingLeaderboardEntry.fromJson)
        .toList();
  }

  Future<BowlingUserStats> userStats(
    String userId, {
    BowlingMode? mode,
    String? placeId,
    String? from,
    String? to,
  }) async {
    final query = <String, String>{
      if (mode != null) 'mode': mode.slug,
      if (placeId != null && placeId.isNotEmpty) 'placeId': placeId,
      if (from != null && from.isNotEmpty) 'from': from,
      if (to != null && to.isNotEmpty) 'to': to,
    };
    final path = Uri(
      path: '/games/bowling/stats/$userId',
      queryParameters: query.isEmpty ? null : query,
    ).toString();
    final data = await _api.get(path, token: await _token());
    return BowlingUserStats.fromJson(data['data'] as Map<String, dynamic>);
  }

  Future<BowlingCompareResult> compare(
    String userIdA,
    String userIdB, {
    BowlingMode? mode,
    String? placeId,
    String? from,
    String? to,
  }) async {
    final query = <String, String>{
      'userIds': '$userIdA,$userIdB',
      if (mode != null) 'mode': mode.slug,
      if (placeId != null && placeId.isNotEmpty) 'placeId': placeId,
      if (from != null && from.isNotEmpty) 'from': from,
      if (to != null && to.isNotEmpty) 'to': to,
    };
    final path = Uri(
      path: '/games/bowling/compare',
      queryParameters: query,
    ).toString();
    final data = await _api.get(path, token: await _token());
    return BowlingCompareResult.fromJson(data['data'] as Map<String, dynamic>);
  }
}
