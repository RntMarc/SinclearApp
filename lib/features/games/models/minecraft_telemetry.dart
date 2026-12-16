import 'game_models.dart';

/// Ein Spieler in einer serverweiten Session-Liste.
class MinecraftSessionPlayer {
  const MinecraftSessionPlayer({
    required this.uuid,
    this.name,
    this.linkedUserId,
    this.avatarUrl,
  });

  final String uuid;
  final String? name;
  final String? linkedUserId;
  final String? avatarUrl;

  factory MinecraftSessionPlayer.fromJson(Map<String, dynamic> json) {
    return MinecraftSessionPlayer(
      uuid: json['uuid'] as String? ?? '',
      name: json['name'] as String?,
      linkedUserId: json['linkedUserId'] as String?,
      avatarUrl: json['avatarUrl'] as String?,
    );
  }

  String get displayName {
    final trimmed = name?.trim();
    return trimmed == null || trimmed.isEmpty ? 'Unbekannt' : trimmed;
  }
}

/// Abgeschlossene Playsession eines Minecraft-Spielers inklusive Delta-Zähler.
class MinecraftSession {
  const MinecraftSession({
    required this.id,
    required this.serverId,
    required this.world,
    required this.startedAt,
    required this.endedAt,
    required this.durationTicks,
    required this.durationSeconds,
    this.stats = const <String, Map<String, int>>{},
    this.player,
  });

  final String id;
  final String serverId;
  final String world;
  final String startedAt;
  final String endedAt;
  final int durationTicks;
  final int durationSeconds;

  /// Delta-Zähler dieser Session: `{ "minecraft:mined": { ... } }`.
  final Map<String, Map<String, int>> stats;

  /// Nur in der serverweiten Session-Liste gesetzt.
  final MinecraftSessionPlayer? player;

  factory MinecraftSession.fromJson(Map<String, dynamic> json) {
    final rawPlayer = json['player'];
    return MinecraftSession(
      id: json['id'] as String? ?? '',
      serverId: json['serverId'] as String? ?? '',
      world: json['world'] as String? ?? '',
      startedAt: json['startedAt'] as String? ?? '',
      endedAt: json['endedAt'] as String? ?? '',
      durationTicks: (json['durationTicks'] as num?)?.toInt() ?? 0,
      durationSeconds: (json['durationSeconds'] as num?)?.toInt() ?? 0,
      stats: parseMinecraftStats(json['stats']),
      player: rawPlayer is Map<String, dynamic>
          ? MinecraftSessionPlayer.fromJson(rawPlayer)
          : null,
    );
  }

  static List<MinecraftSession> listFromJson(dynamic raw) {
    if (raw is! List) return const <MinecraftSession>[];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(MinecraftSession.fromJson)
        .toList(growable: false);
  }

  /// Alle Delta-Zähler der Session, absteigend nach Wert.
  List<MinecraftStatEntry> get statEntries {
    final entries = <MinecraftStatEntry>[
      for (final category in stats.entries)
        for (final stat in category.value.entries)
          if (stat.value > 0)
            MinecraftStatEntry(
              category: category.key,
              stat: stat.key,
              value: stat.value,
            ),
    ];
    entries.sort((a, b) {
      final byValue = b.value.compareTo(a.value);
      return byValue != 0
          ? byValue
          : '${a.category}:${a.stat}'.compareTo('${b.category}:${b.stat}');
    });
    return entries;
  }

  /// Wichtigste Zähler ohne Spielzeit, für Zusammenfassungen.
  List<MinecraftStatEntry> topEntries({int limit = 3}) {
    return statEntries
        .where((entry) => entry.stat != 'minecraft:play_time')
        .take(limit)
        .toList(growable: false);
  }
}

/// Sessions-Antwort eines Spielers (`GET /minecraft/players/{uuid}/sessions`).
class MinecraftPlayerSessions {
  const MinecraftPlayerSessions({
    this.player,
    this.sessions = const <MinecraftSession>[],
  });

  final MinecraftPlayerInfo? player;
  final List<MinecraftSession> sessions;

  factory MinecraftPlayerSessions.fromJson(Map<String, dynamic> json) {
    final rawPlayer = json['player'];
    return MinecraftPlayerSessions(
      player: rawPlayer is Map<String, dynamic>
          ? MinecraftPlayerInfo.fromJson(rawPlayer)
          : null,
      sessions: MinecraftSession.listFromJson(json['sessions']),
    );
  }

  MinecraftSession? get latest => sessions.isEmpty ? null : sessions.first;
}

/// Ein Advancement aus Katalog + Spielerfortschritt.
class MinecraftAdvancement {
  const MinecraftAdvancement({
    required this.key,
    this.parent,
    this.root,
    this.frame = 'task',
    this.titleKey,
    required this.title,
    this.descriptionKey,
    this.description,
    this.icon,
    this.hidden = false,
    this.done = false,
    this.completedAt,
  });

  final String key;
  final String? parent;
  final String? root;
  final String frame;
  final String? titleKey;
  final String title;
  final String? descriptionKey;
  final String? description;
  final String? icon;
  final bool hidden;
  final bool done;
  final String? completedAt;

  factory MinecraftAdvancement.fromJson(Map<String, dynamic> json) {
    return MinecraftAdvancement(
      key: json['key'] as String? ?? '',
      parent: json['parent'] as String?,
      root: json['root'] as String?,
      frame: json['frame'] as String? ?? 'task',
      titleKey: json['titleKey'] as String?,
      title: json['title'] as String? ?? '',
      descriptionKey: json['descriptionKey'] as String?,
      description: json['description'] as String?,
      icon: json['icon'] as String?,
      hidden: json['hidden'] as bool? ?? false,
      done: json['done'] as bool? ?? false,
      completedAt: json['completedAt'] as String?,
    );
  }

  /// Kategorie-Schlüssel (z. B. `minecraft:story/root` → `story`).
  String get categoryKey {
    final rootKey = root ?? key;
    final path = rootKey.contains(':') ? rootKey.split(':').last : rootKey;
    final first = path.split('/').first;
    return first.isEmpty ? 'other' : first;
  }

  String displayTitle(Map<String, String> translations) {
    final key = titleKey;
    if (key != null) {
      final translated = translations[key];
      if (translated != null && translated.isNotEmpty) return translated;
    }
    return title;
  }

  String? displayDescription(Map<String, String> translations) {
    final key = descriptionKey;
    if (key != null) {
      final translated = translations[key];
      if (translated != null && translated.isNotEmpty) return translated;
    }
    return description;
  }
}

class MinecraftAdvancementProgress {
  const MinecraftAdvancementProgress({
    required this.completed,
    required this.total,
  });

  final int completed;
  final int total;

  factory MinecraftAdvancementProgress.fromJson(Map<String, dynamic> json) {
    return MinecraftAdvancementProgress(
      completed: (json['completed'] as num?)?.toInt() ?? 0,
      total: (json['total'] as num?)?.toInt() ?? 0,
    );
  }
}

class MinecraftAdvancementSummary {
  const MinecraftAdvancementSummary({
    this.completed = 0,
    this.total = 0,
    this.byRoot = const <String, MinecraftAdvancementProgress>{},
  });

  final int completed;
  final int total;
  final Map<String, MinecraftAdvancementProgress> byRoot;

  factory MinecraftAdvancementSummary.fromJson(Map<String, dynamic> json) {
    final rawByRoot = json['byRoot'];
    return MinecraftAdvancementSummary(
      completed: (json['completed'] as num?)?.toInt() ?? 0,
      total: (json['total'] as num?)?.toInt() ?? 0,
      byRoot: rawByRoot is Map<String, dynamic>
          ? <String, MinecraftAdvancementProgress>{
              for (final entry in rawByRoot.entries)
                if (entry.value is Map<String, dynamic>)
                  entry.key: MinecraftAdvancementProgress.fromJson(
                    entry.value as Map<String, dynamic>,
                  ),
            }
          : const <String, MinecraftAdvancementProgress>{},
    );
  }
}

/// Erfolge eines Spielers (`GET /minecraft/players/{uuid}/advancements`).
class MinecraftPlayerAdvancements {
  const MinecraftPlayerAdvancements({
    this.player,
    this.advancements = const <MinecraftAdvancement>[],
    this.summary = const MinecraftAdvancementSummary(),
  });

  final MinecraftPlayerInfo? player;
  final List<MinecraftAdvancement> advancements;
  final MinecraftAdvancementSummary summary;

  factory MinecraftPlayerAdvancements.fromJson(Map<String, dynamic> json) {
    final rawPlayer = json['player'];
    final rawAdvancements = json['advancements'];
    final rawSummary = json['summary'];
    return MinecraftPlayerAdvancements(
      player: rawPlayer is Map<String, dynamic>
          ? MinecraftPlayerInfo.fromJson(rawPlayer)
          : null,
      advancements: rawAdvancements is List
          ? rawAdvancements
                .whereType<Map<String, dynamic>>()
                .map(MinecraftAdvancement.fromJson)
                .toList(growable: false)
          : const <MinecraftAdvancement>[],
      summary: rawSummary is Map<String, dynamic>
          ? MinecraftAdvancementSummary.fromJson(rawSummary)
          : const MinecraftAdvancementSummary(),
    );
  }
}

class MinecraftAdvancementRankingEntry {
  const MinecraftAdvancementRankingEntry({
    required this.rank,
    required this.uuid,
    this.name,
    this.linkedUserId,
    this.avatarUrl,
    this.completedCount = 0,
    this.total = 0,
    this.lastOnlineAt,
  });

  final int rank;
  final String uuid;
  final String? name;
  final String? linkedUserId;
  final String? avatarUrl;
  final int completedCount;
  final int total;

  /// Zeitpunkt der letzten abgeschlossenen Session (serverbezogen).
  final String? lastOnlineAt;

  factory MinecraftAdvancementRankingEntry.fromJson(Map<String, dynamic> json) {
    return MinecraftAdvancementRankingEntry(
      rank: (json['rank'] as num?)?.toInt() ?? 0,
      uuid: json['uuid'] as String? ?? '',
      name: json['name'] as String?,
      linkedUserId: json['linkedUserId'] as String?,
      avatarUrl: json['avatarUrl'] as String?,
      completedCount: (json['completedCount'] as num?)?.toInt() ?? 0,
      total: (json['total'] as num?)?.toInt() ?? 0,
      lastOnlineAt: json['lastOnlineAt'] as String?,
    );
  }

  String get displayName {
    final trimmed = name?.trim();
    return trimmed == null || trimmed.isEmpty ? 'Unbekannt' : trimmed;
  }
}

class MinecraftAdvancementRanking {
  const MinecraftAdvancementRanking({
    this.scope = 'global',
    this.serverId,
    this.catalogSize = 0,
    this.ranking = const <MinecraftAdvancementRankingEntry>[],
    this.generatedAt,
  });

  final String scope;
  final String? serverId;
  final int catalogSize;
  final List<MinecraftAdvancementRankingEntry> ranking;
  final String? generatedAt;

  factory MinecraftAdvancementRanking.fromJson(Map<String, dynamic> json) {
    final rawRanking = json['ranking'];
    return MinecraftAdvancementRanking(
      scope: json['scope'] as String? ?? 'global',
      serverId: json['serverId'] as String?,
      catalogSize: (json['catalogSize'] as num?)?.toInt() ?? 0,
      ranking: rawRanking is List
          ? rawRanking
                .whereType<Map<String, dynamic>>()
                .map(MinecraftAdvancementRankingEntry.fromJson)
                .toList(growable: false)
          : const <MinecraftAdvancementRankingEntry>[],
      generatedAt: json['generatedAt'] as String?,
    );
  }
}

/// Tagesgenauer Aktivitätseintrag aus `GET /minecraft/activity`.
class MinecraftActivityDay {
  const MinecraftActivityDay({
    required this.date,
    required this.durationTicks,
    required this.durationSeconds,
    required this.sessionCount,
    required this.playerCount,
  });

  /// Ziviles Datum (`YYYY-MM-DD`) in der angefragten Zeitzone.
  final String date;
  final int durationTicks;
  final int durationSeconds;
  final int sessionCount;
  final int playerCount;

  factory MinecraftActivityDay.fromJson(Map<String, dynamic> json) {
    return MinecraftActivityDay(
      date: json['date'] as String? ?? '',
      durationTicks: (json['durationTicks'] as num?)?.toInt() ?? 0,
      durationSeconds: (json['durationSeconds'] as num?)?.toInt() ?? 0,
      sessionCount: (json['sessionCount'] as num?)?.toInt() ?? 0,
      playerCount: (json['playerCount'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Zusammenfassung eines Aktivitätszeitraums (`GET /minecraft/activity`).
class MinecraftActivitySummary {
  const MinecraftActivitySummary({
    this.totalDurationTicks = 0,
    this.totalDurationSeconds = 0,
    this.totalSessions = 0,
    this.activeDays = 0,
    this.longestStreakDays = 0,
    this.currentStreakDays = 0,
  });

  final int totalDurationTicks;
  final int totalDurationSeconds;
  final int totalSessions;
  final int activeDays;
  final int longestStreakDays;
  final int currentStreakDays;

  factory MinecraftActivitySummary.fromJson(Map<String, dynamic> json) {
    return MinecraftActivitySummary(
      totalDurationTicks: (json['totalDurationTicks'] as num?)?.toInt() ?? 0,
      totalDurationSeconds:
          (json['totalDurationSeconds'] as num?)?.toInt() ?? 0,
      totalSessions: (json['totalSessions'] as num?)?.toInt() ?? 0,
      activeDays: (json['activeDays'] as num?)?.toInt() ?? 0,
      longestStreakDays: (json['longestStreakDays'] as num?)?.toInt() ?? 0,
      currentStreakDays: (json['currentStreakDays'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Tagesgenaue Spielzeit- und Session-Aktivität (`GET /minecraft/activity`).
class MinecraftActivity {
  const MinecraftActivity({
    this.scope = 'global',
    this.serverId,
    this.world,
    this.playerUuid,
    this.timezone = 'UTC',
    this.days = 180,
    this.startDate = '',
    this.endDate = '',
    this.summary = const MinecraftActivitySummary(),
    this.daily = const <MinecraftActivityDay>[],
    this.generatedAt,
  });

  final String scope;
  final String? serverId;
  final String? world;
  final String? playerUuid;
  final String timezone;
  final int days;
  final String startDate;
  final String endDate;
  final MinecraftActivitySummary summary;
  final List<MinecraftActivityDay> daily;
  final String? generatedAt;

  factory MinecraftActivity.fromJson(Map<String, dynamic> json) {
    final rawSummary = json['summary'];
    final rawDaily = json['daily'];
    return MinecraftActivity(
      scope: json['scope'] as String? ?? 'global',
      serverId: json['serverId'] as String?,
      world: json['world'] as String?,
      playerUuid: json['playerUuid'] as String?,
      timezone: json['timezone'] as String? ?? 'UTC',
      days: (json['days'] as num?)?.toInt() ?? 180,
      startDate: json['startDate'] as String? ?? '',
      endDate: json['endDate'] as String? ?? '',
      summary: rawSummary is Map<String, dynamic>
          ? MinecraftActivitySummary.fromJson(rawSummary)
          : const MinecraftActivitySummary(),
      daily: rawDaily is List
          ? rawDaily
                .whereType<Map<String, dynamic>>()
                .map(MinecraftActivityDay.fromJson)
                .toList(growable: false)
          : const <MinecraftActivityDay>[],
      generatedAt: json['generatedAt'] as String?,
    );
  }
}
