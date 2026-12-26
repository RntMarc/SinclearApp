import 'package:material_ui/material_ui.dart';

import '../../core/network/api_client.dart';
import '../../../design/theme/design_theme.dart';
import '../announcements/models/announcement.dart';

/// App-Route des gemeldeten Objekts, sofern sie sich allein aus `objectType`
/// und `objectId` ableiten lässt.
///
/// Für Kommentare, Bewertungen, Chat-Nachrichten, Tickets und Unterkünfte
/// fehlen die Eltern-IDs; dort liefert die Funktion bewusst `null` statt eine
/// kaputte Route zu bauen.
String? adminObjectRoute(String objectType, String objectId) {
  return switch (objectType) {
    'user' => '/kontakte/$objectId',
    'recipe' => '/rezepte/$objectId',
    'explore_place' => '/entdecken/$objectId',
    'travel_trip' => '/reisen/$objectId',
    'calendar_event' => '/kalender/$objectId',
    'feedback_suggestion' => '/feedback/$objectId',
    'story' => '/stories/$objectId',
    _ => null,
  };
}

/// Erlaubte OpenStreetMap-Objekttypen der Admin-API.
const List<String> adminOsmTypes = ['N', 'W', 'R'];

/// Parst eine OSM-ID aus der Admin-Eingabe; `null`, wenn leer oder ungültig.
int? parseAdminOsmId(String raw) {
  final value = int.tryParse(raw.trim());
  if (value == null || value <= 0) return null;
  return value;
}

/// Lesbare Bezeichnung eines OSM-Typs (`N`/`W`/`R`).
String adminOsmTypeLabel(String type) {
  return switch (type) {
    'N' => 'Node (Punkt)',
    'W' => 'Way (Linie/Fläche)',
    'R' => 'Relation (Gebiet)',
    _ => type,
  };
}

/// Lesbare Bezeichnung eines Einreichungs-Status.
String adminSubmissionStatusLabel(String status) {
  return switch (status) {
    'pending' => 'In Prüfung',
    'approved' => 'Freigegeben',
    'rejected' => 'Abgelehnt',
    'transferred' => 'Übernommen',
    _ => status,
  };
}

/// Prüft, ob eine optionale Discord-ID ein gültiger Snowflake (17–20 Ziffern)
/// ist.
bool isValidAdminDiscordId(String raw) {
  return RegExp(r'^\d{17,20}$').hasMatch(raw.trim());
}

/// Einfache Plausibilitätsprüfung für E-Mail-Adressen vor dem API-Aufruf.
bool isValidAdminEmail(String raw) {
  final value = raw.trim();
  if (value.isEmpty || value.length > 191) return false;
  return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value);
}

/// Übersetzt API-Fehler des Admin-Bereichs in verständliche Meldungen.
String adminErrorMessage(Object error) {
  if (error is! ApiException) return describeApiError(error);
  return switch (error.errorCode) {
    'admin_step_up_required' => 'Admin-Bestätigung erforderlich.',
    'unauthorized' ||
    'token_invalid' => 'Sitzung abgelaufen. Bitte neu anmelden.',
    'forbidden' => 'Kein Admin-Zugriff.',
    'invalid_code' => 'Bitte einen 6-stelligen Code eingeben.',
    'invalid_or_expired_code' => 'Code ungültig oder abgelaufen.',
    'too_many_requests' ||
    'too_many_attempts' => 'Zu viele Anfragen. Bitte kurz warten.',
    'status_required' => 'Bitte einen Status wählen.',
    'admin_note_required' => 'Bitte eine Begründung angeben.',
    'invalid_osm_data' => 'OSM-ID oder OSM-Typ ungültig.',
    'submission_not_pending' => 'Diese Einreichung wurde bereits bearbeitet.',
    'submission_not_found' ||
    'request_not_found' => 'Eintrag ist nicht mehr vorhanden.',
    'user_not_found' => 'Nutzer ist nicht mehr vorhanden.',
    'email_required' => 'Bitte eine E-Mail-Adresse angeben.',
    'invalid_email' => 'Bitte eine gültige E-Mail-Adresse angeben.',
    'email_already_exists' => 'Diese E-Mail-Adresse ist bereits vergeben.',
    'invalid_discord_id' =>
      'Die Discord-ID muss aus 17 bis 20 Ziffern bestehen.',
    'discord_id_already_exists' => 'Diese Discord-ID ist bereits verknüpft.',
    'forum_not_found' => 'Forum ist nicht mehr vorhanden.',
    'name_required' => 'Bitte einen Namen angeben.',
    'userId_required' => 'Bitte einen Nutzer auswählen.',
    'already_member' => 'Dieser Nutzer ist bereits Mitglied.',
    'not_member' => 'Dieser Nutzer ist kein Mitglied des Forums.',
    'invalid_image' ||
    'invalid_image_encoding' ||
    'invalid_image_format' => 'Ungültiges Bildformat.',
    'unsupported_image_format' => 'Nur JPEG, PNG und WebP werden unterstützt.',
    'image_too_large' => 'Das Bild ist zu groß (max. 200 KB).',
    'image_dimensions_too_large' =>
      'Das Bild ist zu groß (max. 1000 × 1000 Pixel).',
    'object_not_found' =>
      'Das Objekt gehört nicht zum angegebenen Elternobjekt.',
    'announcement_not_found' => 'Ankündigung ist nicht mehr vorhanden.',
    'title_required' => 'Bitte einen Titel angeben.',
    'title_too_long' => 'Der Titel ist zu lang (max. 120 Zeichen).',
    'text_required' => 'Bitte einen Text angeben.',
    'text_too_long' => 'Der Text ist zu lang (max. 2000 Zeichen).',
    'invalid_severity' => 'Ungültige Schweregrad-Auswahl.',
    'invalid_link_url' =>
      'Der Link muss eine App-Route (/…) oder eine https://-URL sein.',
    'link_url_too_long' => 'Der Link ist zu lang (max. 500 Zeichen).',
    'link_label_too_long' => 'Das Link-Label ist zu lang (max. 60 Zeichen).',
    'invalid_valid_from' || 'invalid_valid_until' => 'Ungültiges Datum.',
    'invalid_validity_window' => '„Gültig bis" muss nach „gültig ab" liegen.',
    'no_fields_to_update' => 'Es gibt keine Änderungen zum Speichern.',
    'ssl_required' => 'HTTPS ist erforderlich.',
    _ => describeApiError(error),
  };
}

/// Oberfläche/Icon zu einem `*Visibility`-Wert (0/1/2).
String adminVisibilityLabel(int value) {
  return switch (value) {
    0 => 'Nur ich',
    1 => 'Alle',
    2 => 'Enge Freunde',
    _ => 'Unbekannt',
  };
}

/// Deutsche Bezeichnung für Social-/Kontaktfelder der Admin-Nutzerdetails.
String adminUserFieldLabel(String key) {
  return switch (key) {
    'unsplashHandle' => 'Unsplash',
    'instagramHandle' => 'Instagram',
    'blueskyHandle' => 'Bluesky',
    'youtubeHandle' => 'YouTube',
    'twitchHandle' => 'Twitch',
    'mastodonHandle' => 'Mastodon',
    'pixelfedHandle' => 'Pixelfed',
    'discordHandle' => 'Discord',
    'fluxerHandle' => 'Fluxer',
    'signalNumber' => 'Signal',
    'whatsappNumber' => 'WhatsApp',
    'matrixUser' => 'Matrix',
    'matrixHomeserver' => 'Matrix-Homeserver',
    _ => key,
  };
}

/// Deutsche Bezeichnung einer `*Visibility`-Einstellung.
String adminVisibilityFieldLabel(String key) {
  final base = key.endsWith('Visibility')
      ? key.substring(0, key.length - 'Visibility'.length)
      : key;
  final label = switch (base) {
    'email' => 'E-Mail',
    'birthday' => 'Geburtstag',
    'discord' => 'Discord',
    'fluxer' => 'Fluxer',
    'matrix' => 'Matrix',
    'signal' => 'Signal',
    'whatsapp' => 'WhatsApp',
    'unsplash' => 'Unsplash',
    'instagram' => 'Instagram',
    'mastodon' => 'Mastodon',
    'pixelfed' => 'Pixelfed',
    'bluesky' => 'Bluesky',
    'youtube' => 'YouTube',
    'twitch' => 'Twitch',
    _ => base,
  };
  return label;
}

/// Deutsche Bezeichnung einer Token-Gruppe der Admin-Nutzerdetails.
String adminTokenGroupLabel(String key) {
  return switch (key) {
    'refresh' => 'Refresh-Tokens',
    'dav' => 'DAV-Tokens',
    'laMetric' => 'LaMetric-Token',
    'mcp' => 'MCP-Schlüssel',
    'pushSubscriptions' => 'Push-Subscriptions',
    _ => key,
  };
}

/// Akzentfarbe eines Ankündigungs-Status.
Color adminAnnouncementStateColor(
  DesignTokens tokens,
  AnnouncementState state,
) {
  return switch (state) {
    AnnouncementState.active => tokens.success,
    AnnouncementState.scheduled => tokens.warning,
    AnnouncementState.expired => tokens.textLow,
    AnnouncementState.inactive => tokens.danger,
  };
}

/// Deutsche Bezeichnung eines Schweregrads.
String adminSeverityLabel(AnnouncementSeverity severity) {
  return switch (severity) {
    AnnouncementSeverity.info => 'Info',
    AnnouncementSeverity.warning => 'Warnung',
    AnnouncementSeverity.critical => 'Kritisch',
  };
}
