/// Live-Status eines Minecraft-Servers, wie ihn ein Status-Anbieter liefert.
///
/// Der Status wird direkt vom Client abgerufen (z. B. über `mcstatus.io`) und
/// nie über die Sinclear-API geleitet. Er enthält bewusst nur die Angaben, die
/// für die Online-Markierung nötig sind.
class MinecraftServerStatus {
  const MinecraftServerStatus({
    required this.online,
    this.playersOnline = 0,
    this.playersMax = 0,
    this.playerUuids = const <String>{},
    this.playerNames = const <String>{},
  });

  final bool online;
  final int playersOnline;
  final int playersMax;

  /// UUIDs der vom Server gemeldeten Spieler (normalisiert, ohne Bindestriche).
  final Set<String> playerUuids;

  /// Namen der vom Server gemeldeten Spieler (klein geschrieben, getrimmt).
  final Set<String> playerNames;

  /// Ob der Spieler im Spieler-Sample des Servers auftaucht.
  ///
  /// Das Sample ist best effort: Viele Server verbergen es oder kürzen es auf
  /// wenige Einträge. Fehlt der Spieler dort, ist er nicht zwingend offline.
  bool isPlayerOnline({String? uuid, String? name}) {
    final normalizedUuid = _normalizeUuid(uuid);
    if (normalizedUuid != null && playerUuids.contains(normalizedUuid)) {
      return true;
    }
    final normalizedName = _normalizeName(name);
    return normalizedName != null && playerNames.contains(normalizedName);
  }

  factory MinecraftServerStatus.fromJson(Map<String, dynamic> json) {
    final rawPlayers = json['players'];
    if (rawPlayers is! Map<String, dynamic>) {
      return MinecraftServerStatus(online: json['online'] == true);
    }

    final uuids = <String>{};
    final names = <String>{};
    final rawList = rawPlayers['list'];
    if (rawList is List) {
      for (final entry in rawList.whereType<Map<String, dynamic>>()) {
        final uuid = _normalizeUuid(entry['uuid'] as String?);
        if (uuid != null) uuids.add(uuid);
        final name = _normalizeName(
          (entry['name_clean'] ?? entry['name_raw']) as String?,
        );
        if (name != null) names.add(name);
      }
    }

    return MinecraftServerStatus(
      online: json['online'] == true,
      playersOnline: (rawPlayers['online'] as num?)?.toInt() ?? 0,
      playersMax: (rawPlayers['max'] as num?)?.toInt() ?? 0,
      playerUuids: uuids,
      playerNames: names,
    );
  }

  static String? _normalizeUuid(String? value) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed.toLowerCase().replaceAll('-', '');
  }

  static String? _normalizeName(String? value) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed.toLowerCase();
  }
}
