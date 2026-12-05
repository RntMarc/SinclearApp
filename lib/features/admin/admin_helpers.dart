import '../../core/network/api_client.dart';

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
    'ssl_required' => 'HTTPS ist erforderlich.',
    _ => describeApiError(error),
  };
}
