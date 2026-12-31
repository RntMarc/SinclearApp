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
    'place_not_found' => 'Die gewählte Bowlingbahn wurde nicht gefunden.',
    'photo_not_found' => 'Kein Belegfoto vorhanden.',
    'photo_too_large' => 'Das Foto ist zu groß (maximal 5 MB).',
    'invalid_played_date' => 'Bitte wähle ein gültiges Datum.',
    'invalid_time' => 'Die Uhrzeit muss im Format HH:MM angegeben werden.',
    'invalid_mode' => 'Ungültiger Spielmodus.',
    'invalid_rounds' => 'Bitte trage mindestens eine Runde (max. 20) ein.',
    'invalid_entries' =>
      'Bitte füge jeder Runde mindestens einen Spieler hinzu.',
    'invalid_player_identity' =>
      'Jede Zeile braucht entweder einen Beyond-Nutzer oder einen Gastnamen.',
    'duplicate_player_in_round' =>
      'Ein Beyond-Nutzer darf in derselben Runde nur einmal vorkommen.',
    'invalid_frame_count' => 'Es müssen genau 10 Frames eingegeben werden.',
    'invalid_frame_rolls' ||
    'invalid_frame_pins' ||
    'invalid_roll_symbol' ||
    'invalid_split_indices' => 'Bitte prüfe die eingegebenen Frame-Würfe.',
    'invalid_total_score' => 'Der Endscore muss zwischen 0 und 300 liegen.',
    'invalid_handicap' => 'Das Handicap muss zwischen 0 und 200 liegen.',
    'invalid_compare_users' =>
      'Bitte wähle genau zwei unterschiedliche Spieler zum Vergleichen.',
    _ =>
      error.message?.isNotEmpty == true
          ? error.message!
          : 'Die Anfrage ist fehlgeschlagen.',
  };
}
