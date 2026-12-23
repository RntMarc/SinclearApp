import 'package:intl/intl.dart';

final NumberFormat _arcadeScoreFormatter = NumberFormat.decimalPattern('de');

/// Formatiert einen ganzzahligen Arcade-Score mit deutschen Tausendertrennern.
String formatArcadeScore(int score) => _arcadeScoreFormatter.format(score);

/// Extrahiert und formatiert `meta.durationMs` (z. B. von Rocket Boost).
///
/// Gibt `null` zurück, wenn kein gültiger positiver Dauerwert vorhanden ist.
String? formatArcadeDurationMs(Map<String, dynamic>? meta) {
  final raw = meta?['durationMs'];
  if (raw is! num || raw < 0) return null;
  final ms = raw.round();
  if (ms < 60000) {
    final seconds = (ms / 1000).toStringAsFixed(1).replaceAll('.', ',');
    return '$seconds s';
  }
  final totalSeconds = ms ~/ 1000;
  final minutes = totalSeconds ~/ 60;
  final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
  return '$minutes:$seconds min';
}

/// Die Score-Richtung eines Arcade-Spiels.
enum ScoreDirection {
  /// Kleinere Werte sind besser (z. B. Zeitrennen).
  asc,

  /// Größere Werte sind besser (z. B. Punkte).
  desc;

  static ScoreDirection fromJson(Object? value) =>
      value == 'asc' ? ScoreDirection.asc : ScoreDirection.desc;
}

/// Ein aktives, selbst gehostetes Arcade-Browser-Spiel aus dem Katalog
/// (`GET /arcade/games`).
class ArcadeGame {
  const ArcadeGame({
    required this.id,
    required this.slug,
    required this.title,
    this.description,
    this.thumbnailUrl,
    required this.scoreDirection,
    required this.playUrl,
  });

  final String id;
  final String slug;
  final String title;
  final String? description;
  final String? thumbnailUrl;
  final ScoreDirection scoreDirection;

  /// Basis-Play-URL ohne Session-Token.
  final String playUrl;

  factory ArcadeGame.fromJson(Map<String, dynamic> json) {
    return ArcadeGame(
      id: json['id'] as String,
      slug: json['slug'] as String,
      title: json['title'] as String,
      description: json['description'] as String?,
      thumbnailUrl: json['thumbnailUrl'] as String?,
      scoreDirection: ScoreDirection.fromJson(json['scoreDirection']),
      playUrl: json['playUrl'] as String? ?? '',
    );
  }
}

/// Paginierungs-Metadaten der Arcade-Listenendpunkte.
class ArcadePaginationMeta {
  const ArcadePaginationMeta({
    required this.page,
    required this.limit,
    required this.total,
    required this.totalPages,
  });

  final int page;
  final int limit;
  final int total;
  final int totalPages;

  bool get hasMore => page < totalPages;

  factory ArcadePaginationMeta.fromJson(Map<String, dynamic> json) {
    return ArcadePaginationMeta(
      page: (json['page'] as num?)?.toInt() ?? 1,
      limit: (json['limit'] as num?)?.toInt() ?? 20,
      total: (json['total'] as num?)?.toInt() ?? 0,
      totalPages: (json['totalPages'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Ein Bestwert-Eintrag eines Spielers im Leaderboard.
class ArcadeLeaderboardEntry {
  const ArcadeLeaderboardEntry({
    required this.rank,
    required this.userId,
    this.displayName,
    this.image,
    required this.score,
    this.meta,
    this.achievedAt,
  });

  final int rank;
  final String userId;
  final String? displayName;
  final String? image;
  final int score;
  final Map<String, dynamic>? meta;
  final String? achievedAt;

  String get name {
    final trimmed = displayName?.trim() ?? '';
    return trimmed.isNotEmpty ? trimmed : 'Spieler';
  }

  factory ArcadeLeaderboardEntry.fromJson(Map<String, dynamic> json) {
    return ArcadeLeaderboardEntry(
      rank: (json['rank'] as num?)?.toInt() ?? 0,
      userId: json['userId'] as String? ?? '',
      displayName: json['displayName'] as String?,
      image: json['image'] as String?,
      score: (json['score'] as num?)?.toInt() ?? 0,
      meta: _parseMeta(json['meta']),
      achievedAt: json['achievedAt'] as String?,
    );
  }
}

/// Paginiertes Leaderboard (`GET /arcade/games/{slug}/leaderboard`).
class ArcadeLeaderboard {
  const ArcadeLeaderboard({
    required this.entries,
    required this.meta,
    required this.scoreDirection,
    this.me,
  });

  final List<ArcadeLeaderboardEntry> entries;
  final ArcadePaginationMeta meta;
  final ScoreDirection scoreDirection;
  final ArcadeLeaderboardEntry? me;

  factory ArcadeLeaderboard.fromJson(Map<String, dynamic> json) {
    final rawMeta = json['meta'];
    final metaMap = rawMeta is Map<String, dynamic>
        ? rawMeta
        : const <String, dynamic>{};
    final rawList = json['data'];
    final rawMe = json['me'];

    return ArcadeLeaderboard(
      entries: rawList is List
          ? rawList
                .whereType<Map<String, dynamic>>()
                .map(ArcadeLeaderboardEntry.fromJson)
                .toList()
          : const <ArcadeLeaderboardEntry>[],
      meta: ArcadePaginationMeta.fromJson(metaMap),
      scoreDirection: ScoreDirection.fromJson(metaMap['scoreDirection']),
      me: rawMe is Map<String, dynamic>
          ? ArcadeLeaderboardEntry.fromJson(rawMe)
          : null,
    );
  }
}

/// Ein einzelner gespeicherter Score-Versuch.
class ArcadeScore {
  const ArcadeScore({
    required this.id,
    required this.userId,
    required this.gameId,
    required this.score,
    this.meta,
    this.createdAt,
  });

  final String id;
  final String userId;
  final String gameId;
  final int score;
  final Map<String, dynamic>? meta;
  final String? createdAt;

  factory ArcadeScore.fromJson(Map<String, dynamic> json) {
    return ArcadeScore(
      id: json['id'] as String? ?? '',
      userId: json['userId'] as String? ?? '',
      gameId: json['gameId'] as String? ?? '',
      score: (json['score'] as num?)?.toInt() ?? 0,
      meta: _parseMeta(json['meta']),
      createdAt: json['createdAt'] as String?,
    );
  }
}

/// Paginierte Score-Historie eines Nutzers
/// (`GET /arcade/games/{slug}/scores/{userId}`).
class ArcadeScoreHistory {
  const ArcadeScoreHistory({
    required this.scores,
    required this.meta,
    required this.bestScore,
    required this.scoreDirection,
    required this.userId,
  });

  final List<ArcadeScore> scores;
  final ArcadePaginationMeta meta;
  final int bestScore;
  final ScoreDirection scoreDirection;
  final String userId;

  factory ArcadeScoreHistory.fromJson(Map<String, dynamic> json) {
    final rawMeta = json['meta'];
    final metaMap = rawMeta is Map<String, dynamic>
        ? rawMeta
        : const <String, dynamic>{};
    final rawList = json['data'];

    return ArcadeScoreHistory(
      scores: rawList is List
          ? rawList
                .whereType<Map<String, dynamic>>()
                .map(ArcadeScore.fromJson)
                .toList()
          : const <ArcadeScore>[],
      meta: ArcadePaginationMeta.fromJson(metaMap),
      bestScore: (json['bestScore'] as num?)?.toInt() ?? 0,
      scoreDirection: ScoreDirection.fromJson(json['scoreDirection']),
      userId: json['userId'] as String? ?? '',
    );
  }
}

Map<String, dynamic>? _parseMeta(Object? value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return Map<String, dynamic>.from(value);
  return null;
}

/// Eine ausgestellte Arcade-Session (`POST /arcade/games/{slug}/session`).
///
/// [playUrl] enthält das kurzlebige [token] bereits im URL-Fragment
/// (`#arcade_token=…`); das Spiel liest es dort aus.
class ArcadeSession {
  const ArcadeSession({
    required this.token,
    required this.playUrl,
    this.expiresAt,
  });

  final String token;
  final String playUrl;
  final String? expiresAt;

  factory ArcadeSession.fromJson(Map<String, dynamic> json) {
    return ArcadeSession(
      token: json['token'] as String? ?? '',
      playUrl: json['playUrl'] as String? ?? '',
      expiresAt: json['expiresAt'] as String?,
    );
  }
}
