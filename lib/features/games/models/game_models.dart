import 'dart:math' as math;

import 'siege_models.dart';

export 'siege_models.dart';

/// Ein mit dem Beyond-Konto verknüpfter Spiele-Account.
///
/// Die API speichert nur Profil-/Identitätsdaten; die Statistiken kommen aus
/// dem Cache über [GameStatsResponse].
class GameAccount {
  const GameAccount({
    required this.id,
    required this.userId,
    required this.game,
    required this.accountId,
    this.displayName,
    this.avatarUrl,
    this.lastSyncedAt,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String userId;
  final String game;
  final String accountId;
  final String? displayName;
  final String? avatarUrl;
  final String? lastSyncedAt;
  final String? createdAt;
  final String? updatedAt;

  factory GameAccount.fromJson(Map<String, dynamic> json) {
    return GameAccount(
      id: json['id'] as String,
      userId: json['userId'] as String,
      game: json['game'] as String,
      accountId: json['accountId'] as String,
      displayName: json['displayName'] as String?,
      avatarUrl: json['avatarUrl'] as String?,
      lastSyncedAt: json['lastSyncedAt'] as String?,
      createdAt: json['createdAt'] as String?,
      updatedAt: json['updatedAt'] as String?,
    );
  }
}

/// Statistik-Antwort für einen Beyond-Nutzer.
///
/// [stats] (Deadlock) bzw. [minecraft] ist `null`, solange noch keine Daten
/// vorliegen. Welches Feld gefüllt ist, entscheidet das Spiel.
class GameStatsResponse {
  const GameStatsResponse({
    required this.game,
    required this.userId,
    required this.accountId,
    this.stats,
    this.minecraft,
    this.siege,
    this.lastRefreshedAt,
    this.nextRefreshAt,
  });

  final String game;
  final String userId;
  final String accountId;

  /// Deadlock-Statistiken; nur gesetzt, wenn [game] `deadlock` ist.
  final DeadlockStats? stats;

  /// Minecraft-Statistiken; nur gesetzt, wenn [game] `minecraft` ist.
  final MinecraftStats? minecraft;

  /// Rainbow Six Siege Statistiken; nur gesetzt, wenn [game] `siege` ist.
  final SiegeStats? siege;

  final String? lastRefreshedAt;
  final String? nextRefreshAt;

  /// Ob für das Spiel Statistiken vorliegen (unabhängig vom Spieltyp).
  bool get hasStats => stats != null || minecraft != null || siege != null;

  factory GameStatsResponse.fromJson(Map<String, dynamic> json) {
    final game = json['game'] as String? ?? '';
    final rawStats = json['stats'];
    final statsMap = rawStats is Map<String, dynamic> ? rawStats : null;
    return GameStatsResponse(
      game: game,
      userId: json['userId'] as String? ?? '',
      accountId: json['accountId'] as String? ?? '',
      stats: game == 'deadlock' && statsMap != null
          ? DeadlockStats.fromJson(statsMap)
          : null,
      minecraft: game == 'minecraft' && statsMap != null
          ? MinecraftStats.fromJson(statsMap)
          : null,
      siege: game == 'siege' && statsMap != null
          ? SiegeStats.fromJson(statsMap)
          : null,
      lastRefreshedAt: json['lastRefreshedAt'] as String?,
      nextRefreshAt: json['nextRefreshAt'] as String?,
    );
  }
}

/// Normalisierte Deadlock-Statistiken aus dem API-Cache.
class DeadlockStats {
  const DeadlockStats({
    this.accountId,
    this.rank,
    this.heroStats = const <DeadlockHeroStat>[],
    this.matchHistory = const <DeadlockMatch>[],
    this.mmrHistory = const <DeadlockMmrEntry>[],
    this.syncedAt,
  });

  final String? accountId;
  final DeadlockRank? rank;
  final List<DeadlockHeroStat> heroStats;
  final List<DeadlockMatch> matchHistory;
  final List<DeadlockMmrEntry> mmrHistory;
  final String? syncedAt;

  factory DeadlockStats.fromJson(Map<String, dynamic> json) {
    final rawRank = json['rank'];
    final rawHeroes = json['heroStats'];
    final rawMatches = json['matchHistory'];
    final rawMmr = json['mmrHistory'];
    return DeadlockStats(
      accountId: json['accountId']?.toString(),
      rank: rawRank is Map<String, dynamic>
          ? DeadlockRank.fromJson(rawRank)
          : null,
      heroStats: rawHeroes is List
          ? rawHeroes
                .whereType<Map<String, dynamic>>()
                .map(DeadlockHeroStat.fromJson)
                .toList()
          : const <DeadlockHeroStat>[],
      matchHistory: rawMatches is List
          ? rawMatches
                .whereType<Map<String, dynamic>>()
                .map(DeadlockMatch.fromJson)
                .toList()
          : const <DeadlockMatch>[],
      mmrHistory: rawMmr is List
          ? rawMmr
                .whereType<Map<String, dynamic>>()
                .map(DeadlockMmrEntry.fromJson)
                .toList()
          : const <DeadlockMmrEntry>[],
      syncedAt: json['syncedAt'] as String?,
    );
  }
}

/// Einzelner Datenpunkt im MMR- und Rangverlauf eines Deadlock-Spielers.
class DeadlockMmrEntry {
  const DeadlockMmrEntry({
    this.matchId,
    this.startTime,
    this.playerScore,
    this.badge = 0,
    this.tier = 0,
    this.subrank = 0,
    this.name,
    this.iconUrl,
  });

  final String? matchId;
  final String? startTime;
  final double? playerScore;
  final int badge;
  final int tier;
  final int subrank;
  final String? name;
  final String? iconUrl;

  factory DeadlockMmrEntry.fromJson(Map<String, dynamic> json) {
    return DeadlockMmrEntry(
      matchId: json['matchId']?.toString(),
      startTime: json['startTime'] as String?,
      playerScore: (json['playerScore'] as num?)?.toDouble(),
      badge: (json['badge'] as num?)?.toInt() ?? 0,
      tier: (json['rank'] as num?)?.toInt() ?? 0,
      subrank: (json['subrank'] as num?)?.toInt() ?? 0,
      name: json['name'] as String?,
      iconUrl: json['iconUrl'] as String?,
    );
  }

  /// Linearer Rang-Index (z. B. Tier 1 Subrank 2 → 8) für Verlaufs-Charts.
  double get numericRank => tier <= 0 ? 0 : (tier - 1) * 6 + subrank.toDouble();

  String get label {
    final tierName = (name == null || name!.isEmpty)
        ? rankNameForTier(tier)
        : name!;
    if (tier <= 0) return tierName;
    final roman = romanNumeral(subrank);
    return roman == null ? tierName : '$tierName $roman';
  }
}

/// Rang eines Deadlock-Spielers (Tier + Subrank).
class DeadlockRank {
  const DeadlockRank({
    this.badge = 0,
    this.tier = 0,
    this.subrank = 0,
    this.name,
    this.iconUrl,
    this.lastMatchId,
    this.lastMatchStartAt,
  });

  final int badge;
  final int tier;
  final int subrank;
  final String? name;
  final String? iconUrl;
  final String? lastMatchId;
  final String? lastMatchStartAt;

  factory DeadlockRank.fromJson(Map<String, dynamic> json) {
    final lastMatch = json['lastMatch'];
    return DeadlockRank(
      badge: (json['badge'] as num?)?.toInt() ?? 0,
      tier: (json['rank'] as num?)?.toInt() ?? 0,
      subrank: (json['subrank'] as num?)?.toInt() ?? 0,
      name: json['name'] as String?,
      iconUrl: json['iconUrl'] as String?,
      lastMatchId: lastMatch is Map<String, dynamic>
          ? lastMatch['matchId']?.toString()
          : null,
      lastMatchStartAt: lastMatch is Map<String, dynamic>
          ? lastMatch['startTime'] as String?
          : null,
    );
  }

  /// Anzeigename inkl. Subrank, z. B. „Ascendant III“.
  String get label {
    final tierName = (name == null || name!.isEmpty)
        ? rankNameForTier(tier)
        : name!;
    if (tier <= 0) return tierName;
    final roman = romanNumeral(subrank);
    return roman == null ? tierName : '$tierName $roman';
  }
}

/// Fallback-Namen der Deadlock-Rang-Tiers, falls die API keine Asset-Namen
/// liefert (z. B. wenn der Asset-Abruf beim Cron fehlschlug).
const List<String> deadlockRankTiers = <String>[
  'Obscurus',
  'Initiate',
  'Seeker',
  'Acolyte',
  'Sentinel',
  'Mystic',
  'Ritualist',
  'Emissary',
  'Oracle',
  'Phantom',
  'Ascendant',
  'Eternus',
];

/// Liefert den Rangnamen für ein Tier (0 = unkalibriert).
String rankNameForTier(int tier) {
  if (tier < 0 || tier >= deadlockRankTiers.length) return 'Rang $tier';
  return deadlockRankTiers[tier];
}

/// Römische Ziffer für Subränge 1–6, sonst `null`.
String? romanNumeral(int value) => switch (value) {
  1 => 'I',
  2 => 'II',
  3 => 'III',
  4 => 'IV',
  5 => 'V',
  6 => 'VI',
  _ => null,
};

/// Helden-Statistik eines Accounts.
class DeadlockHeroStat {
  const DeadlockHeroStat({
    required this.heroId,
    this.heroName,
    this.heroIconUrl,
    this.heroCardUrl,
    this.heroRole,
    this.heroTags = const <String>[],
    this.matchesPlayed = 0,
    this.wins = 0,
    this.losses = 0,
    this.winRate = 0,
    this.lastPlayed,
    this.timePlayedSeconds = 0,
    this.endingLevel,
    this.kills = 0,
    this.deaths = 0,
    this.assists = 0,
    this.killsPerMin,
    this.deathsPerMin,
    this.assistsPerMin,
    this.networthPerMin,
    this.lastHitsPerMin,
    this.deniesPerMin,
    this.damagePerMin,
    this.damageTakenPerMin,
    this.accuracy,
  });

  final int heroId;
  final String? heroName;
  final String? heroIconUrl;
  final String? heroCardUrl;
  final String? heroRole;
  final List<String> heroTags;
  final int matchesPlayed;
  final int wins;
  final int losses;
  final double winRate;
  final String? lastPlayed;
  final int timePlayedSeconds;
  final double? endingLevel;
  final int kills;
  final int deaths;
  final int assists;
  final double? killsPerMin;
  final double? deathsPerMin;
  final double? assistsPerMin;
  final double? networthPerMin;
  final double? lastHitsPerMin;
  final double? deniesPerMin;
  final double? damagePerMin;
  final double? damageTakenPerMin;
  final double? accuracy;

  factory DeadlockHeroStat.fromJson(Map<String, dynamic> json) {
    final rawTags = json['heroTags'];
    return DeadlockHeroStat(
      heroId: (json['heroId'] as num?)?.toInt() ?? 0,
      heroName: json['heroName'] as String?,
      heroIconUrl: json['heroIconUrl'] as String?,
      heroCardUrl: json['heroCardUrl'] as String?,
      heroRole: json['heroRole'] as String?,
      heroTags: rawTags is List
          ? rawTags.whereType<String>().where((t) => t.isNotEmpty).toList()
          : const <String>[],
      matchesPlayed: (json['matchesPlayed'] as num?)?.toInt() ?? 0,
      wins: (json['wins'] as num?)?.toInt() ?? 0,
      losses: (json['losses'] as num?)?.toInt() ?? 0,
      winRate: (json['winRate'] as num?)?.toDouble() ?? 0,
      lastPlayed: json['lastPlayed'] as String?,
      timePlayedSeconds: (json['timePlayedSeconds'] as num?)?.toInt() ?? 0,
      endingLevel: (json['endingLevel'] as num?)?.toDouble(),
      kills: (json['kills'] as num?)?.toInt() ?? 0,
      deaths: (json['deaths'] as num?)?.toInt() ?? 0,
      assists: (json['assists'] as num?)?.toInt() ?? 0,
      killsPerMin: (json['killsPerMin'] as num?)?.toDouble(),
      deathsPerMin: (json['deathsPerMin'] as num?)?.toDouble(),
      assistsPerMin: (json['assistsPerMin'] as num?)?.toDouble(),
      networthPerMin: (json['networthPerMin'] as num?)?.toDouble(),
      lastHitsPerMin: (json['lastHitsPerMin'] as num?)?.toDouble(),
      deniesPerMin: (json['deniesPerMin'] as num?)?.toDouble(),
      damagePerMin: (json['damagePerMin'] as num?)?.toDouble(),
      damageTakenPerMin: (json['damageTakenPerMin'] as num?)?.toDouble(),
      accuracy: (json['accuracy'] as num?)?.toDouble(),
    );
  }

  String get displayName =>
      (heroName == null || heroName!.isEmpty) ? 'Held #$heroId' : heroName!;

  double get kda => (kills + assists) / math.max(1, deaths);

  double get minutes => timePlayedSeconds / 60;
}

/// Ergebnis eines Matches aus Sicht des Spielers.
enum MatchOutcome { win, loss, penalized, notScored, unknown }

/// Ein Match aus der Match-History (max. 20, neueste zuerst).
class DeadlockMatch {
  const DeadlockMatch({
    this.matchId,
    required this.heroId,
    this.heroName,
    this.heroIconUrl,
    this.heroLevel = 0,
    this.startTime,
    this.gameMode = 0,
    this.matchMode = 0,
    this.playerTeam = 0,
    this.kills = 0,
    this.deaths = 0,
    this.assists = 0,
    this.netWorth = 0,
    this.lastHits = 0,
    this.denies = 0,
    this.matchDurationSeconds = 0,
    this.matchResult = 0,
    this.playerMatchOutcome = 0,
    this.abandonedTimeSeconds = 0,
  });

  final String? matchId;
  final int heroId;
  final String? heroName;
  final String? heroIconUrl;
  final int heroLevel;
  final String? startTime;
  final int gameMode;
  final int matchMode;
  final int playerTeam;
  final int kills;
  final int deaths;
  final int assists;
  final int netWorth;
  final int lastHits;
  final int denies;
  final int matchDurationSeconds;
  final int matchResult;
  final int playerMatchOutcome;
  final int abandonedTimeSeconds;

  factory DeadlockMatch.fromJson(Map<String, dynamic> json) {
    return DeadlockMatch(
      matchId: json['matchId']?.toString(),
      heroId: (json['heroId'] as num?)?.toInt() ?? 0,
      heroName: json['heroName'] as String?,
      heroIconUrl: json['heroIconUrl'] as String?,
      heroLevel: (json['heroLevel'] as num?)?.toInt() ?? 0,
      startTime: json['startTime'] as String?,
      gameMode: (json['gameMode'] as num?)?.toInt() ?? 0,
      matchMode: (json['matchMode'] as num?)?.toInt() ?? 0,
      playerTeam: (json['playerTeam'] as num?)?.toInt() ?? 0,
      kills: (json['kills'] as num?)?.toInt() ?? 0,
      deaths: (json['deaths'] as num?)?.toInt() ?? 0,
      assists: (json['assists'] as num?)?.toInt() ?? 0,
      netWorth: (json['netWorth'] as num?)?.toInt() ?? 0,
      lastHits: (json['lastHits'] as num?)?.toInt() ?? 0,
      denies: (json['denies'] as num?)?.toInt() ?? 0,
      matchDurationSeconds:
          (json['matchDurationSeconds'] as num?)?.toInt() ?? 0,
      matchResult: (json['matchResult'] as num?)?.toInt() ?? 0,
      playerMatchOutcome: (json['playerMatchOutcome'] as num?)?.toInt() ?? 0,
      abandonedTimeSeconds:
          (json['abandonedTimeSeconds'] as num?)?.toInt() ?? 0,
    );
  }

  MatchOutcome get outcome {
    switch (playerMatchOutcome) {
      case 1:
        return MatchOutcome.win;
      case 2:
        return MatchOutcome.loss;
      case 3:
      case 4:
        return MatchOutcome.penalized;
      case 5:
        return MatchOutcome.notScored;
    }
    // Ältere Einträge ohne Outcome: Sieger-Team steht in matchResult.
    if (matchResult == 0 || matchResult == 1) {
      return matchResult == playerTeam ? MatchOutcome.win : MatchOutcome.loss;
    }
    return MatchOutcome.unknown;
  }

  String get displayName =>
      (heroName == null || heroName!.isEmpty) ? 'Held #$heroId' : heroName!;

  double get kda => (kills + assists) / math.max(1, deaths);

  double get netWorthPerMin {
    if (matchDurationSeconds <= 0) return 0;
    return netWorth / (matchDurationSeconds / 60);
  }

  double get lastHitsPerMin {
    if (matchDurationSeconds <= 0) return 0;
    return lastHits / (matchDurationSeconds / 60);
  }

  double get deniesPerMin {
    if (matchDurationSeconds <= 0) return 0;
    return denies / (matchDurationSeconds / 60);
  }

  String? get gameModeLabel => switch (gameMode) {
    1 => 'Normal',
    4 => 'Street Brawl',
    _ => null,
  };
}

/// Gekauftes Shop-Item eines Spielers in den Match-Details.
class DeadlockMatchItem {
  const DeadlockMatchItem({
    required this.itemId,
    this.name,
    this.iconUrl,
    this.slotType,
    this.tier,
    this.cost,
    this.purchasedAtSeconds = 0,
    this.soldAtSeconds,
    this.sold = false,
  });

  final int itemId;
  final String? name;
  final String? iconUrl;
  final String? slotType;
  final int? tier;
  final int? cost;
  final int purchasedAtSeconds;
  final int? soldAtSeconds;
  final bool sold;

  factory DeadlockMatchItem.fromJson(Map<String, dynamic> json) {
    return DeadlockMatchItem(
      itemId: (json['itemId'] as num?)?.toInt() ?? 0,
      name: json['name'] as String?,
      iconUrl: json['iconUrl'] as String?,
      slotType: json['slotType'] as String?,
      tier: (json['tier'] as num?)?.toInt(),
      cost: (json['cost'] as num?)?.toInt(),
      purchasedAtSeconds: (json['purchasedAtSeconds'] as num?)?.toInt() ?? 0,
      soldAtSeconds: (json['soldAtSeconds'] as num?)?.toInt(),
      sold: json['sold'] == true,
    );
  }

  String get displayName =>
      (name == null || name!.isEmpty) ? 'Item #$itemId' : name!;
}

/// Einzelner Teilnehmer im Scoreboard eines Deadlock-Matches.
class DeadlockMatchPlayer {
  const DeadlockMatchPlayer({
    required this.accountId,
    this.beyondUserId,
    this.beyondDisplayName,
    this.beyondAvatarUrl,
    this.team = 0,
    required this.heroId,
    this.heroName,
    this.heroIconUrl,
    this.heroLevel = 0,
    this.kills = 0,
    this.deaths = 0,
    this.assists = 0,
    this.netWorth = 0,
    this.lastHits = 0,
    this.denies = 0,
    this.playerDamage = 0,
    this.objDamage = 0,
    this.healing = 0,
    this.damageTaken = 0,
    this.shotsHit = 0,
    this.shotsMissed = 0,
    this.assignedLane,
    this.abandonedTimeSeconds = 0,
    this.items = const <DeadlockMatchItem>[],
  });

  final String accountId;
  final String? beyondUserId;
  final String? beyondDisplayName;
  final String? beyondAvatarUrl;
  final int team;
  final int heroId;
  final String? heroName;
  final String? heroIconUrl;
  final int heroLevel;
  final int kills;
  final int deaths;
  final int assists;
  final int netWorth;
  final int lastHits;
  final int denies;
  final int playerDamage;
  final int objDamage;
  final int healing;
  final int damageTaken;
  final int shotsHit;
  final int shotsMissed;
  final int? assignedLane;
  final int abandonedTimeSeconds;
  final List<DeadlockMatchItem> items;

  factory DeadlockMatchPlayer.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    return DeadlockMatchPlayer(
      accountId: json['accountId']?.toString() ?? '',
      beyondUserId: json['beyondUserId'] as String?,
      beyondDisplayName: json['beyondDisplayName'] as String?,
      beyondAvatarUrl: json['beyondAvatarUrl'] as String?,
      team: (json['team'] as num?)?.toInt() ?? 0,
      heroId: (json['heroId'] as num?)?.toInt() ?? 0,
      heroName: json['heroName'] as String?,
      heroIconUrl: json['heroIconUrl'] as String?,
      heroLevel: (json['heroLevel'] as num?)?.toInt() ?? 0,
      kills: (json['kills'] as num?)?.toInt() ?? 0,
      deaths: (json['deaths'] as num?)?.toInt() ?? 0,
      assists: (json['assists'] as num?)?.toInt() ?? 0,
      netWorth: (json['netWorth'] as num?)?.toInt() ?? 0,
      lastHits: (json['lastHits'] as num?)?.toInt() ?? 0,
      denies: (json['denies'] as num?)?.toInt() ?? 0,
      playerDamage: (json['playerDamage'] as num?)?.toInt() ?? 0,
      objDamage: (json['objDamage'] as num?)?.toInt() ?? 0,
      healing: (json['healing'] as num?)?.toInt() ?? 0,
      damageTaken: (json['damageTaken'] as num?)?.toInt() ?? 0,
      shotsHit: (json['shotsHit'] as num?)?.toInt() ?? 0,
      shotsMissed: (json['shotsMissed'] as num?)?.toInt() ?? 0,
      assignedLane: (json['assignedLane'] as num?)?.toInt(),
      abandonedTimeSeconds:
          (json['abandonedTimeSeconds'] as num?)?.toInt() ?? 0,
      items: rawItems is List
          ? rawItems
                .whereType<Map<String, dynamic>>()
                .map(DeadlockMatchItem.fromJson)
                .toList()
          : const <DeadlockMatchItem>[],
    );
  }

  bool get isBeyondPlayer => beyondUserId != null && beyondUserId!.isNotEmpty;

  String get displayHeroName =>
      (heroName == null || heroName!.isEmpty) ? 'Held #$heroId' : heroName!;

  String get displayPlayerName =>
      (beyondDisplayName != null && beyondDisplayName!.isNotEmpty)
      ? beyondDisplayName!
      : displayHeroName;

  double get kda => (kills + assists) / math.max(1, deaths);

  double? get accuracy {
    final total = shotsHit + shotsMissed;
    if (total <= 0) return null;
    return shotsHit / total;
  }

  /// End-Inventar ohne verkaufte Items.
  List<DeadlockMatchItem> get activeItems =>
      items.where((item) => !item.sold).toList(growable: false);
}

/// Aggregierte Team-Kennzahlen eines Deadlock-Matches.
class DeadlockMatchTeam {
  const DeadlockMatchTeam({
    required this.team,
    this.kills = 0,
    this.deaths = 0,
    this.assists = 0,
    this.netWorth = 0,
    this.playerDamage = 0,
    this.objDamage = 0,
    this.averageBadge,
    this.averageRank,
    this.averageSubrank,
    this.averageRankName,
    this.averageRankIconUrl,
  });

  final int team;
  final int kills;
  final int deaths;
  final int assists;
  final int netWorth;
  final int playerDamage;
  final int objDamage;
  final int? averageBadge;
  final int? averageRank;
  final int? averageSubrank;
  final String? averageRankName;
  final String? averageRankIconUrl;

  factory DeadlockMatchTeam.fromJson(Map<String, dynamic> json) {
    return DeadlockMatchTeam(
      team: (json['team'] as num?)?.toInt() ?? 0,
      kills: (json['kills'] as num?)?.toInt() ?? 0,
      deaths: (json['deaths'] as num?)?.toInt() ?? 0,
      assists: (json['assists'] as num?)?.toInt() ?? 0,
      netWorth: (json['netWorth'] as num?)?.toInt() ?? 0,
      playerDamage: (json['playerDamage'] as num?)?.toInt() ?? 0,
      objDamage: (json['objDamage'] as num?)?.toInt() ?? 0,
      averageBadge: (json['averageBadge'] as num?)?.toInt(),
      averageRank: (json['averageRank'] as num?)?.toInt(),
      averageSubrank: (json['averageSubrank'] as num?)?.toInt(),
      averageRankName: json['averageRankName'] as String?,
      averageRankIconUrl: json['averageRankIconUrl'] as String?,
    );
  }

  String get name => team == 0 ? 'Amber Hand' : 'Sapphire Flame';

  String? get averageRankLabel {
    final tier = averageRank;
    if (tier == null || tier <= 0) return null;
    final tierName = (averageRankName == null || averageRankName!.isEmpty)
        ? rankNameForTier(tier)
        : averageRankName!;
    final roman = averageSubrank != null ? romanNumeral(averageSubrank!) : null;
    return roman == null ? tierName : '$tierName $roman';
  }
}

/// Detaillierte Match-Metadaten inklusive 12-Spieler-Scoreboard und Items.
class DeadlockMatchDetail {
  const DeadlockMatchDetail({
    required this.matchId,
    this.startTime,
    this.durationSeconds = 0,
    this.gameMode = 0,
    this.matchMode = 0,
    this.winningTeam,
    this.teams = const <DeadlockMatchTeam>[],
    this.players = const <DeadlockMatchPlayer>[],
  });

  final String matchId;
  final String? startTime;
  final int durationSeconds;
  final int gameMode;
  final int matchMode;
  final int? winningTeam;
  final List<DeadlockMatchTeam> teams;
  final List<DeadlockMatchPlayer> players;

  factory DeadlockMatchDetail.fromJson(Map<String, dynamic> json) {
    final rawTeams = json['teams'];
    final rawPlayers = json['players'];
    return DeadlockMatchDetail(
      matchId: json['matchId']?.toString() ?? '',
      startTime: json['startTime'] as String?,
      durationSeconds: (json['durationSeconds'] as num?)?.toInt() ?? 0,
      gameMode: (json['gameMode'] as num?)?.toInt() ?? 0,
      matchMode: (json['matchMode'] as num?)?.toInt() ?? 0,
      winningTeam: (json['winningTeam'] as num?)?.toInt(),
      teams: rawTeams is List
          ? rawTeams
                .whereType<Map<String, dynamic>>()
                .map(DeadlockMatchTeam.fromJson)
                .toList()
          : const <DeadlockMatchTeam>[],
      players: rawPlayers is List
          ? rawPlayers
                .whereType<Map<String, dynamic>>()
                .map(DeadlockMatchPlayer.fromJson)
                .toList()
          : const <DeadlockMatchPlayer>[],
    );
  }

  String? get gameModeLabel => switch (gameMode) {
    1 => 'Normal',
    4 => 'Street Brawl',
    _ => null,
  };

  DeadlockMatchTeam? teamFor(int team) {
    for (final entry in teams) {
      if (entry.team == team) return entry;
    }
    return null;
  }

  List<DeadlockMatchPlayer> playersForTeam(int team) {
    final result = players.where((p) => p.team == team).toList()
      ..sort((a, b) => b.netWorth.compareTo(a.netWorth));
    return result;
  }
}

/// Aggregierte Kennzahlen eines Accounts, aus den Helden-Statistiken berechnet.
class GameSummary {
  const GameSummary({
    required this.matches,
    required this.wins,
    required this.losses,
    required this.winRate,
    required this.kda,
    required this.netWorthPerMin,
    required this.damagePerMin,
    required this.accuracy,
    required this.heroes,
    required this.recentMatches,
    this.totalKills = 0,
    this.totalDeaths = 0,
    this.totalAssists = 0,
    this.totalTimePlayedSeconds = 0,
    this.killsPerMin = 0,
    this.deathsPerMin = 0,
    this.assistsPerMin = 0,
    this.damageTakenPerMin = 0,
    this.lastHitsPerMin = 0,
    this.deniesPerMin = 0,
  });

  final int matches;
  final int wins;
  final int losses;
  final double winRate;
  final double kda;
  final double netWorthPerMin;
  final double damagePerMin;
  final double accuracy;
  final List<DeadlockHeroStat> heroes;
  final List<DeadlockMatch> recentMatches;
  final int totalKills;
  final int totalDeaths;
  final int totalAssists;
  final int totalTimePlayedSeconds;
  final double killsPerMin;
  final double deathsPerMin;
  final double assistsPerMin;
  final double damageTakenPerMin;
  final double lastHitsPerMin;
  final double deniesPerMin;

  static const GameSummary empty = GameSummary(
    matches: 0,
    wins: 0,
    losses: 0,
    winRate: 0,
    kda: 0,
    netWorthPerMin: 0,
    damagePerMin: 0,
    accuracy: 0,
    heroes: <DeadlockHeroStat>[],
    recentMatches: <DeadlockMatch>[],
  );

  factory GameSummary.fromStats(DeadlockStats stats) {
    var matches = 0;
    var wins = 0;
    var losses = 0;
    var kills = 0;
    var deaths = 0;
    var assists = 0;
    var totalSeconds = 0;
    var minutes = 0.0;
    final weightedMinutes = <String, double>{};

    for (final hero in stats.heroStats) {
      matches += hero.matchesPlayed;
      wins += hero.wins;
      losses += hero.losses;
      kills += hero.kills;
      deaths += hero.deaths;
      assists += hero.assists;
      totalSeconds += hero.timePlayedSeconds;
      minutes += hero.minutes;
      _addWeight(weightedMinutes, 'kills', hero.killsPerMin, hero.minutes);
      _addWeight(weightedMinutes, 'deaths', hero.deathsPerMin, hero.minutes);
      _addWeight(weightedMinutes, 'assists', hero.assistsPerMin, hero.minutes);
      _addWeight(
        weightedMinutes,
        'netWorth',
        hero.networthPerMin,
        hero.minutes,
      );
      _addWeight(weightedMinutes, 'damage', hero.damagePerMin, hero.minutes);
      _addWeight(
        weightedMinutes,
        'damageTaken',
        hero.damageTakenPerMin,
        hero.minutes,
      );
      _addWeight(
        weightedMinutes,
        'lastHits',
        hero.lastHitsPerMin,
        hero.minutes,
      );
      _addWeight(weightedMinutes, 'denies', hero.deniesPerMin, hero.minutes);
      _addWeight(weightedMinutes, 'accuracy', hero.accuracy, hero.minutes);
    }

    final heroes =
        stats.heroStats.where((hero) => hero.matchesPlayed > 0).toList()
          ..sort(_compareHeroesByTime);

    return GameSummary(
      matches: matches,
      wins: wins,
      losses: losses,
      winRate: matches > 0 ? wins / matches : 0,
      kda: (kills + assists) / math.max(1, deaths),
      netWorthPerMin: _average(weightedMinutes, 'netWorth', minutes),
      damagePerMin: _average(weightedMinutes, 'damage', minutes),
      accuracy: _average(weightedMinutes, 'accuracy', minutes),
      heroes: heroes,
      recentMatches: stats.matchHistory,
      totalKills: kills,
      totalDeaths: deaths,
      totalAssists: assists,
      totalTimePlayedSeconds: totalSeconds,
      killsPerMin: _average(weightedMinutes, 'kills', minutes),
      deathsPerMin: _average(weightedMinutes, 'deaths', minutes),
      assistsPerMin: _average(weightedMinutes, 'assists', minutes),
      damageTakenPerMin: _average(weightedMinutes, 'damageTaken', minutes),
      lastHitsPerMin: _average(weightedMinutes, 'lastHits', minutes),
      deniesPerMin: _average(weightedMinutes, 'denies', minutes),
    );
  }

  /// Aktuelle Serie über die letzten gewerteten Matches: positiv = Siege,
  /// negativ = Niederlagen, 0 = keine Serie.
  int get currentStreak {
    var streak = 0;
    MatchOutcome? first;
    for (final match in recentMatches) {
      final outcome = match.outcome;
      if (outcome != MatchOutcome.win && outcome != MatchOutcome.loss) {
        continue;
      }
      first ??= outcome;
      if (outcome != first) break;
      streak++;
    }
    if (first == MatchOutcome.loss) return -streak;
    return streak;
  }

  int get recentWins => recentMatches
      .take(20)
      .where((match) => match.outcome == MatchOutcome.win)
      .length;

  int get recentLosses => recentMatches
      .take(20)
      .where((match) => match.outcome == MatchOutcome.loss)
      .length;

  DeadlockHeroStat? get topHero => heroes.isEmpty ? null : heroes.first;

  /// Meistgespielte Helden zuerst; bei Gleichstand entscheiden die Matches.
  static int _compareHeroesByTime(DeadlockHeroStat a, DeadlockHeroStat b) {
    final byTime = b.timePlayedSeconds.compareTo(a.timePlayedSeconds);
    if (byTime != 0) return byTime;
    return b.matchesPlayed.compareTo(a.matchesPlayed);
  }

  static void _addWeight(
    Map<String, double> weights,
    String key,
    double? value,
    double weight,
  ) {
    if (value == null || weight <= 0) return;
    weights['$key.sum'] = (weights['$key.sum'] ?? 0) + value * weight;
    weights['$key.weight'] = (weights['$key.weight'] ?? 0) + weight;
  }

  static double _average(
    Map<String, double> weights,
    String key,
    double fallbackWeight,
  ) {
    final weight = weights['$key.weight'] ?? fallbackWeight;
    if (weight <= 0) return 0;
    return (weights['$key.sum'] ?? 0) / weight;
  }
}

/// Profilinformationen des Minecraft-Spielers aus dem Ingest.
class MinecraftPlayerInfo {
  const MinecraftPlayerInfo({required this.uuid, this.name});

  final String uuid;
  final String? name;

  factory MinecraftPlayerInfo.fromJson(Map<String, dynamic> json) {
    return MinecraftPlayerInfo(
      uuid: json['uuid'] as String? ?? '',
      name: json['name'] as String?,
    );
  }
}

/// Aktueller Statistikstand eines Minecraft-Spielers für eine Quelle
/// (Server + Welt).
class MinecraftStatsSource {
  const MinecraftStatsSource({
    required this.serverId,
    required this.world,
    this.address,
    this.collectedAt,
    this.stats = const <String, Map<String, int>>{},
  });

  final String serverId;
  final String world;

  /// Öffentliche Serveradresse (`host[:port]`) für den Live-Status, sofern der
  /// Betreiber sie in der API konfiguriert hat.
  final String? address;
  final String? collectedAt;

  /// `{ "minecraft:custom": { "minecraft:play_time": 14288 } }`
  final Map<String, Map<String, int>> stats;

  factory MinecraftStatsSource.fromJson(Map<String, dynamic> json) {
    return MinecraftStatsSource(
      serverId: json['serverId'] as String? ?? '',
      world: json['world'] as String? ?? '',
      address: json['address'] as String?,
      collectedAt: json['collectedAt'] as String?,
      stats: parseMinecraftStats(json['stats']),
    );
  }

  /// Wert eines Zählers in dieser Quelle.
  int value(String category, String stat) => stats[category]?[stat] ?? 0;

  /// Summe aller Zähler einer Kategorie in dieser Quelle.
  int total(String category) {
    final values = stats[category];
    if (values == null) return 0;
    return values.values.fold(0, (sum, value) => sum + value);
  }

  /// Summe aller Distanz-Zähler (`*_one_cm`) in dieser Quelle.
  int get distanceCm {
    var total = 0;
    for (final category in stats.values) {
      for (final entry in category.entries) {
        if (entry.key.endsWith('_one_cm')) total += entry.value;
      }
    }
    return total;
  }
}

/// Parst `{ "kategorie:name": { "statistik:name": integer } }`.
///
/// Vanilla- und Mod-Zähler sind nicht fest verdrahtet; ungültige Werte werden
/// als `0` gelesen, damit ein einzelner kaputter Zähler die Ansicht nicht
/// unbrauchbar macht.
Map<String, Map<String, int>> parseMinecraftStats(dynamic raw) {
  if (raw is! Map<String, dynamic>) {
    return const <String, Map<String, int>>{};
  }
  final result = <String, Map<String, int>>{};
  for (final category in raw.entries) {
    final values = category.value;
    if (values is! Map<String, dynamic>) continue;
    result[category.key] = <String, int>{
      for (final entry in values.entries)
        entry.key: (entry.value as num?)?.toInt() ?? 0,
    };
  }
  return result;
}

/// Normalisierte Minecraft-Statistiken aus der API.
///
/// Die API liefert den aktuellen Stand je Server/Welt. Die Getter dieses
/// Modells aggregieren über alle Quellen, damit die Übersicht eine
/// Gesamtsicht zeigen kann.
class MinecraftStats {
  const MinecraftStats({
    this.accountId,
    this.player,
    this.sources = const <MinecraftStatsSource>[],
    this.syncedAt,
  });

  final String? accountId;
  final MinecraftPlayerInfo? player;
  final List<MinecraftStatsSource> sources;
  final String? syncedAt;

  factory MinecraftStats.fromJson(Map<String, dynamic> json) {
    final rawPlayer = json['player'];
    final rawSources = json['sources'];
    return MinecraftStats(
      accountId: json['accountId']?.toString(),
      player: rawPlayer is Map<String, dynamic>
          ? MinecraftPlayerInfo.fromJson(rawPlayer)
          : null,
      sources: rawSources is List
          ? rawSources
                .whereType<Map<String, dynamic>>()
                .map(MinecraftStatsSource.fromJson)
                .toList()
          : const <MinecraftStatsSource>[],
      syncedAt: json['syncedAt'] as String?,
    );
  }

  String? get playerName {
    final name = player?.name?.trim();
    return name == null || name.isEmpty ? null : name;
  }

  /// Alle Server, auf denen der Spieler getrackt wird (unique, sortiert).
  List<String> get serverIds {
    final ids = <String>{for (final source in sources) source.serverId};
    return ids.toList()..sort();
  }

  /// Alle Welten eines Servers (unique, sortiert).
  List<String> worldsForServer(String serverId) {
    final worlds = <String>{
      for (final source in sources)
        if (source.serverId == serverId && source.world.isNotEmpty)
          source.world,
    };
    return worlds.toList()..sort();
  }

  /// Kopie, die nur die Quellen des Servers (und optional einer Welt) enthält.
  ///
  /// Alle übrigen Getter aggregieren über [sources] und liefern damit
  /// automatisch die gefilterte Sicht.
  MinecraftStats forServer(String? serverId, {String? world}) {
    if (serverId == null && world == null) return this;
    final filtered = sources
        .where(
          (source) =>
              (serverId == null || source.serverId == serverId) &&
              (world == null || source.world == world),
        )
        .toList(growable: false);
    if (filtered.length == sources.length) return this;
    return MinecraftStats(
      accountId: accountId,
      player: player,
      sources: filtered,
      syncedAt: syncedAt,
    );
  }

  /// Wert eines Zählers, über alle Quellen summiert.
  int value(String category, String stat) {
    var total = 0;
    for (final source in sources) {
      total += source.value(category, stat);
    }
    return total;
  }

  /// Summe aller Zähler einer Kategorie, über alle Quellen summiert.
  int total(String category) {
    var total = 0;
    for (final source in sources) {
      total += source.total(category);
    }
    return total;
  }

  int get playTimeTicks => value('minecraft:custom', 'minecraft:play_time');
  int get deaths => value('minecraft:custom', 'minecraft:deaths');
  int get mobKills => value('minecraft:custom', 'minecraft:mob_kills');
  int get playerKills => value('minecraft:custom', 'minecraft:player_kills');
  int get jumps => value('minecraft:custom', 'minecraft:jump');
  int get blocksMined => total('minecraft:mined');
  int get itemsUsed => total('minecraft:used');
  int get itemsCrafted => total('minecraft:crafted');

  /// Summe aller Distanz-Zähler (`*_one_cm`) über alle Quellen.
  int get distanceCm {
    var total = 0;
    for (final source in sources) {
      total += source.distanceCm;
    }
    return total;
  }

  /// Aggregierte Zähler einer Kategorie, absteigend nach Wert.
  List<MinecraftStatEntry> entriesForCategory(String category) {
    final aggregated = <String, int>{};
    for (final source in sources) {
      final values = source.stats[category];
      if (values == null) continue;
      for (final entry in values.entries) {
        aggregated[entry.key] = (aggregated[entry.key] ?? 0) + entry.value;
      }
    }
    final entries =
        <MinecraftStatEntry>[
          for (final entry in aggregated.entries)
            MinecraftStatEntry(
              category: category,
              stat: entry.key,
              value: entry.value,
            ),
        ]..sort((a, b) {
          final byValue = b.value.compareTo(a.value);
          return byValue != 0 ? byValue : a.stat.compareTo(b.stat);
        });
    return entries;
  }

  /// Die größten Zähler einer Kategorie, absteigend nach Wert.
  List<MinecraftStatEntry> top(String category, {int limit = 5}) {
    return entriesForCategory(category).take(limit).toList();
  }

  /// Alle Zähler über alle Quellen aggregiert, nach Kategorie und Name sortiert.
  List<MinecraftStatEntry> get allEntries {
    final aggregated = <String, MinecraftStatEntry>{};
    for (final source in sources) {
      for (final category in source.stats.entries) {
        for (final stat in category.value.entries) {
          final key = '${category.key}\u0000${stat.key}';
          final existing = aggregated[key];
          aggregated[key] = MinecraftStatEntry(
            category: category.key,
            stat: stat.key,
            value: (existing?.value ?? 0) + stat.value,
          );
        }
      }
    }
    final entries = aggregated.values.toList()
      ..sort((a, b) {
        final byCategory = a.category.compareTo(b.category);
        return byCategory != 0 ? byCategory : a.stat.compareTo(b.stat);
      });
    return entries;
  }
}

/// Ein einzelner Minecraft-Zähler.
class MinecraftStatEntry {
  const MinecraftStatEntry({
    required this.category,
    required this.stat,
    required this.value,
  });

  final String category;
  final String stat;
  final int value;
}

/// Beyond-Nutzer mit verknüpftem Spiele-Account (für Picker/Vergleich).
class GamePlayer {
  const GamePlayer({
    required this.userId,
    required this.displayName,
    this.imageUrl,
    this.stats,
  });

  final String userId;
  final String displayName;
  final String? imageUrl;
  final GameStatsResponse? stats;

  DeadlockRank? get rank => stats?.stats?.rank;

  MinecraftStats? get minecraft => stats?.minecraft;

  SiegeStats? get siege => stats?.siege;

  GameSummary get summary => stats?.stats == null
      ? GameSummary.empty
      : GameSummary.fromStats(stats!.stats!);
}
