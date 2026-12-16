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

  static const String _nullUuid = '00000000000000000000000000000000';

  factory MinecraftServerStatus.fromJson(Map<String, dynamic> json) {
    final online = json['online'] == true;
    final rawPlayers = json['players'];
    if (rawPlayers is! Map<String, dynamic>) {
      return MinecraftServerStatus(online: online);
    }

    final uuids = <String>{};
    final names = <String>{};
    var realListCount = 0;
    final rawList = rawPlayers['list'];
    if (rawList is List) {
      for (final entry in rawList.whereType<Map<String, dynamic>>()) {
        final uuid = _normalizeUuid(entry['uuid'] as String?);
        final hasRealUuid = uuid != null && uuid != _nullUuid;
        if (hasRealUuid) uuids.add(uuid);
        final name = _normalizeName(
          (entry['name_clean'] ?? entry['name_raw']) as String?,
        );
        if (name != null) names.add(name);
        if (hasRealUuid || (uuid == null && name != null)) {
          realListCount++;
        }
      }
    }

    final rawOnline = (rawPlayers['online'] as num?)?.toInt() ?? 0;
    final effectiveOnline = !online
        ? 0
        : (rawOnline < realListCount ? realListCount : rawOnline);

    return MinecraftServerStatus(
      online: online,
      playersOnline: effectiveOnline,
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
