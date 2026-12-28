// ignore_for_file: prefer_initializing_formals

import '../../../core/network/api_client.dart';
import '../../auth/services/auth_service.dart';
import '../models/arcade_models.dart';

/// Zugriff auf die selbst gehosteten Arcade-Browser-Spiele.
///
/// Katalog-/Session-Endpunkte erfordern ein JWT; die spiel-internen
/// Score-/Renew-Endpunkte authentifizieren sich über das ausgestellte
/// Session-Token und werden vom Spiel selbst (im Browser) aufgerufen.
class ArcadeService {
  ArcadeService({required ApiClient api, required AuthService auth})
    : _api = api,
      _auth = auth;

  final ApiClient _api;
  final AuthService _auth;

  Future<String> _token() => _auth.getAccessToken();

  /// Katalog der aktiven Spiele.
  Future<List<ArcadeGame>> listGames() async {
    final data = await _api.get('/arcade/games', token: await _token());
    final list = data['data'];
    if (list is! List) return const <ArcadeGame>[];
    return list
        .whereType<Map<String, dynamic>>()
        .map(ArcadeGame.fromJson)
        .toList();
  }

  /// Detail eines aktiven Spiels.
  Future<ArcadeGame> getGame(String slug) async {
    final data = await _api.get('/arcade/games/$slug', token: await _token());
    final raw = data['data'];
    if (raw is! Map<String, dynamic>) {
      throw const FormatException('Ungültige Spielantwort');
    }
    return ArcadeGame.fromJson(raw);
  }

  /// Paginiertes Leaderboard (Bestwert je Spieler inkl. eigenem Eintrag).
  Future<ArcadeLeaderboard> getLeaderboard(
    String slug, {
    int page = 1,
    int limit = 20,
    String? date,
  }) async {
    final data = await _api.get(
      '/arcade/games/$slug/leaderboard',
      queryParams: <String, String>{
        'page': '$page',
        'limit': '$limit',
        'date': ?date,
      },
      token: await _token(),
    );
    return ArcadeLeaderboard.fromJson(data);
  }

  /// Free-Play-Fortschritt des anfragenden Nutzers.
  Future<ArcadeProgress> getProgress(String slug) async {
    final data = await _api.get(
      '/arcade/games/$slug/progress',
      token: await _token(),
    );
    return ArcadeProgress.fromJson(data);
  }

  /// Daily-Übersicht (Tagesstatus + Streak) für einen Datumsbereich.
  Future<ArcadeDailyOverview> getDailyOverview(
    String slug, {
    String? from,
    String? to,
  }) async {
    final data = await _api.get(
      '/arcade/games/$slug/daily',
      queryParams: <String, String>{'from': ?from, 'to': ?to},
      token: await _token(),
    );
    return ArcadeDailyOverview.fromJson(data);
  }

  /// Paginierte Score-Historie eines Spielers für ein Spiel.
  Future<ArcadeScoreHistory> getScoreHistory(
    String slug,
    String userId, {
    int page = 1,
    int limit = 20,
  }) async {
    final data = await _api.get(
      '/arcade/games/$slug/scores/$userId',
      queryParams: <String, String>{'page': '$page', 'limit': '$limit'},
      token: await _token(),
    );
    return ArcadeScoreHistory.fromJson(data);
  }

  /// Stellt ein Session-Token aus und liefert die spielbare Session.
  Future<ArcadeSession> startSession(String slug) async {
    final data = await _api.post(
      '/arcade/games/$slug/session',
      token: await _token(),
    );
    return ArcadeSession.fromJson(data);
  }
}
