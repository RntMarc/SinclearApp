import '../../../core/network/api_client.dart';

/// Übersetzt die Fehlercodes der Spiele-Endpunkte in deutsche Meldungen.
///
/// Einzige Stelle für die Zuordnung (API-Doku `games`); unbekannte Codes
/// fallen auf die Server-Nachricht bzw. eine generische Meldung zurück.
/// Mit [game] `minecraft` werden Minecraft-spezifische Texte verwendet.
String gameErrorMessage(Object error, {String? game}) {
  if (error is! ApiException) {
    return 'Die Anfrage ist fehlgeschlagen. Bitte versuche es erneut.';
  }
  return switch (error.errorCode) {
    'invalid_account_id' => switch (game) {
      'minecraft' =>
        'Bitte gib eine gültige Minecraft-UUID oder einen Spielernamen '
            '(3–16 Zeichen) ein.',
      'siege' =>
        'Bitte gib einen gültigen PC-Ubisoft-Benutzernamen (2–32 Zeichen) '
            'oder eine Profil-UUID ein.',
      _ =>
        'Die Steam-ID ist ungültig. Erlaubt sind SteamID3 (max. 10 Ziffern) '
            'oder SteamID64.',
    },
    'account_not_found' => switch (game) {
      'minecraft' =>
        'Zu dieser UUID bzw. diesem Spielernamen wurde kein Minecraft-Account '
            'gefunden.',
      'siege' =>
        'Zu diesem Ubisoft-Namen bzw. dieser Profil-UUID wurde kein PC-Profil '
            'gefunden.',
      _ => 'Zu dieser Steam-ID wurde kein Profil gefunden.',
    },
    'profile_not_allowed' =>
      'Dieses Profil ist in der aktuellen stats.cc-Sandbox nicht freigeschaltet.',
    'account_already_linked' =>
      'Dieser Account ist bereits mit einem anderen Nutzer verknüpft.',
    'game_api_unavailable' =>
      'Die Spiele-API ist gerade nicht erreichbar. Bitte später erneut '
          'versuchen.',
    'unknown_game' => 'Dieses Spiel wird nicht unterstützt.',
    'game_account_not_found' => 'Für dieses Spiel ist kein Account verknüpft.',
    'invalid_match_id' => 'Die angegebene Match-ID ist ungültig.',
    'match_not_found' => 'Zu diesem Match wurden keine Details gefunden.',
    'missing_user_ids' => 'Es wurden keine Spieler ausgewählt.',
    'too_many_user_ids' => 'Es wurden zu viele Spieler ausgewählt.',
    'user_not_found' => 'Der Nutzer wurde nicht gefunden.',
    'forbidden' => 'Dafür fehlt dir die Berechtigung.',
    _ =>
      error.message?.isNotEmpty == true
          ? error.message!
          : 'Die Anfrage ist fehlgeschlagen.',
  };
}
