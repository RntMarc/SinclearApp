import 'package:material_ui/material_ui.dart';

/// Spiel-Modus eines Bowling-Matches (Abends).
enum BowlingMode {
  standard('standard', 'Standard', Icons.sports_rounded),
  disco('disco', 'Disco', Icons.auto_awesome_rounded),
  handicap('handicap', 'Handicap', Icons.balance_rounded),
  team('team', 'Team', Icons.groups_rounded);

  const BowlingMode(this.slug, this.label, this.icon);

  final String slug;
  final String label;
  final IconData icon;

  static BowlingMode fromSlug(String? raw) {
    final normalized = raw?.trim().toLowerCase();
    for (final mode in BowlingMode.values) {
      if (mode.slug == normalized) return mode;
    }
    return BowlingMode.standard;
  }
}

/// Erfassungsmodus einer einzelnen Spielerzeile.
enum BowlingEntryMode {
  frames('frames', '10 Frames'),
  quick('quick', 'Schnell');

  const BowlingEntryMode(this.slug, this.label);

  final String slug;
  final String label;

  static BowlingEntryMode fromSlug(String? raw) =>
      raw?.trim().toLowerCase() == 'quick'
      ? BowlingEntryMode.quick
      : BowlingEntryMode.frames;
}

/// Ein einzelner Frame im klassischen 10-Frame-Scoreboard.
class BowlingFrame {
  const BowlingFrame({
    required this.rolls,
    this.splits = const <int>[],
    this.score,
  });

  final List<String> rolls;
  final List<int> splits;

  /// Kumulierte Punktzahl bis einschließlich dieses Frames (falls vollständig).
  final int? score;

  bool get isStrike => rolls.isNotEmpty && rolls.first == 'X';
  bool get isSpare => rolls.length >= 2 && rolls[1] == '/';

  bool isSplitAt(int index) => splits.contains(index);

  factory BowlingFrame.fromJson(Map<String, dynamic> json) {
    final rawRolls = json['rolls'] as List<dynamic>? ?? const <dynamic>[];
    final rawSplits = json['splits'] as List<dynamic>? ?? const <dynamic>[];
    return BowlingFrame(
      rolls: rawRolls.map((e) => e.toString()).toList(),
      splits: rawSplits.whereType<num>().map((e) => e.toInt()).toList(),
      score: (json['score'] as num?)?.toInt(),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'rolls': rolls,
    'splits': splits,
    if (score != null) 'score': score,
  };

  BowlingFrame copyWith({
    List<String>? rolls,
    List<int>? splits,
    int? score,
    bool clearScore = false,
  }) => BowlingFrame(
    rolls: rolls ?? this.rolls,
    splits: splits ?? this.splits,
    score: clearScore ? null : (score ?? this.score),
  );
}

/// Eine Spielerzeile innerhalb einer Bowling-Runde.
class BowlingPlayerEntry {
  const BowlingPlayerEntry({
    this.id,
    required this.position,
    this.userId,
    this.displayName,
    this.avatarUrl,
    this.guestName,
    required this.entryMode,
    this.frames,
    required this.totalScore,
    this.handicap = 0,
    this.strikes,
    this.spares,
    this.fouls,
    this.gutters,
    this.splits,
  });

  final String? id;
  final int position;
  final String? userId;
  final String? displayName;
  final String? avatarUrl;
  final String? guestName;
  final BowlingEntryMode entryMode;
  final List<BowlingFrame>? frames;
  final int totalScore;
  final int handicap;
  final int? strikes;
  final int? spares;
  final int? fouls;
  final int? gutters;
  final int? splits;

  bool get isGuest => userId == null;

  /// Anzeigename (bei Beyond-Nutzern ohne Zusatz, bei Gästen ihr Name).
  String get label {
    if (isGuest) return (guestName ?? 'Gast').trim();
    final name = displayName?.trim();
    return name != null && name.isNotEmpty ? name : 'Spieler';
  }

  int get effectiveScore => totalScore + handicap;

  factory BowlingPlayerEntry.fromJson(Map<String, dynamic> json) {
    final rawFrames = json['frames'] as List<dynamic>?;
    return BowlingPlayerEntry(
      id: json['id'] as String?,
      position: (json['position'] as num?)?.toInt() ?? 0,
      userId: json['userId'] as String?,
      displayName: json['displayName'] as String?,
      avatarUrl: json['avatarUrl'] as String?,
      guestName: json['guestName'] as String?,
      entryMode: BowlingEntryMode.fromSlug(json['entryMode'] as String?),
      frames: rawFrames
          ?.whereType<Map<String, dynamic>>()
          .map(BowlingFrame.fromJson)
          .toList(),
      totalScore: (json['totalScore'] as num?)?.toInt() ?? 0,
      handicap: (json['handicap'] as num?)?.toInt() ?? 0,
      strikes: (json['strikes'] as num?)?.toInt(),
      spares: (json['spares'] as num?)?.toInt(),
      fouls: (json['fouls'] as num?)?.toInt(),
      gutters: (json['gutters'] as num?)?.toInt(),
      splits: (json['splits'] as num?)?.toInt(),
    );
  }

  Map<String, dynamic> toInputJson() => <String, dynamic>{
    if (userId != null) 'userId': userId,
    if (userId == null && guestName != null) 'guestName': guestName,
    'entryMode': entryMode.slug,
    'handicap': handicap,
    if (entryMode == BowlingEntryMode.frames && frames != null)
      'frames': frames!.map((f) => f.toJson()).toList()
    else
      'totalScore': totalScore,
  };

  Map<String, dynamic> toDraftJson() => <String, dynamic>{
    'position': position,
    if (userId != null) 'userId': userId,
    if (displayName != null) 'displayName': displayName,
    if (avatarUrl != null) 'avatarUrl': avatarUrl,
    if (guestName != null) 'guestName': guestName,
    'entryMode': entryMode.slug,
    'totalScore': totalScore,
    'handicap': handicap,
    if (frames != null) 'frames': frames!.map((f) => f.toJson()).toList(),
  };
}

/// Eine einzelne Runde (Game) innerhalb eines Bowling-Abends.
class BowlingRound {
  const BowlingRound({
    this.id,
    required this.roundNumber,
    required this.entries,
  });

  final String? id;
  final int roundNumber;
  final List<BowlingPlayerEntry> entries;

  BowlingPlayerEntry? get winner {
    if (entries.length < 2) return null;
    BowlingPlayerEntry? best;
    for (final entry in entries) {
      if (best == null || entry.totalScore > best.totalScore) best = entry;
    }
    return best;
  }

  factory BowlingRound.fromJson(Map<String, dynamic> json) {
    final rawEntries = json['entries'] as List<dynamic>? ?? const <dynamic>[];
    return BowlingRound(
      id: json['id'] as String?,
      roundNumber: (json['roundNumber'] as num?)?.toInt() ?? 1,
      entries: rawEntries
          .whereType<Map<String, dynamic>>()
          .map(BowlingPlayerEntry.fromJson)
          .toList(),
    );
  }
}

/// Ein Bowling-Match (Abend) mit 1..N Runden.
class BowlingMatch {
  const BowlingMatch({
    required this.id,
    this.createdByUserId,
    required this.playedDate,
    this.startTime,
    this.endTime,
    required this.timezone,
    this.placeId,
    this.placeName,
    this.locationName,
    required this.mode,
    required this.hasPhoto,
    this.photoMime,
    required this.rounds,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String? createdByUserId;
  final String playedDate;
  final String? startTime;
  final String? endTime;
  final String timezone;
  final String? placeId;
  final String? placeName;
  final String? locationName;
  final BowlingMode mode;
  final bool hasPhoto;
  final String? photoMime;
  final List<BowlingRound> rounds;
  final String createdAt;
  final String updatedAt;

  String? get displayLocation {
    final p = placeName?.trim();
    if (p != null && p.isNotEmpty) return p;
    final l = locationName?.trim();
    if (l != null && l.isNotEmpty) return l;
    return null;
  }

  String get formattedDate {
    final parts = playedDate.split('-');
    if (parts.length == 3) return '${parts[2]}.${parts[1]}.${parts[0]}';
    return playedDate;
  }

  String get formattedDateTime {
    final date = formattedDate;
    if (startTime == null || startTime!.isEmpty) return date;
    if (endTime != null && endTime!.isNotEmpty) {
      return '$date · $startTime–$endTime';
    }
    return '$date · $startTime';
  }

  Set<String> get participantUserIds => <String>{
    for (final round in rounds)
      for (final entry in round.entries)
        if (entry.userId != null) entry.userId!,
  };

  int get highScore {
    var best = 0;
    for (final round in rounds) {
      for (final entry in round.entries) {
        if (entry.totalScore > best) best = entry.totalScore;
      }
    }
    return best;
  }

  bool canEdit(String? userId, {bool isAdmin = false}) {
    if (isAdmin) return true;
    if (userId == null) return false;
    if (createdByUserId == userId) return true;
    return participantUserIds.contains(userId);
  }

  bool canDelete(String? userId, {bool isAdmin = false}) {
    if (isAdmin) return true;
    if (userId == null) return false;
    return createdByUserId == userId;
  }

  factory BowlingMatch.fromJson(Map<String, dynamic> json) {
    final rawRounds = json['rounds'] as List<dynamic>? ?? const <dynamic>[];
    return BowlingMatch(
      id: json['id'] as String,
      createdByUserId: json['createdByUserId'] as String?,
      playedDate: json['playedDate'] as String? ?? '',
      startTime: json['startTime'] as String?,
      endTime: json['endTime'] as String?,
      timezone: json['timezone'] as String? ?? 'Europe/Berlin',
      placeId: json['placeId'] as String?,
      placeName: json['placeName'] as String?,
      locationName: json['locationName'] as String?,
      mode: BowlingMode.fromSlug(json['mode'] as String?),
      hasPhoto: json['hasPhoto'] == true,
      photoMime: json['photoMime'] as String?,
      rounds: rawRounds
          .whereType<Map<String, dynamic>>()
          .map(BowlingRound.fromJson)
          .toList(),
      createdAt: json['createdAt'] as String? ?? '',
      updatedAt: json['updatedAt'] as String? ?? '',
    );
  }
}

class BowlingMatchListResponse {
  const BowlingMatchListResponse({required this.items, required this.total});

  final List<BowlingMatch> items;
  final int total;
}

class BowlingMatchPhoto {
  const BowlingMatchPhoto({
    required this.image,
    required this.mime,
    required this.isThumbnail,
  });

  final String image;
  final String mime;
  final bool isThumbnail;

  factory BowlingMatchPhoto.fromJson(Map<String, dynamic> json) =>
      BowlingMatchPhoto(
        image: json['image'] as String? ?? '',
        mime: json['mime'] as String? ?? 'image/jpeg',
        isThumbnail: json['isThumbnail'] == true,
      );
}

class BowlingLeaderboardEntry {
  const BowlingLeaderboardEntry({
    required this.userId,
    required this.displayName,
    this.avatarUrl,
    required this.rounds,
    required this.matches,
    required this.totalPins,
    required this.averageScore,
    required this.bestScore,
    required this.worstScore,
    required this.wins,
    required this.frameRounds,
    required this.strikes,
    required this.spares,
    required this.fouls,
    required this.gutters,
    required this.splits,
    this.strikeRate,
    this.spareRate,
  });

  final String userId;
  final String displayName;
  final String? avatarUrl;
  final int rounds;
  final int matches;
  final int totalPins;
  final double averageScore;
  final int bestScore;
  final int worstScore;
  final int wins;
  final int frameRounds;
  final int strikes;
  final int spares;
  final int fouls;
  final int gutters;
  final int splits;
  final double? strikeRate;
  final double? spareRate;

  factory BowlingLeaderboardEntry.fromJson(Map<String, dynamic> json) =>
      BowlingLeaderboardEntry(
        userId: json['userId'] as String,
        displayName: json['displayName'] as String? ?? 'Spieler',
        avatarUrl: json['avatarUrl'] as String?,
        rounds: (json['rounds'] as num?)?.toInt() ?? 0,
        matches: (json['matches'] as num?)?.toInt() ?? 0,
        totalPins: (json['totalPins'] as num?)?.toInt() ?? 0,
        averageScore: (json['averageScore'] as num?)?.toDouble() ?? 0,
        bestScore: (json['bestScore'] as num?)?.toInt() ?? 0,
        worstScore: (json['worstScore'] as num?)?.toInt() ?? 0,
        wins: (json['wins'] as num?)?.toInt() ?? 0,
        frameRounds: (json['frameRounds'] as num?)?.toInt() ?? 0,
        strikes: (json['strikes'] as num?)?.toInt() ?? 0,
        spares: (json['spares'] as num?)?.toInt() ?? 0,
        fouls: (json['fouls'] as num?)?.toInt() ?? 0,
        gutters: (json['gutters'] as num?)?.toInt() ?? 0,
        splits: (json['splits'] as num?)?.toInt() ?? 0,
        strikeRate: (json['strikeRate'] as num?)?.toDouble(),
        spareRate: (json['spareRate'] as num?)?.toDouble(),
      );
}

class BowlingHistoryItem {
  const BowlingHistoryItem({
    required this.matchId,
    required this.roundId,
    required this.roundNumber,
    required this.playedDate,
    required this.mode,
    this.placeId,
    this.placeLabel,
    required this.entryMode,
    required this.totalScore,
    this.handicap = 0,
    this.strikes,
    this.spares,
    this.fouls,
    this.gutters,
    this.splits,
    required this.won,
    required this.wonAgainstBeyond,
    required this.playerCount,
    this.frames,
  });

  final String matchId;
  final String roundId;
  final int roundNumber;
  final String playedDate;
  final BowlingMode mode;
  final String? placeId;
  final String? placeLabel;
  final BowlingEntryMode entryMode;
  final int totalScore;
  final int handicap;
  final int? strikes;
  final int? spares;
  final int? fouls;
  final int? gutters;
  final int? splits;
  final bool won;
  final bool wonAgainstBeyond;
  final int playerCount;
  final List<BowlingFrame>? frames;

  factory BowlingHistoryItem.fromJson(Map<String, dynamic> json) {
    final rawFrames = json['frames'] as List<dynamic>?;
    return BowlingHistoryItem(
      matchId: json['matchId'] as String,
      roundId: json['roundId'] as String,
      roundNumber: (json['roundNumber'] as num?)?.toInt() ?? 1,
      playedDate: json['playedDate'] as String? ?? '',
      mode: BowlingMode.fromSlug(json['mode'] as String?),
      placeId: json['placeId'] as String?,
      placeLabel: json['placeLabel'] as String?,
      entryMode: BowlingEntryMode.fromSlug(json['entryMode'] as String?),
      totalScore: (json['totalScore'] as num?)?.toInt() ?? 0,
      handicap: (json['handicap'] as num?)?.toInt() ?? 0,
      strikes: (json['strikes'] as num?)?.toInt(),
      spares: (json['spares'] as num?)?.toInt(),
      fouls: (json['fouls'] as num?)?.toInt(),
      gutters: (json['gutters'] as num?)?.toInt(),
      splits: (json['splits'] as num?)?.toInt(),
      won: json['won'] == true,
      wonAgainstBeyond: json['wonAgainstBeyond'] == true,
      playerCount: (json['playerCount'] as num?)?.toInt() ?? 1,
      frames: rawFrames
          ?.whereType<Map<String, dynamic>>()
          .map(BowlingFrame.fromJson)
          .toList(),
    );
  }
}

class BowlingUserSummary {
  const BowlingUserSummary({
    required this.rounds,
    required this.matches,
    required this.totalPins,
    required this.averageScore,
    required this.medianScore,
    required this.bestScore,
    required this.worstScore,
    required this.wins,
    required this.beyondWins,
    required this.frameRounds,
    required this.strikes,
    required this.spares,
    required this.fouls,
    required this.gutters,
    required this.splits,
    this.strikeRate,
    this.spareRate,
    this.favoritePlace,
    required this.distinctPlaces,
  });

  final int rounds;
  final int matches;
  final int totalPins;
  final double averageScore;
  final double medianScore;
  final int bestScore;
  final int worstScore;
  final int wins;
  final int beyondWins;
  final int frameRounds;
  final int strikes;
  final int spares;
  final int fouls;
  final int gutters;
  final int splits;
  final double? strikeRate;
  final double? spareRate;
  final String? favoritePlace;
  final int distinctPlaces;

  factory BowlingUserSummary.fromJson(Map<String, dynamic> json) =>
      BowlingUserSummary(
        rounds: (json['rounds'] as num?)?.toInt() ?? 0,
        matches: (json['matches'] as num?)?.toInt() ?? 0,
        totalPins: (json['totalPins'] as num?)?.toInt() ?? 0,
        averageScore: (json['averageScore'] as num?)?.toDouble() ?? 0,
        medianScore: (json['medianScore'] as num?)?.toDouble() ?? 0,
        bestScore: (json['bestScore'] as num?)?.toInt() ?? 0,
        worstScore: (json['worstScore'] as num?)?.toInt() ?? 0,
        wins: (json['wins'] as num?)?.toInt() ?? 0,
        beyondWins: (json['beyondWins'] as num?)?.toInt() ?? 0,
        frameRounds: (json['frameRounds'] as num?)?.toInt() ?? 0,
        strikes: (json['strikes'] as num?)?.toInt() ?? 0,
        spares: (json['spares'] as num?)?.toInt() ?? 0,
        fouls: (json['fouls'] as num?)?.toInt() ?? 0,
        gutters: (json['gutters'] as num?)?.toInt() ?? 0,
        splits: (json['splits'] as num?)?.toInt() ?? 0,
        strikeRate: (json['strikeRate'] as num?)?.toDouble(),
        spareRate: (json['spareRate'] as num?)?.toDouble(),
        favoritePlace: json['favoritePlace'] as String?,
        distinctPlaces: (json['distinctPlaces'] as num?)?.toInt() ?? 0,
      );
}

class BowlingUserStats {
  const BowlingUserStats({
    required this.userId,
    required this.displayName,
    this.avatarUrl,
    required this.summary,
    required this.distribution,
    required this.history,
  });

  final String userId;
  final String displayName;
  final String? avatarUrl;
  final BowlingUserSummary summary;
  final Map<String, int> distribution;
  final List<BowlingHistoryItem> history;

  factory BowlingUserStats.fromJson(Map<String, dynamic> json) {
    final user = json['user'] as Map<String, dynamic>? ?? const {};
    final rawDist = json['distribution'] as Map<String, dynamic>? ?? const {};
    final rawHistory = json['history'] as List<dynamic>? ?? const <dynamic>[];
    return BowlingUserStats(
      userId: user['id'] as String? ?? '',
      displayName: user['displayName'] as String? ?? 'Spieler',
      avatarUrl: user['avatarUrl'] as String?,
      summary: BowlingUserSummary.fromJson(
        json['summary'] as Map<String, dynamic>? ?? const {},
      ),
      distribution: rawDist.map(
        (k, v) => MapEntry(k, (v as num?)?.toInt() ?? 0),
      ),
      history: rawHistory
          .whereType<Map<String, dynamic>>()
          .map(BowlingHistoryItem.fromJson)
          .toList(),
    );
  }
}

class BowlingSharedRound {
  const BowlingSharedRound({
    required this.matchId,
    required this.roundId,
    required this.roundNumber,
    required this.playedDate,
    required this.scoreA,
    required this.scoreB,
    required this.diff,
  });

  final String matchId;
  final String roundId;
  final int roundNumber;
  final String playedDate;
  final int scoreA;
  final int scoreB;
  final int diff;

  factory BowlingSharedRound.fromJson(Map<String, dynamic> json) =>
      BowlingSharedRound(
        matchId: json['matchId'] as String,
        roundId: json['roundId'] as String,
        roundNumber: (json['roundNumber'] as num?)?.toInt() ?? 1,
        playedDate: json['playedDate'] as String? ?? '',
        scoreA: (json['scoreA'] as num?)?.toInt() ?? 0,
        scoreB: (json['scoreB'] as num?)?.toInt() ?? 0,
        diff: (json['diff'] as num?)?.toInt() ?? 0,
      );
}

class BowlingHeadToHead {
  const BowlingHeadToHead({
    required this.sharedRounds,
    required this.winsA,
    required this.winsB,
    required this.draws,
    required this.averageDiff,
    required this.rounds,
  });

  final int sharedRounds;
  final int winsA;
  final int winsB;
  final int draws;
  final double averageDiff;
  final List<BowlingSharedRound> rounds;

  factory BowlingHeadToHead.fromJson(Map<String, dynamic> json) {
    final rawRounds = json['rounds'] as List<dynamic>? ?? const <dynamic>[];
    return BowlingHeadToHead(
      sharedRounds: (json['sharedRounds'] as num?)?.toInt() ?? 0,
      winsA: (json['winsA'] as num?)?.toInt() ?? 0,
      winsB: (json['winsB'] as num?)?.toInt() ?? 0,
      draws: (json['draws'] as num?)?.toInt() ?? 0,
      averageDiff: (json['averageDiff'] as num?)?.toDouble() ?? 0,
      rounds: rawRounds
          .whereType<Map<String, dynamic>>()
          .map(BowlingSharedRound.fromJson)
          .toList(),
    );
  }
}

class BowlingCompareResult {
  const BowlingCompareResult({
    required this.playerA,
    required this.playerB,
    required this.headToHead,
  });

  final BowlingUserStats playerA;
  final BowlingUserStats playerB;
  final BowlingHeadToHead headToHead;

  factory BowlingCompareResult.fromJson(Map<String, dynamic> json) {
    final players = json['players'] as List<dynamic>? ?? const <dynamic>[];
    return BowlingCompareResult(
      playerA: BowlingUserStats.fromJson(players[0] as Map<String, dynamic>),
      playerB: BowlingUserStats.fromJson(players[1] as Map<String, dynamic>),
      headToHead: BowlingHeadToHead.fromJson(
        json['headToHead'] as Map<String, dynamic>? ?? const {},
      ),
    );
  }
}
