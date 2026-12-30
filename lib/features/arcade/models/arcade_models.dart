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

/// Der Wertungsmodus eines Arcade-Spiels.
enum ScoringMode {
  /// Klassische Bestenliste über alle Versuche.
  allTime,

  /// Tägliche Challenge: ein Versuch je UTC-Tag.
  daily;

  static ScoringMode fromJson(Object? value) =>
      value == 'daily' ? ScoringMode.daily : ScoringMode.allTime;
}

/// Start-Modus eines Arcade-Spiels.
enum ArcadeLaunchMode {
  /// Selbst gehostetes Browser-Spiel (`playUrl`).
  web,

  /// Natives Flutter-Spiel innerhalb der App (`flutterRoute`).
  flutter;

  static ArcadeLaunchMode fromJson(Object? value) =>
      value == 'flutter' ? ArcadeLaunchMode.flutter : ArcadeLaunchMode.web;
}

/// Ein aktives, selbst gehostetes Arcade-Browser-Spiel oder natives
/// Flutter-Spiel aus dem Katalog (`GET /arcade/games`).
class ArcadeGame {
  const ArcadeGame({
    required this.id,
    required this.slug,
    required this.title,
    this.description,
    this.thumbnailUrl,
    required this.scoreDirection,
    required this.scoringMode,
    this.launchMode = ArcadeLaunchMode.web,
    this.flutterRoute,
    required this.playUrl,
  });

  final String id;
  final String slug;
  final String title;
  final String? description;
  final String? thumbnailUrl;
  final ScoreDirection scoreDirection;
  final ScoringMode scoringMode;
  final ArcadeLaunchMode launchMode;
  final String? flutterRoute;

  /// Basis-Play-URL ohne Session-Token (leer bei `flutter`-Spielen).
  final String playUrl;

  bool get isDaily => scoringMode == ScoringMode.daily;
  bool get isFlutter => launchMode == ArcadeLaunchMode.flutter;

  factory ArcadeGame.fromJson(Map<String, dynamic> json) {
    return ArcadeGame(
      id: json['id'] as String,
      slug: json['slug'] as String,
      title: json['title'] as String,
      description: json['description'] as String?,
      thumbnailUrl: json['thumbnailUrl'] as String?,
      scoreDirection: ScoreDirection.fromJson(json['scoreDirection']),
      scoringMode: ScoringMode.fromJson(json['scoringMode']),
      launchMode: ArcadeLaunchMode.fromJson(json['launchMode']),
      flutterRoute: json['flutterRoute'] as String?,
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
    this.challengeDate,
    this.me,
  });

  final List<ArcadeLeaderboardEntry> entries;
  final ArcadePaginationMeta meta;
  final ScoreDirection scoreDirection;
  final String? challengeDate;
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
      challengeDate: metaMap['challengeDate'] as String?,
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
    this.challengeDate,
    this.meta,
    this.createdAt,
  });

  final String id;
  final String userId;
  final String gameId;
  final int score;
  final String? challengeDate;
  final Map<String, dynamic>? meta;
  final String? createdAt;

  factory ArcadeScore.fromJson(Map<String, dynamic> json) {
    return ArcadeScore(
      id: json['id'] as String? ?? '',
      userId: json['userId'] as String? ?? '',
      gameId: json['gameId'] as String? ?? '',
      score: (json['score'] as num?)?.toInt() ?? 0,
      challengeDate: json['challengeDate'] as String?,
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

/// Ein gelöster Free-Play-Level samt Bestwerten.
class ArcadeLevelProgress {
  const ArcadeLevelProgress({
    required this.boardSize,
    required this.levelNumber,
    required this.bestTimeMs,
    this.bestMoves,
    this.hintsUsed = 0,
    this.updatedAt,
  });

  final int boardSize;
  final int levelNumber;
  final int bestTimeMs;
  final int? bestMoves;
  final int hintsUsed;
  final String? updatedAt;

  factory ArcadeLevelProgress.fromJson(Map<String, dynamic> json) {
    return ArcadeLevelProgress(
      boardSize: (json['boardSize'] as num?)?.toInt() ?? 0,
      levelNumber: (json['levelNumber'] as num?)?.toInt() ?? 0,
      bestTimeMs: (json['bestTimeMs'] as num?)?.toInt() ?? 0,
      bestMoves: (json['bestMoves'] as num?)?.toInt(),
      hintsUsed: (json['hintsUsed'] as num?)?.toInt() ?? 0,
      updatedAt: json['updatedAt'] as String?,
    );
  }
}

/// Free-Play-Fortschritt des anfragenden Nutzers.
class ArcadeProgress {
  const ArcadeProgress({required this.solvedLevels, required this.levels});

  final int solvedLevels;
  final List<ArcadeLevelProgress> levels;

  factory ArcadeProgress.fromJson(Map<String, dynamic> json) {
    final raw = json['data'];
    final data = raw is Map<String, dynamic> ? raw : const <String, dynamic>{};
    final rawLevels = data['levels'];
    return ArcadeProgress(
      solvedLevels: (data['solvedLevels'] as num?)?.toInt() ?? 0,
      levels: rawLevels is List
          ? rawLevels
                .whereType<Map<String, dynamic>>()
                .map(ArcadeLevelProgress.fromJson)
                .toList()
          : const <ArcadeLevelProgress>[],
    );
  }
}

/// Tagesstatus eines Daily-Kalendertags.
enum ArcadeDailyStatus {
  completed,
  inProgress,
  failed,
  missed,
  available,
  locked;

  static ArcadeDailyStatus fromJson(Object? value) {
    return switch (value) {
      'completed' => ArcadeDailyStatus.completed,
      'in_progress' => ArcadeDailyStatus.inProgress,
      'failed' => ArcadeDailyStatus.failed,
      'missed' => ArcadeDailyStatus.missed,
      'available' => ArcadeDailyStatus.available,
      _ => ArcadeDailyStatus.locked,
    };
  }
}

/// Ein einzelner Tag der Daily-Übersicht.
class ArcadeDailyDay {
  const ArcadeDailyDay({
    required this.date,
    required this.status,
    this.durationMs,
  });

  final String date;
  final ArcadeDailyStatus status;
  final int? durationMs;

  factory ArcadeDailyDay.fromJson(Map<String, dynamic> json) {
    return ArcadeDailyDay(
      date: json['date'] as String? ?? '',
      status: ArcadeDailyStatus.fromJson(json['status']),
      durationMs: (json['durationMs'] as num?)?.toInt(),
    );
  }
}

/// Daily-Übersicht mit Streak und Tagesstatus.
class ArcadeDailyOverview {
  const ArcadeDailyOverview({
    required this.today,
    required this.startDate,
    required this.currentStreak,
    required this.longestStreak,
    required this.days,
  });

  final String today;
  final String startDate;
  final int currentStreak;
  final int longestStreak;
  final List<ArcadeDailyDay> days;

  factory ArcadeDailyOverview.fromJson(Map<String, dynamic> json) {
    final raw = json['data'];
    final data = raw is Map<String, dynamic> ? raw : const <String, dynamic>{};
    final rawDays = data['days'];
    return ArcadeDailyOverview(
      today: data['today'] as String? ?? '',
      startDate: data['startDate'] as String? ?? '',
      currentStreak: (data['currentStreak'] as num?)?.toInt() ?? 0,
      longestStreak: (data['longestStreak'] as num?)?.toInt() ?? 0,
      days: rawDays is List
          ? rawDays
                .whereType<Map<String, dynamic>>()
                .map(ArcadeDailyDay.fromJson)
                .toList()
          : const <ArcadeDailyDay>[],
    );
  }
}
