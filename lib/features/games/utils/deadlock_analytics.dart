import 'dart:math' as math;

import '../../../core/utils/date_utils.dart';
import '../models/game_models.dart';

/// Filter für den Deadlock-Spielmodus.
enum DeadlockModeFilter {
  all('alle', 'Alle Modi', null),
  normal('normal', 'Normal', 1),
  streetBrawl('street_brawl', 'Street Brawl', 4);

  const DeadlockModeFilter(this.slug, this.label, this.gameMode);

  final String slug;
  final String label;
  final int? gameMode;

  static DeadlockModeFilter fromSlug(String? raw) {
    final normalized = raw?.trim().toLowerCase();
    for (final filter in DeadlockModeFilter.values) {
      if (filter.slug == normalized) return filter;
    }
    return DeadlockModeFilter.all;
  }

  bool matches(DeadlockMatch match) {
    if (gameMode == null) return true;
    return match.gameMode == gameMode;
  }
}

/// Filtert eine Match-Liste nach Spielmodus.
List<DeadlockMatch> filterDeadlockMatches(
  List<DeadlockMatch> matches,
  DeadlockModeFilter mode,
) {
  if (mode == DeadlockModeFilter.all) return matches;
  return matches.where(mode.matches).toList(growable: false);
}

/// Tages-Bucket für Aktivitäts-Heatmap, Balken- und Liniendiagramme.
class DeadlockActivityDay {
  const DeadlockActivityDay({
    required this.date,
    required this.matches,
    required this.wins,
    required this.losses,
    required this.durationSeconds,
  });

  final DateTime date;
  final int matches;
  final int wins;
  final int losses;
  final int durationSeconds;

  double get winRate => matches > 0 ? wins / matches : 0;
}

/// Aggregierte Aktivitätsdaten über einen Zeitraum (z. B. 30/90/180 Tage).
class DeadlockActivitySummary {
  const DeadlockActivitySummary({
    required this.startDate,
    required this.endDate,
    required this.days,
    required this.totalMatches,
    required this.wins,
    required this.losses,
    required this.totalDurationSeconds,
    required this.activeDays,
    required this.currentStreakDays,
    required this.longestStreakDays,
  });

  final DateTime startDate;
  final DateTime endDate;
  final List<DeadlockActivityDay> days;
  final int totalMatches;
  final int wins;
  final int losses;
  final int totalDurationSeconds;
  final int activeDays;
  final int currentStreakDays;
  final int longestStreakDays;

  double get winRate => totalMatches > 0 ? wins / totalMatches : 0;
}

/// Aggregiert Matches pro zivilem Tag (in [timezone]) für den Zeitraum [days].
DeadlockActivitySummary buildDeadlockActivity(
  List<DeadlockMatch> matches, {
  required String timezone,
  int days = 90,
  DateTime? referenceNow,
}) {
  final now = referenceNow ?? DateTime.now();
  final endDay = DateTime(now.year, now.month, now.day);
  final startDay = endDay.subtract(Duration(days: math.max(1, days) - 1));

  final byDay = <DateTime, _MutableDay>{};
  for (final match in matches) {
    final startIso = match.startTime;
    if (startIso == null || startIso.isEmpty) continue;
    DateTime local;
    try {
      final instant = parseApiInstant(startIso);
      final wall = instantToWallTime(instant, timezone);
      local = DateTime(wall.year, wall.month, wall.day);
    } catch (_) {
      continue;
    }
    if (local.isBefore(startDay) || local.isAfter(endDay)) continue;
    final bucket = byDay.putIfAbsent(local, _MutableDay.new);
    bucket.matches++;
    if (match.outcome == MatchOutcome.win) bucket.wins++;
    if (match.outcome == MatchOutcome.loss) bucket.losses++;
    bucket.durationSeconds += math.max(0, match.matchDurationSeconds);
  }

  final sortedDays = byDay.entries.toList()
    ..sort((a, b) => a.key.compareTo(b.key));
  final dayList = <DeadlockActivityDay>[
    for (final entry in sortedDays)
      DeadlockActivityDay(
        date: entry.key,
        matches: entry.value.matches,
        wins: entry.value.wins,
        losses: entry.value.losses,
        durationSeconds: entry.value.durationSeconds,
      ),
  ];

  // Serien-Berechnung (aufeinanderfolgende aktive Tage)
  var longest = 0;
  var run = 0;
  for (
    var cursor = startDay;
    !cursor.isAfter(endDay);
    cursor = cursor.add(const Duration(days: 1))
  ) {
    if (byDay.containsKey(cursor)) {
      run++;
      if (run > longest) longest = run;
    } else {
      run = 0;
    }
  }

  var current = 0;
  var streakCursor = byDay.containsKey(endDay)
      ? endDay
      : endDay.subtract(const Duration(days: 1));
  while (!streakCursor.isBefore(startDay) && byDay.containsKey(streakCursor)) {
    current++;
    streakCursor = streakCursor.subtract(const Duration(days: 1));
  }

  var totalMatches = 0;
  var wins = 0;
  var losses = 0;
  var totalDuration = 0;
  for (final day in dayList) {
    totalMatches += day.matches;
    wins += day.wins;
    losses += day.losses;
    totalDuration += day.durationSeconds;
  }

  return DeadlockActivitySummary(
    startDate: startDay,
    endDate: endDay,
    days: dayList,
    totalMatches: totalMatches,
    wins: wins,
    losses: losses,
    totalDurationSeconds: totalDuration,
    activeDays: dayList.length,
    currentStreakDays: current,
    longestStreakDays: longest,
  );
}

/// Gemeinsame Bilanz zweier Beyond-Spieler in geteilten Matches.
class DeadlockDuoSynergy {
  const DeadlockDuoSynergy({
    required this.left,
    required this.right,
    required this.sharedMatches,
    required this.wins,
    required this.losses,
    this.lastPlayedAt,
  });

  final GamePlayer left;
  final GamePlayer right;
  final int sharedMatches;
  final int wins;
  final int losses;
  final String? lastPlayedAt;

  double get winRate => sharedMatches > 0 ? wins / sharedMatches : 0;
}

/// Findet gemeinsame Matches zwischen Beyond-Spielern im selben Team.
List<DeadlockDuoSynergy> computeDeadlockDuos(List<GamePlayer> players) {
  final duos = <DeadlockDuoSynergy>[];
  for (var i = 0; i < players.length; i++) {
    final left = players[i];
    final leftMatches = <String, DeadlockMatch>{
      for (final match
          in left.stats?.stats?.matchHistory ?? const <DeadlockMatch>[])
        if (match.matchId != null && match.matchId!.isNotEmpty)
          match.matchId!: match,
    };
    if (leftMatches.isEmpty) continue;

    for (var j = i + 1; j < players.length; j++) {
      final right = players[j];
      var shared = 0;
      var wins = 0;
      var losses = 0;
      String? lastPlayed;

      for (final match
          in right.stats?.stats?.matchHistory ?? const <DeadlockMatch>[]) {
        final id = match.matchId;
        if (id == null) continue;
        final other = leftMatches[id];
        if (other == null || other.playerTeam != match.playerTeam) continue;
        shared++;
        if (match.outcome == MatchOutcome.win) wins++;
        if (match.outcome == MatchOutcome.loss) losses++;
        final ts = match.startTime;
        if (ts != null &&
            (lastPlayed == null || ts.compareTo(lastPlayed) > 0)) {
          lastPlayed = ts;
        }
      }

      if (shared > 0) {
        duos.add(
          DeadlockDuoSynergy(
            left: left,
            right: right,
            sharedMatches: shared,
            wins: wins,
            losses: losses,
            lastPlayedAt: lastPlayed,
          ),
        );
      }
    }
  }

  duos.sort((a, b) {
    final byCount = b.sharedMatches.compareTo(a.sharedMatches);
    if (byCount != 0) return byCount;
    return b.winRate.compareTo(a.winRate);
  });
  return duos;
}

/// Liefert pro `matchId` die Beyond-Mitspieler (im selben Team, ohne [selfUserId]).
Map<String, List<GamePlayer>> computeSquadmatesByMatch(
  List<GamePlayer> allPlayers, {
  required String selfUserId,
}) {
  final selfMatches = <String, int>{};
  for (final player in allPlayers) {
    if (player.userId != selfUserId) continue;
    for (final match
        in player.stats?.stats?.matchHistory ?? const <DeadlockMatch>[]) {
      final id = match.matchId;
      if (id != null && id.isNotEmpty) {
        selfMatches[id] = match.playerTeam;
      }
    }
  }
  if (selfMatches.isEmpty) return const <String, List<GamePlayer>>{};

  final map = <String, List<GamePlayer>>{};
  for (final player in allPlayers) {
    if (player.userId == selfUserId) continue;
    for (final match
        in player.stats?.stats?.matchHistory ?? const <DeadlockMatch>[]) {
      final id = match.matchId;
      if (id == null) continue;
      final selfTeam = selfMatches[id];
      if (selfTeam == null || selfTeam != match.playerTeam) continue;
      final list = map.putIfAbsent(id, () => <GamePlayer>[]);
      if (!list.any((existing) => existing.userId == player.userId)) {
        list.add(player);
      }
    }
  }
  return map;
}

/// Aggregierter Held über alle Beyond-Spieler inkl. „Beyond-Main“.
class DeadlockCommunityHero {
  const DeadlockCommunityHero({
    required this.heroId,
    required this.displayName,
    this.iconUrl,
    this.cardUrl,
    this.role,
    this.tags = const <String>[],
    required this.matchesPlayed,
    required this.wins,
    required this.losses,
    required this.timePlayedSeconds,
    required this.kda,
    required this.playerCount,
    this.topPlayer,
    this.topPlayerMatches = 0,
  });

  final int heroId;
  final String displayName;
  final String? iconUrl;
  final String? cardUrl;
  final String? role;
  final List<String> tags;
  final int matchesPlayed;
  final int wins;
  final int losses;
  final int timePlayedSeconds;
  final double kda;
  final int playerCount;
  final GamePlayer? topPlayer;
  final int topPlayerMatches;

  double get winRate => matchesPlayed > 0 ? wins / matchesPlayed : 0;
}

/// Aggregierte Kennzahlen über alle verknüpften Beyond-Deadlock-Spieler.
class DeadlockCommunitySummary {
  const DeadlockCommunitySummary({
    required this.playerCount,
    required this.totalMatches,
    required this.totalWins,
    required this.totalLosses,
    required this.totalTimePlayedSeconds,
    required this.averageKda,
    required this.averageNetWorthPerMin,
    required this.averageDamagePerMin,
    required this.averageRankTier,
    required this.averageSubrank,
    required this.rankTierCounts,
    required this.heroes,
    required this.deduplicatedMatches,
  });

  final int playerCount;
  final int totalMatches;
  final int totalWins;
  final int totalLosses;
  final int totalTimePlayedSeconds;
  final double averageKda;
  final double averageNetWorthPerMin;
  final double averageDamagePerMin;
  final int? averageRankTier;
  final int? averageSubrank;
  final Map<int, int> rankTierCounts;
  final List<DeadlockCommunityHero> heroes;
  final List<DeadlockMatch> deduplicatedMatches;

  double get winRate => totalMatches > 0 ? totalWins / totalMatches : 0;

  String get averageRankLabel {
    final tier = averageRankTier;
    if (tier == null || tier <= 0) return 'Unkalibriert';
    final name = rankNameForTier(tier);
    final roman = averageSubrank != null ? romanNumeral(averageSubrank!) : null;
    return roman == null ? name : '$name $roman';
  }
}

/// Baut die Beyond-Community-Übersicht aus allen geladenen Spielern.
DeadlockCommunitySummary buildDeadlockCommunitySummary(
  List<GamePlayer> players, {
  DeadlockModeFilter mode = DeadlockModeFilter.all,
}) {
  var totalMatches = 0;
  var totalWins = 0;
  var totalLosses = 0;
  var totalTime = 0;
  var totalKills = 0;
  var totalDeaths = 0;
  var totalAssists = 0;
  var nwWeighted = 0.0;
  var dmgWeighted = 0.0;
  var weightMinutes = 0.0;

  final rankValues = <double>[];
  final rankTierCounts = <int, int>{};
  final heroAcc = <int, _MutableCommunityHero>{};
  final seenMatches = <String, DeadlockMatch>{};
  final unnamedMatches = <DeadlockMatch>[];

  for (final player in players) {
    final stats = player.stats?.stats;
    if (stats == null) continue;
    final rank = stats.rank;
    if (rank != null && rank.tier > 0) {
      rankValues.add((rank.tier - 1) * 6 + rank.subrank.toDouble());
      rankTierCounts[rank.tier] = (rankTierCounts[rank.tier] ?? 0) + 1;
    }

    for (final hero in stats.heroStats) {
      if (hero.matchesPlayed <= 0) continue;
      totalMatches += hero.matchesPlayed;
      totalWins += hero.wins;
      totalLosses += hero.losses;
      totalTime += hero.timePlayedSeconds;
      totalKills += hero.kills;
      totalDeaths += hero.deaths;
      totalAssists += hero.assists;
      if (hero.minutes > 0) {
        weightMinutes += hero.minutes;
        if (hero.networthPerMin != null) {
          nwWeighted += hero.networthPerMin! * hero.minutes;
        }
        if (hero.damagePerMin != null) {
          dmgWeighted += hero.damagePerMin! * hero.minutes;
        }
      }

      final acc = heroAcc.putIfAbsent(
        hero.heroId,
        () => _MutableCommunityHero(
          heroId: hero.heroId,
          displayName: hero.displayName,
          iconUrl: hero.heroIconUrl,
          cardUrl: hero.heroCardUrl,
          role: hero.heroRole,
          tags: hero.heroTags,
        ),
      );
      acc.iconUrl ??= hero.heroIconUrl;
      acc.cardUrl ??= hero.heroCardUrl;
      acc.role ??= hero.heroRole;
      if (acc.tags.isEmpty && hero.heroTags.isNotEmpty) {
        acc.tags = hero.heroTags;
      }
      acc.matchesPlayed += hero.matchesPlayed;
      acc.wins += hero.wins;
      acc.losses += hero.losses;
      acc.timePlayedSeconds += hero.timePlayedSeconds;
      acc.kills += hero.kills;
      acc.deaths += hero.deaths;
      acc.assists += hero.assists;
      acc.playerCount++;
      if (hero.matchesPlayed > acc.topPlayerMatches) {
        acc.topPlayerMatches = hero.matchesPlayed;
        acc.topPlayer = player;
      }
    }

    for (final match in filterDeadlockMatches(stats.matchHistory, mode)) {
      final id = match.matchId;
      if (id != null && id.isNotEmpty) {
        seenMatches.putIfAbsent(id, () => match);
      } else {
        unnamedMatches.add(match);
      }
    }
  }

  int? avgTier;
  int? avgSubrank;
  if (rankValues.isNotEmpty) {
    final avgLinear = (rankValues.reduce((a, b) => a + b) / rankValues.length)
        .round();
    final clamped = math.max(1, avgLinear);
    avgTier = ((clamped - 1) ~/ 6) + 1;
    avgSubrank = ((clamped - 1) % 6) + 1;
  }

  final heroes =
      heroAcc.values
          .map(
            (acc) => DeadlockCommunityHero(
              heroId: acc.heroId,
              displayName: acc.displayName,
              iconUrl: acc.iconUrl,
              cardUrl: acc.cardUrl,
              role: acc.role,
              tags: acc.tags,
              matchesPlayed: acc.matchesPlayed,
              wins: acc.wins,
              losses: acc.losses,
              timePlayedSeconds: acc.timePlayedSeconds,
              kda: (acc.kills + acc.assists) / math.max(1, acc.deaths),
              playerCount: acc.playerCount,
              topPlayer: acc.topPlayer,
              topPlayerMatches: acc.topPlayerMatches,
            ),
          )
          .toList()
        ..sort((a, b) => b.matchesPlayed.compareTo(a.matchesPlayed));

  final matches = <DeadlockMatch>[...seenMatches.values, ...unnamedMatches]
    ..sort((a, b) => (b.startTime ?? '').compareTo(a.startTime ?? ''));

  return DeadlockCommunitySummary(
    playerCount: players.length,
    totalMatches: totalMatches,
    totalWins: totalWins,
    totalLosses: totalLosses,
    totalTimePlayedSeconds: totalTime,
    averageKda: (totalKills + totalAssists) / math.max(1, totalDeaths),
    averageNetWorthPerMin: weightMinutes > 0 ? nwWeighted / weightMinutes : 0,
    averageDamagePerMin: weightMinutes > 0 ? dmgWeighted / weightMinutes : 0,
    averageRankTier: avgTier,
    averageSubrank: avgSubrank,
    rankTierCounts: rankTierCounts,
    heroes: heroes,
    deduplicatedMatches: matches,
  );
}

/// Vergleichbarer numerischer Rangwert (höher = besser; `null` = unkalibriert).
double? deadlockRankNumeric(DeadlockRank? rank) {
  if (rank == null || rank.tier <= 0) return null;
  return (rank.tier - 1) * 6 + rank.subrank.toDouble();
}

class _MutableDay {
  int matches = 0;
  int wins = 0;
  int losses = 0;
  int durationSeconds = 0;
}

class _MutableCommunityHero {
  _MutableCommunityHero({
    required this.heroId,
    required this.displayName,
    this.iconUrl,
    this.cardUrl,
    this.role,
    this.tags = const <String>[],
  });

  final int heroId;
  final String displayName;
  String? iconUrl;
  String? cardUrl;
  String? role;
  List<String> tags;
  int matchesPlayed = 0;
  int wins = 0;
  int losses = 0;
  int timePlayedSeconds = 0;
  int kills = 0;
  int deaths = 0;
  int assists = 0;
  int playerCount = 0;
  GamePlayer? topPlayer;
  int topPlayerMatches = 0;
}
