/// Sprachmodus für Kartennamen und Kartentexte in Doomlings.
///
/// Die App-Oberfläche bleibt immer auf Deutsch; Kartentexte sind standardmäßig
/// auf Englisch (Original) und lassen sich in den Einstellungen auf Deutsch
/// umschalten.
enum DoomlingsCardLanguage {
  english('en', 'Englisch (Original)'),
  german('de', 'Deutsch (Übersetzung)');

  const DoomlingsCardLanguage(this.code, this.label);

  final String code;
  final String label;

  static DoomlingsCardLanguage fromCode(String? code) => code == 'de'
      ? DoomlingsCardLanguage.german
      : DoomlingsCardLanguage.english;
}

class DoomlingsPackMeta {
  const DoomlingsPackMeta({
    required this.schemaVersion,
    required this.packId,
    required this.edition,
    required this.label,
    required this.cardCount,
    required this.packHash,
    required this.cacheGeneration,
    required this.cacheInvalidatedAt,
    required this.availableAssets,
    required this.updatedAt,
  });

  final int schemaVersion;
  final String packId;
  final String edition;
  final String label;
  final int cardCount;
  final String packHash;
  final int cacheGeneration;
  final String cacheInvalidatedAt;
  final List<String> availableAssets;
  final String updatedAt;

  factory DoomlingsPackMeta.fromJson(Map<String, dynamic> json) {
    return DoomlingsPackMeta(
      schemaVersion: (json['schemaVersion'] as num?)?.toInt() ?? 1,
      packId: json['packId'] as String? ?? 'doomlings-base-1st-ed',
      edition: json['edition'] as String? ?? 'first_edition',
      label: json['label'] as String? ?? 'Doomlings Base Game (1st Edition)',
      cardCount: (json['cardCount'] as num?)?.toInt() ?? 0,
      packHash: json['packHash'] as String? ?? '',
      cacheGeneration: (json['cacheGeneration'] as num?)?.toInt() ?? 1,
      cacheInvalidatedAt: json['cacheInvalidatedAt'] as String? ?? '',
      availableAssets: (json['availableAssets'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      updatedAt: json['updatedAt'] as String? ?? '',
    );
  }
}

class DoomlingsCard {
  const DoomlingsCard({
    required this.cardKey,
    required this.edition,
    required this.cardType,
    required this.subtypes,
    required this.colors,
    required this.points,
    required this.pointsVariable,
    required this.copies,
    required this.imageHash,
    required this.nameEn,
    required this.nameDe,
    required this.textEn,
    required this.textDe,
    required this.flavorEn,
    required this.flavorDe,
    this.finalCatastropheEn,
    this.finalCatastropheDe,
  });

  final String cardKey;
  final String edition;
  final String cardType;
  final List<String> subtypes;
  final List<String> colors;
  final int? points;
  final bool pointsVariable;
  final int copies;
  final String imageHash;
  final String nameEn;
  final String nameDe;
  final String textEn;
  final String textDe;
  final String flavorEn;
  final String flavorDe;
  final String? finalCatastropheEn;
  final String? finalCatastropheDe;

  bool get isDominant => subtypes.contains('dominant');
  bool get isTrait => cardType == 'trait';
  bool get isAge => cardType == 'age';
  bool get isCatastrophe => cardType == 'catastrophe';
  String get primaryColor => colors.isNotEmpty ? colors.first : 'colorless';

  String name(DoomlingsCardLanguage lang) =>
      lang == DoomlingsCardLanguage.german && nameDe.isNotEmpty
      ? nameDe
      : nameEn;

  String text(DoomlingsCardLanguage lang) =>
      lang == DoomlingsCardLanguage.german && textDe.isNotEmpty
      ? textDe
      : textEn;

  String? finalCatastrophe(DoomlingsCardLanguage lang) =>
      lang == DoomlingsCardLanguage.german
      ? (finalCatastropheDe ?? finalCatastropheEn)
      : finalCatastropheEn;

  String get pointsLabel {
    if (pointsVariable) return '?';
    if (points == null) return '';
    return '$points';
  }

  factory DoomlingsCard.fromJson(Map<String, dynamic> json) {
    final en = json['en'] as Map<String, dynamic>? ?? const {};
    final de = json['de'] as Map<String, dynamic>? ?? const {};
    final fc = json['finalCatastrophe'] as Map<String, dynamic>?;
    final rawPts = json['points'];
    final isVar = rawPts == 'variable';
    final intPts = rawPts is num ? rawPts.toInt() : null;

    return DoomlingsCard(
      cardKey: json['cardKey'] as String? ?? '',
      edition: json['edition'] as String? ?? 'first_edition',
      cardType: json['cardType'] as String? ?? 'trait',
      subtypes: (json['subtypes'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      colors: (json['colors'] as List<dynamic>? ?? const ['colorless'])
          .map((e) => e.toString())
          .toList(),
      points: intPts,
      pointsVariable: isVar,
      copies: (json['copies'] as num?)?.toInt() ?? 1,
      imageHash: json['imageHash'] as String? ?? '',
      nameEn: en['name'] as String? ?? '',
      nameDe: de['name'] as String? ?? en['name'] as String? ?? '',
      textEn: en['text'] as String? ?? '',
      textDe: de['text'] as String? ?? en['text'] as String? ?? '',
      flavorEn: en['flavor'] as String? ?? '',
      flavorDe: de['flavor'] as String? ?? '',
      finalCatastropheEn: fc?['en'] as String?,
      finalCatastropheDe: fc?['de'] as String?,
    );
  }
}

class DoomlingsCatalog {
  const DoomlingsCatalog({required this.meta, required this.cards});

  final DoomlingsPackMeta meta;
  final List<DoomlingsCard> cards;

  Map<String, DoomlingsCard> get byKey => {for (final c in cards) c.cardKey: c};

  factory DoomlingsCatalog.fromJson(Map<String, dynamic> json) {
    final metaJson = json['meta'] as Map<String, dynamic>? ?? const {};
    final list = json['cards'] as List<dynamic>? ?? const [];
    return DoomlingsCatalog(
      meta: DoomlingsPackMeta.fromJson(metaJson),
      cards: list
          .map((e) => DoomlingsCard.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class DoomlingsMatchPlayer {
  const DoomlingsMatchPlayer({
    required this.seatIndex,
    required this.userId,
    required this.username,
    required this.displayName,
    this.avatarUrl,
    required this.status,
    required this.genePool,
    required this.finalScore,
    this.placement,
    required this.isWinner,
    required this.traitCount,
  });

  final int seatIndex;
  final String? userId;
  final String username;
  final String displayName;
  final String? avatarUrl;
  final String status;
  final int genePool;
  final int finalScore;
  final int? placement;
  final bool isWinner;
  final int traitCount;

  factory DoomlingsMatchPlayer.fromJson(Map<String, dynamic> json) {
    return DoomlingsMatchPlayer(
      seatIndex: (json['seatIndex'] as num?)?.toInt() ?? 0,
      userId: json['userId'] as String?,
      username: json['username'] as String? ?? '',
      displayName:
          json['displayName'] as String? ?? json['username'] as String? ?? '',
      avatarUrl: json['avatarUrl'] as String?,
      status: json['status'] as String? ?? 'joined',
      genePool: (json['genePool'] as num?)?.toInt() ?? 5,
      finalScore: (json['finalScore'] as num?)?.toInt() ?? 0,
      placement: (json['placement'] as num?)?.toInt(),
      isWinner: json['isWinner'] == true,
      traitCount: (json['traitCount'] as num?)?.toInt() ?? 0,
    );
  }
}

class DoomlingsMatchSummary {
  const DoomlingsMatchSummary({
    required this.id,
    required this.title,
    required this.mode,
    required this.status,
    this.createdByUserId,
    required this.stateVersion,
    required this.currentEra,
    required this.catastropheCount,
    required this.phase,
    this.activePlayerSeat,
    this.winnerUserId,
    this.myStatus,
    required this.isMyTurn,
    required this.players,
    this.updatedAt,
  });

  final String id;
  final String title;
  final String mode;
  final String status;
  final String? createdByUserId;
  final int stateVersion;
  final int currentEra;
  final int catastropheCount;
  final String phase;
  final int? activePlayerSeat;
  final String? winnerUserId;
  final String? myStatus;
  final bool isMyTurn;
  final List<DoomlingsMatchPlayer> players;
  final String? updatedAt;

  factory DoomlingsMatchSummary.fromJson(Map<String, dynamic> json) {
    return DoomlingsMatchSummary(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? 'Doomlings-Partie',
      mode: json['mode'] as String? ?? 'live',
      status: json['status'] as String? ?? 'lobby',
      createdByUserId: json['createdByUserId'] as String?,
      stateVersion: (json['stateVersion'] as num?)?.toInt() ?? 1,
      currentEra: (json['currentEra'] as num?)?.toInt() ?? 0,
      catastropheCount: (json['catastropheCount'] as num?)?.toInt() ?? 0,
      phase: json['phase'] as String? ?? 'lobby',
      activePlayerSeat: (json['activePlayerSeat'] as num?)?.toInt(),
      winnerUserId: json['winnerUserId'] as String?,
      myStatus: json['myStatus'] as String?,
      isMyTurn: json['isMyTurn'] == true,
      players: (json['players'] as List<dynamic>? ?? const [])
          .map((e) => DoomlingsMatchPlayer.fromJson(e as Map<String, dynamic>))
          .toList(),
      updatedAt: json['updatedAt'] as String?,
    );
  }
}

class DoomlingsPlayerState {
  const DoomlingsPlayerState({
    required this.seatIndex,
    required this.userId,
    required this.username,
    required this.displayName,
    this.avatarUrl,
    required this.genePool,
    required this.handCount,
    this.hand,
    required this.traitPile,
    required this.dominantCount,
    required this.denialActive,
    this.faithColorMap,
    this.sentienceColor,
    this.viralColor,
    this.deusExBonus = 0,
  });

  final int seatIndex;
  final String userId;
  final String username;
  final String displayName;
  final String? avatarUrl;
  final int genePool;
  final int handCount;
  final List<String>? hand;
  final List<String> traitPile;
  final int dominantCount;
  final bool denialActive;
  final Map<String, String>? faithColorMap;
  final String? sentienceColor;
  final String? viralColor;
  final int deusExBonus;

  factory DoomlingsPlayerState.fromJson(Map<String, dynamic> json) {
    final rawFaith = json['faithColorMap'];
    Map<String, String>? faithMap;
    if (rawFaith is Map) {
      final from = rawFaith['from']?.toString();
      final to = rawFaith['to']?.toString();
      if (from != null && to != null && from.isNotEmpty && to.isNotEmpty) {
        faithMap = {'from': from, 'to': to};
      }
    }
    return DoomlingsPlayerState(
      seatIndex: (json['seatIndex'] as num?)?.toInt() ?? 0,
      userId: json['userId'] as String? ?? '',
      username: json['username'] as String? ?? '',
      displayName:
          json['displayName'] as String? ?? json['username'] as String? ?? '',
      avatarUrl: json['avatarUrl'] as String?,
      genePool: (json['genePool'] as num?)?.toInt() ?? 5,
      handCount: (json['handCount'] as num?)?.toInt() ?? 0,
      hand: (json['hand'] as List<dynamic>?)?.map((e) => e.toString()).toList(),
      traitPile: (json['traitPile'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      dominantCount: (json['dominantCount'] as num?)?.toInt() ?? 0,
      denialActive: json['denialActive'] == true,
      faithColorMap: faithMap,
      sentienceColor: json['sentienceColor'] as String?,
      viralColor: json['viralColor'] as String?,
      deusExBonus: (json['deusExBonus'] as num?)?.toInt() ?? 0,
    );
  }
}

class DoomlingsGameState {
  const DoomlingsGameState({
    required this.phase,
    required this.currentEra,
    required this.currentAgeKey,
    this.eras = const <List<String>>[],
    required this.catastrophesRevealed,
    this.effectiveFinalCatastropheKey,
    required this.traitDeckCount,
    this.discardPile = const <String>[],
    required this.discardPileCount,
    this.discardTopCardKey,
    required this.ageDeckRemaining,
    required this.firstPlayerSeat,
    required this.activePlayerSeat,
    this.waitingOnSeat,
    this.viewerSeat,
    this.peekedNextAgeKey,
    required this.playableCardKeys,
    required this.canSkipUnplayable,
    required this.canDiscardHandDraw3,
    required this.canSkipOptionalPlay,
    required this.canPlaySelfAwareness,
    this.pendingPrompt,
    this.playWhenWindow,
    required this.players,
    this.scores,
  });

  final String phase;
  final int currentEra;
  final String currentAgeKey;
  final List<List<String>> eras;
  final List<String> catastrophesRevealed;
  final String? effectiveFinalCatastropheKey;
  final int traitDeckCount;
  final List<String> discardPile;
  final int discardPileCount;
  final String? discardTopCardKey;
  final int ageDeckRemaining;
  final int firstPlayerSeat;
  final int activePlayerSeat;
  final int? waitingOnSeat;
  final int? viewerSeat;
  final String? peekedNextAgeKey;
  final List<String> playableCardKeys;
  final bool canSkipUnplayable;
  final bool canDiscardHandDraw3;
  final bool canSkipOptionalPlay;
  final bool canPlaySelfAwareness;
  final Map<String, dynamic>? pendingPrompt;
  final Map<String, dynamic>? playWhenWindow;
  final List<DoomlingsPlayerState> players;
  final List<Map<String, dynamic>>? scores;

  DoomlingsPlayerState? get viewerPlayer {
    final s = viewerSeat;
    if (s == null) return null;
    for (final p in players) {
      if (p.seatIndex == s) return p;
    }
    return null;
  }

  factory DoomlingsGameState.fromJson(Map<String, dynamic> json) {
    final rawEras = json['eras'] as List<dynamic>? ?? const [];
    final parsedEras = rawEras
        .map(
          (era) => era is List
              ? era.map((e) => e.toString()).toList()
              : const <String>[],
        )
        .toList();
    final parsedDiscard = (json['discardPile'] as List<dynamic>? ?? const [])
        .map((e) => e.toString())
        .toList();

    return DoomlingsGameState(
      phase: json['phase'] as String? ?? 'player_turn',
      currentEra: (json['currentEra'] as num?)?.toInt() ?? 1,
      currentAgeKey: json['currentAgeKey'] as String? ?? '',
      eras: parsedEras,
      catastrophesRevealed:
          (json['catastrophesRevealed'] as List<dynamic>? ?? const [])
              .map((e) => e.toString())
              .toList(),
      effectiveFinalCatastropheKey:
          json['effectiveFinalCatastropheKey'] as String?,
      traitDeckCount: (json['traitDeckCount'] as num?)?.toInt() ?? 0,
      discardPile: parsedDiscard,
      discardPileCount: (json['discardPileCount'] as num?)?.toInt() ?? 0,
      discardTopCardKey: json['discardTopCardKey'] as String?,
      ageDeckRemaining: (json['ageDeckRemaining'] as num?)?.toInt() ?? 0,
      firstPlayerSeat: (json['firstPlayerSeat'] as num?)?.toInt() ?? 0,
      activePlayerSeat: (json['activePlayerSeat'] as num?)?.toInt() ?? 0,
      waitingOnSeat: (json['waitingOnSeat'] as num?)?.toInt(),
      viewerSeat: (json['viewerSeat'] as num?)?.toInt(),
      peekedNextAgeKey: json['peekedNextAgeKey'] as String?,
      playableCardKeys: (json['playableCardKeys'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      canSkipUnplayable: json['canSkipUnplayable'] == true,
      canDiscardHandDraw3: json['canDiscardHandDraw3'] == true,
      canSkipOptionalPlay: json['canSkipOptionalPlay'] == true,
      canPlaySelfAwareness: json['canPlaySelfAwareness'] == true,
      pendingPrompt: json['pendingPrompt'] as Map<String, dynamic>?,
      playWhenWindow: json['playWhenWindow'] as Map<String, dynamic>?,
      players: (json['players'] as List<dynamic>? ?? const [])
          .map((e) => DoomlingsPlayerState.fromJson(e as Map<String, dynamic>))
          .toList(),
      scores: (json['scores'] as List<dynamic>?)
          ?.map((e) => Map<String, dynamic>.from(e as Map))
          .toList(),
    );
  }
}

class DoomlingsMatchDetail {
  const DoomlingsMatchDetail({
    required this.id,
    required this.title,
    required this.mode,
    required this.status,
    this.createdByUserId,
    required this.stateVersion,
    required this.currentEra,
    required this.catastropheCount,
    required this.phase,
    this.winnerUserId,
    required this.players,
    this.state,
    required this.events,
  });

  final String id;
  final String title;
  final String mode;
  final String status;
  final String? createdByUserId;
  final int stateVersion;
  final int currentEra;
  final int catastropheCount;
  final String phase;
  final String? winnerUserId;
  final List<DoomlingsMatchPlayer> players;
  final DoomlingsGameState? state;
  final List<Map<String, dynamic>> events;

  factory DoomlingsMatchDetail.fromJson(Map<String, dynamic> json) {
    final rawState = json['state'] as Map<String, dynamic>?;
    return DoomlingsMatchDetail(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? 'Doomlings-Partie',
      mode: json['mode'] as String? ?? 'live',
      status: json['status'] as String? ?? 'lobby',
      createdByUserId: json['createdByUserId'] as String?,
      stateVersion: (json['stateVersion'] as num?)?.toInt() ?? 1,
      currentEra: (json['currentEra'] as num?)?.toInt() ?? 0,
      catastropheCount: (json['catastropheCount'] as num?)?.toInt() ?? 0,
      phase: json['phase'] as String? ?? 'lobby',
      winnerUserId: json['winnerUserId'] as String?,
      players: (json['players'] as List<dynamic>? ?? const [])
          .map((e) => DoomlingsMatchPlayer.fromJson(e as Map<String, dynamic>))
          .toList(),
      state: rawState != null ? DoomlingsGameState.fromJson(rawState) : null,
      events: (json['events'] as List<dynamic>? ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList(),
    );
  }
}

class DoomlingsLeaderboardEntry {
  const DoomlingsLeaderboardEntry({
    required this.userId,
    required this.username,
    required this.displayName,
    this.avatarUrl,
    required this.matchesPlayed,
    required this.wins,
    required this.winRate,
    required this.avgScore,
    required this.bestScore,
    required this.totalPoints,
  });

  final String userId;
  final String username;
  final String displayName;
  final String? avatarUrl;
  final int matchesPlayed;
  final int wins;
  final double winRate;
  final double avgScore;
  final int bestScore;
  final int totalPoints;

  factory DoomlingsLeaderboardEntry.fromJson(Map<String, dynamic> json) {
    return DoomlingsLeaderboardEntry(
      userId: json['userId'] as String? ?? '',
      username: json['username'] as String? ?? '',
      displayName:
          json['displayName'] as String? ?? json['username'] as String? ?? '',
      avatarUrl: json['avatarUrl'] as String?,
      matchesPlayed: (json['matchesPlayed'] as num?)?.toInt() ?? 0,
      wins: (json['wins'] as num?)?.toInt() ?? 0,
      winRate: (json['winRate'] as num?)?.toDouble() ?? 0,
      avgScore: (json['avgScore'] as num?)?.toDouble() ?? 0,
      bestScore: (json['bestScore'] as num?)?.toInt() ?? 0,
      totalPoints: (json['totalPoints'] as num?)?.toInt() ?? 0,
    );
  }
}

class DoomlingsUserStats {
  const DoomlingsUserStats({
    required this.userId,
    required this.matchesPlayed,
    required this.onlineMatches,
    required this.tabletopMatches,
    required this.wins,
    required this.winRate,
    required this.avgScore,
    required this.bestScore,
    required this.totalPoints,
    this.favoriteColor,
    required this.colorBreakdown,
    required this.history,
  });

  final String userId;
  final int matchesPlayed;
  final int onlineMatches;
  final int tabletopMatches;
  final int wins;
  final double winRate;
  final double avgScore;
  final int bestScore;
  final int totalPoints;
  final String? favoriteColor;
  final Map<String, int> colorBreakdown;
  final List<Map<String, dynamic>> history;

  factory DoomlingsUserStats.fromJson(Map<String, dynamic> json) {
    final s = json['summary'] as Map<String, dynamic>? ?? const {};
    final cbRaw = json['colorBreakdown'] as Map<String, dynamic>? ?? const {};
    return DoomlingsUserStats(
      userId: json['userId'] as String? ?? '',
      matchesPlayed: (s['matchesPlayed'] as num?)?.toInt() ?? 0,
      onlineMatches: (s['onlineMatches'] as num?)?.toInt() ?? 0,
      tabletopMatches: (s['tabletopMatches'] as num?)?.toInt() ?? 0,
      wins: (s['wins'] as num?)?.toInt() ?? 0,
      winRate: (s['winRate'] as num?)?.toDouble() ?? 0,
      avgScore: (s['avgScore'] as num?)?.toDouble() ?? 0,
      bestScore: (s['bestScore'] as num?)?.toInt() ?? 0,
      totalPoints: (s['totalPoints'] as num?)?.toInt() ?? 0,
      favoriteColor: s['favoriteColor'] as String?,
      colorBreakdown: {
        for (final e in cbRaw.entries) e.key: (e.value as num).toInt(),
      },
      history: (json['history'] as List<dynamic>? ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList(),
    );
  }
}

class DoomlingsAdminPackStatus {
  const DoomlingsAdminPackStatus({
    required this.meta,
    required this.diskPackPresent,
    required this.totalCards,
    required this.traitCount,
    required this.ageCount,
    required this.catastropheCount,
    required this.missingImagesCount,
    required this.totalImageBytes,
  });

  final DoomlingsPackMeta meta;
  final bool diskPackPresent;
  final int totalCards;
  final int traitCount;
  final int ageCount;
  final int catastropheCount;
  final int missingImagesCount;
  final int totalImageBytes;

  factory DoomlingsAdminPackStatus.fromJson(Map<String, dynamic> json) {
    final counts = json['counts'] as Map<String, dynamic>? ?? const {};
    return DoomlingsAdminPackStatus(
      meta: DoomlingsPackMeta.fromJson(
        json['meta'] as Map<String, dynamic>? ?? const {},
      ),
      diskPackPresent: json['diskPackPresent'] == true,
      totalCards: (counts['total'] as num?)?.toInt() ?? 0,
      traitCount: (counts['trait'] as num?)?.toInt() ?? 0,
      ageCount: (counts['age'] as num?)?.toInt() ?? 0,
      catastropheCount: (counts['catastrophe'] as num?)?.toInt() ?? 0,
      missingImagesCount: (json['missingImagesCount'] as num?)?.toInt() ?? 0,
      totalImageBytes: (json['totalImageBytes'] as num?)?.toInt() ?? 0,
    );
  }
}
