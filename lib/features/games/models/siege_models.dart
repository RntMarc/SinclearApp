import 'package:material_ui/material_ui.dart';

/// Parst einen Hex-Farbstring (`#ffe14c` oder `ffe14c`) sicher in eine [Color].
Color? parseSiegeHexColor(String? raw) {
  if (raw == null) return null;
  final cleaned = raw.trim().replaceFirst('#', '');
  if (cleaned.length == 6) {
    final value = int.tryParse('FF$cleaned', radix: 16);
    return value == null ? null : Color(value);
  }
  if (cleaned.length == 8) {
    final value = int.tryParse(cleaned, radix: 16);
    return value == null ? null : Color(value);
  }
  return null;
}

/// Normalisierte Rainbow Six Siege X Statistiken (PC) aus dem API-Cache.
class SiegeStats {
  const SiegeStats({
    this.accountId,
    this.username,
    this.platform = 'pc',
    this.level = 0,
    this.headshotRate = 0,
    this.avatarUrl,
    this.profileUrl,
    this.lastPlayedAt,
    this.updatedAt,
    this.currentSeason,
    this.rank,
    this.rankedSolo,
    this.overall = const SiegeOverall(),
    this.seasons = const <SiegeSeasonRecord>[],
    this.sessions = const <SiegeSession>[],
    this.operators = const <SiegeOperatorStat>[],
    this.maps = const <SiegeMapStat>[],
    this.matchHistory = const <SiegeMatch>[],
    this.bans = const <SiegeBan>[],
    this.detailsSyncedAt,
    this.syncedAt,
  });

  final String? accountId;
  final String? username;
  final String platform;
  final int level;
  final double headshotRate;
  final String? avatarUrl;
  final String? profileUrl;
  final String? lastPlayedAt;
  final String? updatedAt;
  final SiegeSeasonInfo? currentSeason;
  final SiegeRank? rank;
  final SiegeRank? rankedSolo;
  final SiegeOverall overall;
  final List<SiegeSeasonRecord> seasons;
  final List<SiegeSession> sessions;
  final List<SiegeOperatorStat> operators;
  final List<SiegeMapStat> maps;
  final List<SiegeMatch> matchHistory;
  final List<SiegeBan> bans;
  final String? detailsSyncedAt;
  final String? syncedAt;

  factory SiegeStats.fromJson(Map<String, dynamic> json) {
    return SiegeStats(
      accountId: json['accountId']?.toString(),
      username: json['username'] as String?,
      platform: json['platform'] as String? ?? 'pc',
      level: (json['level'] as num?)?.toInt() ?? 0,
      headshotRate: (json['headshotRate'] as num?)?.toDouble() ?? 0,
      avatarUrl: json['avatarUrl'] as String?,
      profileUrl: json['profileUrl'] as String?,
      lastPlayedAt: json['lastPlayedAt'] as String?,
      updatedAt: json['updatedAt'] as String?,
      currentSeason: json['currentSeason'] is Map<String, dynamic>
          ? SiegeSeasonInfo.fromJson(
              json['currentSeason'] as Map<String, dynamic>,
            )
          : null,
      rank: json['rank'] is Map<String, dynamic>
          ? SiegeRank.fromJson(json['rank'] as Map<String, dynamic>)
          : null,
      rankedSolo: json['rankedSolo'] is Map<String, dynamic>
          ? SiegeRank.fromJson(json['rankedSolo'] as Map<String, dynamic>)
          : null,
      overall: json['overall'] is Map<String, dynamic>
          ? SiegeOverall.fromJson(json['overall'] as Map<String, dynamic>)
          : const SiegeOverall(),
      seasons: _mapList(json['seasons'], SiegeSeasonRecord.fromJson),
      sessions: _mapList(json['sessions'], SiegeSession.fromJson),
      operators: _mapList(json['operators'], SiegeOperatorStat.fromJson),
      maps: _mapList(json['maps'], SiegeMapStat.fromJson),
      matchHistory: _mapList(json['matchHistory'], SiegeMatch.fromJson),
      bans: _mapList(json['bans'], SiegeBan.fromJson),
      detailsSyncedAt: json['detailsSyncedAt'] as String?,
      syncedAt: json['syncedAt'] as String?,
    );
  }
}

class SiegeSeasonInfo {
  const SiegeSeasonInfo({
    required this.slug,
    required this.name,
    this.year,
    this.season,
    this.primaryColor,
    this.secondaryColor,
  });

  final String slug;
  final String name;
  final int? year;
  final int? season;
  final String? primaryColor;
  final String? secondaryColor;

  String get shortCode =>
      year != null && season != null ? 'Y${year}S$season' : slug;

  factory SiegeSeasonInfo.fromJson(Map<String, dynamic> json) {
    return SiegeSeasonInfo(
      slug: json['slug'] as String? ?? '',
      name: json['name'] as String? ?? '',
      year: (json['year'] as num?)?.toInt(),
      season: (json['season'] as num?)?.toInt(),
      primaryColor: json['primaryColor'] as String?,
      secondaryColor: json['secondaryColor'] as String?,
    );
  }
}

class SiegeRank {
  const SiegeRank({
    this.seasonSlug = '',
    this.seasonName = '',
    this.rankSlug = '',
    this.rankName = 'Unranked',
    this.tierSlug,
    this.tierName,
    this.tierColor,
    this.rankPoints = 0,
    this.maxRankSlug = '',
    this.maxRankName = '',
    this.maxRankPoints = 0,
    this.rankPosition,
    this.maxRankPosition,
    this.minPoints,
    this.maxPoints,
  });

  final String seasonSlug;
  final String seasonName;
  final String rankSlug;
  final String rankName;
  final String? tierSlug;
  final String? tierName;
  final String? tierColor;
  final int rankPoints;
  final String maxRankSlug;
  final String maxRankName;
  final int maxRankPoints;
  final int? rankPosition;
  final int? maxRankPosition;
  final int? minPoints;
  final int? maxPoints;

  /// Fortschritt (0.0 bis 1.0) innerhalb des aktuellen Rangs, falls Grenzen
  /// bekannt sind.
  double? get tierProgress {
    final min = minPoints;
    final max = maxPoints;
    if (min == null || max == null || max <= min) return null;
    return ((rankPoints - min) / (max - min)).clamp(0.0, 1.0);
  }

  factory SiegeRank.fromJson(Map<String, dynamic> json) {
    return SiegeRank(
      seasonSlug: json['seasonSlug'] as String? ?? '',
      seasonName: json['seasonName'] as String? ?? '',
      rankSlug: json['rankSlug'] as String? ?? '',
      rankName: json['rankName'] as String? ?? 'Unranked',
      tierSlug: json['tierSlug'] as String?,
      tierName: json['tierName'] as String?,
      tierColor: json['tierColor'] as String?,
      rankPoints: (json['rankPoints'] as num?)?.toInt() ?? 0,
      maxRankSlug: json['maxRankSlug'] as String? ?? '',
      maxRankName: json['maxRankName'] as String? ?? '',
      maxRankPoints: (json['maxRankPoints'] as num?)?.toInt() ?? 0,
      rankPosition: (json['rankPosition'] as num?)?.toInt(),
      maxRankPosition: (json['maxRankPosition'] as num?)?.toInt(),
      minPoints: (json['minPoints'] as num?)?.toInt(),
      maxPoints: (json['maxPoints'] as num?)?.toInt(),
    );
  }
}

class SiegeOverall {
  const SiegeOverall({
    this.matches = 0,
    this.wins = 0,
    this.losses = 0,
    this.draws = 0,
    this.abandons = 0,
    this.winRate = 0,
    this.kills = 0,
    this.deaths = 0,
    this.assists = 0,
    this.headshots = 0,
    this.kd = 0,
    this.kda = 0,
    this.headshotRate,
    this.killsPerMatch = 0,
  });

  final int matches;
  final int wins;
  final int losses;
  final int draws;
  final int abandons;
  final double winRate;
  final int kills;
  final int deaths;
  final int assists;
  final int headshots;
  final double kd;
  final double kda;
  final double? headshotRate;
  final double killsPerMatch;

  factory SiegeOverall.fromJson(Map<String, dynamic> json) {
    return SiegeOverall(
      matches: (json['matches'] as num?)?.toInt() ?? 0,
      wins: (json['wins'] as num?)?.toInt() ?? 0,
      losses: (json['losses'] as num?)?.toInt() ?? 0,
      draws: (json['draws'] as num?)?.toInt() ?? 0,
      abandons: (json['abandons'] as num?)?.toInt() ?? 0,
      winRate: (json['winRate'] as num?)?.toDouble() ?? 0,
      kills: (json['kills'] as num?)?.toInt() ?? 0,
      deaths: (json['deaths'] as num?)?.toInt() ?? 0,
      assists: (json['assists'] as num?)?.toInt() ?? 0,
      headshots: (json['headshots'] as num?)?.toInt() ?? 0,
      kd: (json['kd'] as num?)?.toDouble() ?? 0,
      kda: (json['kda'] as num?)?.toDouble() ?? 0,
      headshotRate: (json['headshotRate'] as num?)?.toDouble(),
      killsPerMatch: (json['killsPerMatch'] as num?)?.toDouble() ?? 0,
    );
  }
}

class SiegeSeasonRecord {
  const SiegeSeasonRecord({
    required this.seasonSlug,
    required this.seasonName,
    this.year,
    this.season,
    this.primaryColor,
    this.rankSlug,
    this.rankName,
    this.tierColor,
    this.rankPoints,
    this.maxRankName,
    this.maxRankPoints,
    this.matches = 0,
    this.wins = 0,
    this.losses = 0,
    this.abandons = 0,
    this.winRate = 0,
    this.kills = 0,
    this.deaths = 0,
    this.kd = 0,
    this.headshotRate,
  });

  final String seasonSlug;
  final String seasonName;
  final int? year;
  final int? season;
  final String? primaryColor;
  final String? rankSlug;
  final String? rankName;
  final String? tierColor;
  final int? rankPoints;
  final String? maxRankName;
  final int? maxRankPoints;
  final int matches;
  final int wins;
  final int losses;
  final int abandons;
  final double winRate;
  final int kills;
  final int deaths;
  final double kd;
  final double? headshotRate;

  String get shortCode =>
      year != null && season != null ? 'Y${year}S$season' : '';

  factory SiegeSeasonRecord.fromJson(Map<String, dynamic> json) {
    return SiegeSeasonRecord(
      seasonSlug: json['seasonSlug'] as String? ?? '',
      seasonName: json['seasonName'] as String? ?? '',
      year: (json['year'] as num?)?.toInt(),
      season: (json['season'] as num?)?.toInt(),
      primaryColor: json['primaryColor'] as String?,
      rankSlug: json['rankSlug'] as String?,
      rankName: json['rankName'] as String?,
      tierColor: json['tierColor'] as String?,
      rankPoints: (json['rankPoints'] as num?)?.toInt(),
      maxRankName: json['maxRankName'] as String?,
      maxRankPoints: (json['maxRankPoints'] as num?)?.toInt(),
      matches: (json['matches'] as num?)?.toInt() ?? 0,
      wins: (json['wins'] as num?)?.toInt() ?? 0,
      losses: (json['losses'] as num?)?.toInt() ?? 0,
      abandons: (json['abandons'] as num?)?.toInt() ?? 0,
      winRate: (json['winRate'] as num?)?.toDouble() ?? 0,
      kills: (json['kills'] as num?)?.toInt() ?? 0,
      deaths: (json['deaths'] as num?)?.toInt() ?? 0,
      kd: (json['kd'] as num?)?.toDouble() ?? 0,
      headshotRate: (json['headshotRate'] as num?)?.toDouble(),
    );
  }
}

class SiegeSession {
  const SiegeSession({
    this.createdAt,
    this.rankSlug = '',
    this.rankName = '',
    this.tierColor,
    this.rankPoints,
    this.rankPointsDelta,
    this.topRankPosition,
    this.wins = 0,
    this.losses = 0,
    this.abandons = 0,
  });

  final String? createdAt;
  final String rankSlug;
  final String rankName;
  final String? tierColor;
  final int? rankPoints;
  final int? rankPointsDelta;
  final int? topRankPosition;
  final int wins;
  final int losses;
  final int abandons;

  factory SiegeSession.fromJson(Map<String, dynamic> json) {
    return SiegeSession(
      createdAt: json['createdAt'] as String?,
      rankSlug: json['rankSlug'] as String? ?? '',
      rankName: json['rankName'] as String? ?? '',
      tierColor: json['tierColor'] as String?,
      rankPoints: (json['rankPoints'] as num?)?.toInt(),
      rankPointsDelta: (json['rankPointsDelta'] as num?)?.toInt(),
      topRankPosition: (json['topRankPosition'] as num?)?.toInt(),
      wins: (json['wins'] as num?)?.toInt() ?? 0,
      losses: (json['losses'] as num?)?.toInt() ?? 0,
      abandons: (json['abandons'] as num?)?.toInt() ?? 0,
    );
  }
}

class SiegeOperatorStat {
  const SiegeOperatorStat({
    required this.operatorSlug,
    required this.operatorName,
    this.side,
    this.sideName,
    this.color,
    this.ctu,
    this.roundsPlayed = 0,
    this.wins = 0,
    this.losses = 0,
    this.winRate = 0,
    this.kills = 0,
    this.deaths = 0,
    this.assists = 0,
    this.headshots = 0,
    this.kd = 0,
    this.headshotRate = 0,
    this.openingKills = 0,
    this.openingDeaths = 0,
    this.clutchesWon = 0,
    this.clutchesLost = 0,
    this.multiKills2k = 0,
    this.multiKills3k = 0,
    this.multiKills4k = 0,
    this.multiKills5k = 0,
  });

  final String operatorSlug;
  final String operatorName;
  final String? side;
  final String? sideName;
  final String? color;
  final String? ctu;
  final int roundsPlayed;
  final int wins;
  final int losses;
  final double winRate;
  final int kills;
  final int deaths;
  final int assists;
  final int headshots;
  final double kd;
  final double headshotRate;
  final int openingKills;
  final int openingDeaths;
  final int clutchesWon;
  final int clutchesLost;
  final int multiKills2k;
  final int multiKills3k;
  final int multiKills4k;
  final int multiKills5k;

  int get totalMultiKills =>
      multiKills2k + multiKills3k + multiKills4k + multiKills5k;

  factory SiegeOperatorStat.fromJson(Map<String, dynamic> json) {
    return SiegeOperatorStat(
      operatorSlug: json['operatorSlug'] as String? ?? '',
      operatorName: json['operatorName'] as String? ?? '',
      side: json['side'] as String?,
      sideName: json['sideName'] as String?,
      color: json['color'] as String?,
      ctu: json['ctu'] as String?,
      roundsPlayed: (json['roundsPlayed'] as num?)?.toInt() ?? 0,
      wins: (json['wins'] as num?)?.toInt() ?? 0,
      losses: (json['losses'] as num?)?.toInt() ?? 0,
      winRate: (json['winRate'] as num?)?.toDouble() ?? 0,
      kills: (json['kills'] as num?)?.toInt() ?? 0,
      deaths: (json['deaths'] as num?)?.toInt() ?? 0,
      assists: (json['assists'] as num?)?.toInt() ?? 0,
      headshots: (json['headshots'] as num?)?.toInt() ?? 0,
      kd: (json['kd'] as num?)?.toDouble() ?? 0,
      headshotRate: (json['headshotRate'] as num?)?.toDouble() ?? 0,
      openingKills: (json['openingKills'] as num?)?.toInt() ?? 0,
      openingDeaths: (json['openingDeaths'] as num?)?.toInt() ?? 0,
      clutchesWon: (json['clutchesWon'] as num?)?.toInt() ?? 0,
      clutchesLost: (json['clutchesLost'] as num?)?.toInt() ?? 0,
      multiKills2k: (json['multiKills2k'] as num?)?.toInt() ?? 0,
      multiKills3k: (json['multiKills3k'] as num?)?.toInt() ?? 0,
      multiKills4k: (json['multiKills4k'] as num?)?.toInt() ?? 0,
      multiKills5k: (json['multiKills5k'] as num?)?.toInt() ?? 0,
    );
  }
}

class SiegeMapStat {
  const SiegeMapStat({
    required this.mapSlug,
    required this.mapName,
    this.matchesPlayed = 0,
    this.wins = 0,
    this.losses = 0,
    this.draws = 0,
    this.abandons = 0,
    this.winRate = 0,
    this.rounds = 0,
    this.roundWins = 0,
    this.roundLosses = 0,
    this.kills = 0,
    this.deaths = 0,
    this.assists = 0,
    this.headshots = 0,
    this.kd = 0,
    this.headshotRate = 0,
    this.playtimeSeconds = 0,
    this.clutchesWon = 0,
    this.openingKills = 0,
    this.openingDeaths = 0,
  });

  final String mapSlug;
  final String mapName;
  final int matchesPlayed;
  final int wins;
  final int losses;
  final int draws;
  final int abandons;
  final double winRate;
  final int rounds;
  final int roundWins;
  final int roundLosses;
  final int kills;
  final int deaths;
  final int assists;
  final int headshots;
  final double kd;
  final double headshotRate;
  final int playtimeSeconds;
  final int clutchesWon;
  final int openingKills;
  final int openingDeaths;

  factory SiegeMapStat.fromJson(Map<String, dynamic> json) {
    return SiegeMapStat(
      mapSlug: json['mapSlug'] as String? ?? '',
      mapName: json['mapName'] as String? ?? '',
      matchesPlayed: (json['matchesPlayed'] as num?)?.toInt() ?? 0,
      wins: (json['wins'] as num?)?.toInt() ?? 0,
      losses: (json['losses'] as num?)?.toInt() ?? 0,
      draws: (json['draws'] as num?)?.toInt() ?? 0,
      abandons: (json['abandons'] as num?)?.toInt() ?? 0,
      winRate: (json['winRate'] as num?)?.toDouble() ?? 0,
      rounds: (json['rounds'] as num?)?.toInt() ?? 0,
      roundWins: (json['roundWins'] as num?)?.toInt() ?? 0,
      roundLosses: (json['roundLosses'] as num?)?.toInt() ?? 0,
      kills: (json['kills'] as num?)?.toInt() ?? 0,
      deaths: (json['deaths'] as num?)?.toInt() ?? 0,
      assists: (json['assists'] as num?)?.toInt() ?? 0,
      headshots: (json['headshots'] as num?)?.toInt() ?? 0,
      kd: (json['kd'] as num?)?.toDouble() ?? 0,
      headshotRate: (json['headshotRate'] as num?)?.toDouble() ?? 0,
      playtimeSeconds: (json['playtimeSeconds'] as num?)?.toInt() ?? 0,
      clutchesWon: (json['clutchesWon'] as num?)?.toInt() ?? 0,
      openingKills: (json['openingKills'] as num?)?.toInt() ?? 0,
      openingDeaths: (json['openingDeaths'] as num?)?.toInt() ?? 0,
    );
  }
}

class SiegeMatch {
  const SiegeMatch({
    required this.matchId,
    this.playlistSlug = '',
    this.playlistName = '',
    this.modeSlug = '',
    this.modeName = '',
    this.mapSlug = '',
    this.mapName = '',
    this.endReasonSlug,
    this.scores = const <int>[],
    this.playerTeam = 0,
    this.teamScore = 0,
    this.enemyScore = 0,
    this.outcome = '',
    this.outcomeName = '',
    this.startedAt,
    this.endedAt,
    this.durationSeconds = 0,
    this.kills = 0,
    this.deaths = 0,
    this.assists = 0,
    this.headshots = 0,
    this.rounds = 0,
    this.openingKills = 0,
    this.openingDeaths = 0,
    this.clutchesWon = 0,
    this.rankPoints,
    this.rankPointsDelta,
    this.rankName,
    this.tierColor,
  });

  final String matchId;
  final String playlistSlug;
  final String playlistName;
  final String modeSlug;
  final String modeName;
  final String mapSlug;
  final String mapName;
  final String? endReasonSlug;
  final List<int> scores;
  final int playerTeam;
  final int teamScore;
  final int enemyScore;
  final String outcome;
  final String outcomeName;
  final String? startedAt;
  final String? endedAt;
  final int durationSeconds;
  final int kills;
  final int deaths;
  final int assists;
  final int headshots;
  final int rounds;
  final int openingKills;
  final int openingDeaths;
  final int clutchesWon;
  final int? rankPoints;
  final int? rankPointsDelta;
  final String? rankName;
  final String? tierColor;

  bool get isWin => outcome.toLowerCase() == 'win';
  bool get isLoss => outcome.toLowerCase() == 'loss';
  bool get isAbandon => outcome.toLowerCase() == 'abandon';

  factory SiegeMatch.fromJson(Map<String, dynamic> json) {
    final rawScores = json['scores'];
    return SiegeMatch(
      matchId: json['matchId']?.toString() ?? '',
      playlistSlug: json['playlistSlug'] as String? ?? '',
      playlistName: json['playlistName'] as String? ?? '',
      modeSlug: json['modeSlug'] as String? ?? '',
      modeName: json['modeName'] as String? ?? '',
      mapSlug: json['mapSlug'] as String? ?? '',
      mapName: json['mapName'] as String? ?? '',
      endReasonSlug: json['endReasonSlug'] as String?,
      scores: rawScores is List
          ? rawScores.whereType<num>().map((n) => n.toInt()).toList()
          : const <int>[],
      playerTeam: (json['playerTeam'] as num?)?.toInt() ?? 0,
      teamScore: (json['teamScore'] as num?)?.toInt() ?? 0,
      enemyScore: (json['enemyScore'] as num?)?.toInt() ?? 0,
      outcome: json['outcome'] as String? ?? '',
      outcomeName: json['outcomeName'] as String? ?? '',
      startedAt: json['startedAt'] as String?,
      endedAt: json['endedAt'] as String?,
      durationSeconds: (json['durationSeconds'] as num?)?.toInt() ?? 0,
      kills: (json['kills'] as num?)?.toInt() ?? 0,
      deaths: (json['deaths'] as num?)?.toInt() ?? 0,
      assists: (json['assists'] as num?)?.toInt() ?? 0,
      headshots: (json['headshots'] as num?)?.toInt() ?? 0,
      rounds: (json['rounds'] as num?)?.toInt() ?? 0,
      openingKills: (json['openingKills'] as num?)?.toInt() ?? 0,
      openingDeaths: (json['openingDeaths'] as num?)?.toInt() ?? 0,
      clutchesWon: (json['clutchesWon'] as num?)?.toInt() ?? 0,
      rankPoints: (json['rankPoints'] as num?)?.toInt(),
      rankPointsDelta: (json['rankPointsDelta'] as num?)?.toInt(),
      rankName: json['rankName'] as String?,
      tierColor: json['tierColor'] as String?,
    );
  }
}

class SiegeBan {
  const SiegeBan({
    this.reasonSlug = '',
    this.reasonName = '',
    this.createdAt,
    this.expiredAt,
  });

  final String reasonSlug;
  final String reasonName;
  final String? createdAt;
  final String? expiredAt;

  factory SiegeBan.fromJson(Map<String, dynamic> json) {
    return SiegeBan(
      reasonSlug: json['reasonSlug'] as String? ?? '',
      reasonName: json['reasonName'] as String? ?? '',
      createdAt: json['createdAt'] as String?,
      expiredAt: json['expiredAt'] as String?,
    );
  }
}

class SiegeMatchDetail {
  const SiegeMatchDetail({
    required this.matchId,
    this.playlistSlug = '',
    this.playlistName = '',
    this.modeSlug = '',
    this.modeName = '',
    this.mapSlug = '',
    this.mapName = '',
    this.endReasonSlug = '',
    this.endReasonName = '',
    this.scores = const <int>[],
    this.startedAt,
    this.endedAt,
    this.durationSeconds = 0,
    this.players = const <SiegeMatchPlayer>[],
    this.rounds = const <SiegeMatchRound>[],
  });

  final String matchId;
  final String playlistSlug;
  final String playlistName;
  final String modeSlug;
  final String modeName;
  final String mapSlug;
  final String mapName;
  final String endReasonSlug;
  final String endReasonName;
  final List<int> scores;
  final String? startedAt;
  final String? endedAt;
  final int durationSeconds;
  final List<SiegeMatchPlayer> players;
  final List<SiegeMatchRound> rounds;

  List<SiegeMatchPlayer> playersForTeam(int team) =>
      players.where((p) => p.team == team).toList();

  factory SiegeMatchDetail.fromJson(Map<String, dynamic> json) {
    final rawScores = json['scores'];
    return SiegeMatchDetail(
      matchId: json['matchId']?.toString() ?? '',
      playlistSlug: json['playlistSlug'] as String? ?? '',
      playlistName: json['playlistName'] as String? ?? '',
      modeSlug: json['modeSlug'] as String? ?? '',
      modeName: json['modeName'] as String? ?? '',
      mapSlug: json['mapSlug'] as String? ?? '',
      mapName: json['mapName'] as String? ?? '',
      endReasonSlug: json['endReasonSlug'] as String? ?? '',
      endReasonName: json['endReasonName'] as String? ?? '',
      scores: rawScores is List
          ? rawScores.whereType<num>().map((n) => n.toInt()).toList()
          : const <int>[],
      startedAt: json['startedAt'] as String?,
      endedAt: json['endedAt'] as String?,
      durationSeconds: (json['durationSeconds'] as num?)?.toInt() ?? 0,
      players: _mapList(json['players'], SiegeMatchPlayer.fromJson),
      rounds: _mapList(json['rounds'], SiegeMatchRound.fromJson),
    );
  }
}

class SiegeBeyondUser {
  const SiegeBeyondUser({
    required this.userId,
    this.displayName,
    this.avatarUrl,
  });

  final String userId;
  final String? displayName;
  final String? avatarUrl;

  factory SiegeBeyondUser.fromJson(Map<String, dynamic> json) {
    return SiegeBeyondUser(
      userId: json['userId']?.toString() ?? '',
      displayName: json['displayName'] as String?,
      avatarUrl: json['avatarUrl'] as String?,
    );
  }
}

class SiegeMatchPlayer {
  const SiegeMatchPlayer({
    required this.profileId,
    required this.username,
    this.team = 0,
    this.outcome = '',
    this.kills = 0,
    this.deaths = 0,
    this.assists = 0,
    this.headshots = 0,
    this.rounds = 0,
    this.openingKills = 0,
    this.openingDeaths = 0,
    this.clutchesWon = 0,
    this.multiKills2k = 0,
    this.multiKills3k = 0,
    this.multiKills4k = 0,
    this.multiKills5k = 0,
    this.rankName,
    this.tierColor,
    this.rankPoints,
    this.rankPointsDelta,
    this.beyondUser,
  });

  final String profileId;
  final String username;
  final int team;
  final String outcome;
  final int kills;
  final int deaths;
  final int assists;
  final int headshots;
  final int rounds;
  final int openingKills;
  final int openingDeaths;
  final int clutchesWon;
  final int multiKills2k;
  final int multiKills3k;
  final int multiKills4k;
  final int multiKills5k;
  final String? rankName;
  final String? tierColor;
  final int? rankPoints;
  final int? rankPointsDelta;
  final SiegeBeyondUser? beyondUser;

  factory SiegeMatchPlayer.fromJson(Map<String, dynamic> json) {
    return SiegeMatchPlayer(
      profileId: json['profileId']?.toString() ?? '',
      username: json['username'] as String? ?? 'Spieler',
      team: (json['team'] as num?)?.toInt() ?? 0,
      outcome: json['outcome'] as String? ?? '',
      kills: (json['kills'] as num?)?.toInt() ?? 0,
      deaths: (json['deaths'] as num?)?.toInt() ?? 0,
      assists: (json['assists'] as num?)?.toInt() ?? 0,
      headshots: (json['headshots'] as num?)?.toInt() ?? 0,
      rounds: (json['rounds'] as num?)?.toInt() ?? 0,
      openingKills: (json['openingKills'] as num?)?.toInt() ?? 0,
      openingDeaths: (json['openingDeaths'] as num?)?.toInt() ?? 0,
      clutchesWon: (json['clutchesWon'] as num?)?.toInt() ?? 0,
      multiKills2k: (json['multiKills2k'] as num?)?.toInt() ?? 0,
      multiKills3k: (json['multiKills3k'] as num?)?.toInt() ?? 0,
      multiKills4k: (json['multiKills4k'] as num?)?.toInt() ?? 0,
      multiKills5k: (json['multiKills5k'] as num?)?.toInt() ?? 0,
      rankName: json['rankName'] as String?,
      tierColor: json['tierColor'] as String?,
      rankPoints: (json['rankPoints'] as num?)?.toInt(),
      rankPointsDelta: (json['rankPointsDelta'] as num?)?.toInt(),
      beyondUser: json['beyondUser'] is Map<String, dynamic>
          ? SiegeBeyondUser.fromJson(json['beyondUser'] as Map<String, dynamic>)
          : null,
    );
  }
}

class SiegeMatchRound {
  const SiegeMatchRound({
    required this.index,
    this.winnerTeam,
    this.endReasonSlug = '',
    this.endReasonName = '',
    this.scores = const <int>[],
    this.players = const <SiegeMatchRoundPlayer>[],
  });

  final int index;
  final int? winnerTeam;
  final String endReasonSlug;
  final String endReasonName;
  final List<int> scores;
  final List<SiegeMatchRoundPlayer> players;

  factory SiegeMatchRound.fromJson(Map<String, dynamic> json) {
    final rawScores = json['scores'];
    return SiegeMatchRound(
      index: (json['index'] as num?)?.toInt() ?? 0,
      winnerTeam: (json['winnerTeam'] as num?)?.toInt(),
      endReasonSlug: json['endReasonSlug'] as String? ?? '',
      endReasonName: json['endReasonName'] as String? ?? '',
      scores: rawScores is List
          ? rawScores.whereType<num>().map((n) => n.toInt()).toList()
          : const <int>[],
      players: _mapList(json['players'], SiegeMatchRoundPlayer.fromJson),
    );
  }
}

class SiegeMatchRoundPlayer {
  const SiegeMatchRoundPlayer({
    required this.profileId,
    required this.username,
    this.operatorSlug,
    this.operatorName,
    this.operatorSide,
    this.kills = 0,
    this.deaths = 0,
    this.assists = 0,
    this.headshots = 0,
    this.outcome = '',
    this.clutch = 0,
  });

  final String profileId;
  final String username;
  final String? operatorSlug;
  final String? operatorName;
  final String? operatorSide;
  final int kills;
  final int deaths;
  final int assists;
  final int headshots;
  final String outcome;
  final int clutch;

  factory SiegeMatchRoundPlayer.fromJson(Map<String, dynamic> json) {
    return SiegeMatchRoundPlayer(
      profileId: json['profileId']?.toString() ?? '',
      username: json['username'] as String? ?? 'Spieler',
      operatorSlug: json['operatorSlug'] as String?,
      operatorName: json['operatorName'] as String?,
      operatorSide: json['operatorSide'] as String?,
      kills: (json['kills'] as num?)?.toInt() ?? 0,
      deaths: (json['deaths'] as num?)?.toInt() ?? 0,
      assists: (json['assists'] as num?)?.toInt() ?? 0,
      headshots: (json['headshots'] as num?)?.toInt() ?? 0,
      outcome: json['outcome'] as String? ?? '',
      clutch: (json['clutch'] as num?)?.toInt() ?? 0,
    );
  }
}

List<T> _mapList<T>(dynamic raw, T Function(Map<String, dynamic>) builder) {
  if (raw is! List) return <T>[];
  return raw.whereType<Map<String, dynamic>>().map(builder).toList();
}
