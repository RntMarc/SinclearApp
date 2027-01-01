import 'package:material_ui/material_ui.dart';

import '../../features/notifications/models/notification_item.dart';

/// Übersetzt Benachrichtigungstypen in Titel, Text, Icon und Navigationsziel.
///
/// Vertrag (siehe `test/notification_config_test.dart` und die API-Doku des
/// SinclearAPI-MCP, Topic `notifications`): Die API liefert pro
/// Benachrichtigung `type`, `data` sowie servergenerierte Titel/Texte. Diese
/// Klasse bildet `type` und Relation-IDs rein lokal auf deutsche
/// Fallback-Texte und Routen ab — für den Fall, dass die API-Titel/-Texte
/// fehlen (z. B. alte Payloads) und für die Anreicherung nicht nachgeladen
/// werden kann.
///
/// Unterstützte Typen: `forum_reply`, `forum_comment`, `forum_post`,
/// `forum_upvote`, `story_post`, `story_mention`, `direct_message`,
/// `trip_user_added`, `trip_user_added_others`, `trip_event_added`,
/// `trip_event_user_added`, `trip_event_user_added_others`,
/// `trip_event_info_changed`, `trip_event_ticket_added`,
/// `trip_ticket_added`, `trip_accommodation_added`,
/// `trip_subscription_added`, `trip_info_changed`,
/// `standalone_event_user_added`, `standalone_event_user_added_others`,
/// `standalone_event_info_changed`, `standalone_event_ticket_added`,
/// die Rollen-Typen (`trip_leader_*`, `standalone_event_leader_*`) und
/// Konversions-Typen (`standalone_event_converted_to_trip`,
/// `trip_event_converted_to_standalone`) sowie die Umfrage-Typen
/// `poll_invite`, `poll_counter_proposal`, `poll_finalized`,
/// `poll_deadline_reminder` sowie der nicht abschaltbare Admin-Typ
/// `announcement`
/// (siehe API-Doku). Unbekannte Typen liefern generische Standardwerte,
/// `route` gibt dann `null` zurück (Aufrufer öffnet die Inbox bzw. bis zu
/// deren Umsetzung `/home`).
class NotificationTypeLabel {
  const NotificationTypeLabel._();

  static const _tripTypes = {
    'trip_user_added',
    'trip_user_added_others',
    'trip_event_added',
    'trip_event_user_added',
    'trip_event_user_added_others',
    'trip_event_info_changed',
    'trip_event_ticket_added',
    'trip_ticket_added',
    'trip_accommodation_added',
    'trip_subscription_added',
    'trip_info_changed',
    'trip_leader_appointed',
    'trip_leader_appointed_others',
    'trip_leader_removed',
    'trip_leader_removed_others',
    // Konversion trägt die Ziel-Reise als `trip`-Relation.
    'standalone_event_converted_to_trip',
  };

  static const _standaloneEventTypes = {
    'standalone_event_user_added',
    'standalone_event_user_added_others',
    'standalone_event_info_changed',
    'standalone_event_ticket_added',
    'standalone_event_leader_appointed',
    'standalone_event_leader_appointed_others',
    'standalone_event_leader_removed',
    'standalone_event_leader_removed_others',
    // Konversion trägt das gelöste Event als `event`-Relation.
    'trip_event_converted_to_standalone',
  };

  static const _pollTypes = {
    'poll_invite',
    'poll_counter_proposal',
    'poll_finalized',
    'poll_deadline_reminder',
  };

  /// Planungs-Typen (`trip_planning_*`). Sie tragen die `trip`-Relation, liegen
  /// aber nicht unter `/reisen/{id}` (operativ, 403), sondern unter
  /// `/reisen/planung/{id}`.
  static const _planningTypes = {
    'trip_planning_invite',
    'trip_planning_response',
    'trip_planning_finalized',
    'trip_planning_activated',
  };

  /// Liefert die deutsche Route für eine Benachrichtigung, aufgebaut aus
  /// den Relation-IDs in [data]. `null`, wenn der Typ unbekannt ist oder
  /// Pflicht-Relationen fehlen.
  static String? route(String type, List<NotificationRelation> data) {
    return switch (type) {
      'forum_reply' ||
      'forum_comment' ||
      'forum_post' ||
      'forum_upvote' => _forumRoute(data),
      'story_post' || 'story_mention' => _storyRoute(data),
      'direct_message' => _directMessageRoute(data),
      'announcement' => _announcementRoute(data),
      'license_plate_found' => _licensePlateFoundRoute(data),
      'license_plate_daily_digest' => '/arcade/kennzeichensammler',
      'bowling_match_added' => _bowlingMatchRoute(data),
      'color_hunt_invite' || 'color_hunt_ended' => _colorHuntRoute(data),
      'doomlings_invite' ||
      'doomlings_your_turn' ||
      'doomlings_match_ended' => _doomlingsMatchRoute(data),
      'doomlings_tabletop_added' => '/karriere/doomlings',
      _ when _tripTypes.contains(type) => _tripRoute(data),
      _ when _standaloneEventTypes.contains(type) => _standaloneEventRoute(
        data,
      ),
      _ when _pollTypes.contains(type) => _pollRoute(data),
      _ when _planningTypes.contains(type) => _planningRoute(data),
      _ => null,
    };
  }

  /// Lokaler Fallback-Titel für die Benachrichtigung (spiegelt die
  /// API-generierten Titel, siehe API-Doku `notifications/types`).
  static String title(String type) {
    return switch (type) {
      'forum_reply' => 'Neue Antwort auf deinen Kommentar',
      'forum_comment' => 'Neuer Kommentar zu deinem Beitrag',
      'forum_post' => 'Neuer Beitrag im Forum',
      'forum_upvote' => 'Neue Bewertung',
      'story_post' => 'Neue Story',
      'story_mention' => 'Du wurdest in einer Story erwähnt',
      'direct_message' => 'Neue Nachricht',
      'announcement' => 'Neue Ankündigung',
      'license_plate_found' => 'Neues Kennzeichen gesichtet',
      'license_plate_daily_digest' => 'Tageszusammenfassung Kennzeichensammler',
      'bowling_match_added' => 'Neues Bowling-Match',
      'color_hunt_invite' => 'Einladung zu Color Hunt',
      'color_hunt_ended' => 'Color Hunt beendet',
      'doomlings_invite' => 'Einladung zu Doomlings',
      'doomlings_your_turn' => 'Du bist dran in Doomlings!',
      'doomlings_match_ended' => 'Doomlings-Partie beendet',
      'doomlings_tabletop_added' => 'Neue Doomlings-Tischrunde',
      'trip_user_added' => 'Du wurdest zu einer Reise hinzugefügt',
      'trip_user_added_others' => 'Neuer Teilnehmer auf der Reise',
      'trip_event_added' => 'Neues Event auf der Reise',
      'trip_event_user_added' => 'Du wurdest zu einem Event hinzugefügt',
      'trip_event_user_added_others' => 'Neuer Teilnehmer beim Event',
      'trip_event_info_changed' => 'Event-Informationen geändert',
      'trip_event_ticket_added' => 'Neues Ticket für das Event',
      'trip_ticket_added' => 'Neues Ticket für die Reise',
      'trip_accommodation_added' => 'Hotel-Zuweisung',
      'trip_subscription_added' => 'Neues Abo verknüpft',
      'trip_info_changed' => 'Reise-Informationen geändert',
      'standalone_event_user_added' => 'Du wurdest zu einem Event hinzugefügt',
      'standalone_event_user_added_others' => 'Neuer Teilnehmer beim Event',
      'standalone_event_info_changed' => 'Event-Informationen geändert',
      'standalone_event_ticket_added' => 'Neues Ticket für das Event',
      'trip_leader_appointed' => 'Du bist jetzt Reiseleiter',
      'trip_leader_appointed_others' => 'Neuer Reiseleiter auf der Reise',
      'trip_leader_removed' => 'Du bist nicht mehr Reiseleiter',
      'trip_leader_removed_others' => 'Reiseleiter geändert',
      'standalone_event_leader_appointed' => 'Du bist jetzt Veranstalter',
      'standalone_event_leader_appointed_others' =>
        'Neuer Veranstalter beim Event',
      'standalone_event_leader_removed' => 'Du bist nicht mehr Veranstalter',
      'standalone_event_leader_removed_others' => 'Veranstalter geändert',
      'standalone_event_converted_to_trip' =>
        'Event wurde zu einer Reise hinzugefügt',
      'trip_event_converted_to_standalone' =>
        'Event wurde von der Reise gelöst',
      // Vereinheitlichte Preference-Schlüssel (nur Einstellungen): gelten
      // für Reise-Events und eigenständige Events gleichermaßen.
      'event_user_added' => 'Du wurdest zu einem Event hinzugefügt',
      'event_user_added_others' => 'Neuer Teilnehmer beim Event',
      'event_info_changed' => 'Event-Informationen geändert',
      'event_ticket_added' => 'Neues Ticket für das Event',
      'trip_leader_changed' => 'Reiseleiter-Rolle geändert',
      'trip_leader_changed_others' => 'Rollen anderer Reise-Teilnehmer',
      'event_leader_changed' => 'Veranstalter-Rolle geändert',
      'event_leader_changed_others' => 'Rollen anderer Event-Teilnehmer',
      'event_converted' => 'Event-Konvertierung',
      'poll_invite' => 'Neue Umfrage-Einladung',
      'poll_counter_proposal' => 'Neuer Gegenvorschlag',
      'poll_finalized' => 'Umfrage aktualisiert',
      'poll_deadline_reminder' => 'Erinnerung: Umfrage endet bald',
      'trip_planning_invite' => 'Einladung zur Reiseplanung',
      'trip_planning_response' => 'Rückmeldung zur Reiseplanung',
      'trip_planning_finalized' => 'Festlegung in der Reiseplanung',
      'trip_planning_activated' => 'Reiseplanung abgeschlossen',
      _ => 'Neue Mitteilung',
    };
  }

  /// Generalisierter Anzeigetext, der ohne Nachladen weiterer Daten
  /// auskommt — Fallback, wenn weder API-Text vorliegt noch die
  /// Anreicherung über die API gelingt.
  static String fallbackBody(String type) {
    return switch (type) {
      'forum_reply' => 'Jemand hat auf deinen Kommentar geantwortet.',
      'forum_comment' => 'Jemand hat deinen Beitrag kommentiert.',
      'forum_post' => 'Jemand hat einen neuen Beitrag im Forum veröffentlicht.',
      'forum_upvote' => 'Jemand hat deinen Beitrag positiv bewertet.',
      'story_post' => 'Jemand hat eine neue Story veröffentlicht.',
      'story_mention' => 'Jemand hat dich in einer Story erwähnt.',
      'direct_message' => 'Du hast eine neue Nachricht.',
      'announcement' => 'Es gibt eine neue Ankündigung der Administration.',
      'license_plate_found' => 'Jemand hat ein neues Kennzeichen gesammelt.',
      'license_plate_daily_digest' =>
        'Neue Kennzeichen wurden heute gesammelt.',
      'bowling_match_added' => 'Du wurdest in einem Bowling-Match eingetragen.',
      'color_hunt_invite' => 'Du wurdest zu einer Color-Hunt-Runde eingeladen.',
      'color_hunt_ended' =>
        'Eine Color-Hunt-Runde ist beendet — alle Boards sind freigeschaltet.',
      'doomlings_invite' => 'Du wurdest zu einer Doomlings-Partie eingeladen.',
      'doomlings_your_turn' =>
        'Deine Mitspieler warten auf deinen nächsten Zug.',
      'doomlings_match_ended' =>
        'Die Welt ist untergegangen – schau dir den Endstand an.',
      'doomlings_tabletop_added' =>
        'Du wurdest in einer Doomlings-Tischrunde eingetragen.',
      'trip_user_added' => 'Du wurdest zu einer Reise hinzugefügt.',
      'trip_user_added_others' =>
        'Ein neuer Teilnehmer wurde zur Reise hinzugefügt.',
      'trip_event_added' => 'Ein neues Event wurde zur Reise hinzugefügt.',
      'trip_event_user_added' => 'Du wurdest zu einem Event hinzugefügt.',
      'trip_event_user_added_others' =>
        'Ein neuer Teilnehmer wurde zum Event hinzugefügt.',
      'trip_event_info_changed' => 'Die Event-Informationen wurden geändert.',
      'trip_event_ticket_added' =>
        'Ein neues Ticket wurde zum Event hinzugefügt.',
      'trip_ticket_added' => 'Ein neues Ticket wurde zur Reise hinzugefügt.',
      'trip_accommodation_added' => 'Dir wurde ein Hotel zugewiesen.',
      'trip_subscription_added' => 'Ein Abo wurde mit der Reise verknüpft.',
      'trip_info_changed' => 'Die Reise-Informationen wurden geändert.',
      'standalone_event_user_added' => 'Du wurdest zu einem Event hinzugefügt.',
      'standalone_event_user_added_others' =>
        'Ein neuer Teilnehmer wurde zum Event hinzugefügt.',
      'standalone_event_info_changed' =>
        'Die Event-Informationen wurden geändert.',
      'standalone_event_ticket_added' =>
        'Ein neues Ticket wurde zum Event hinzugefügt.',
      'trip_leader_appointed' => 'Du bist jetzt Reiseleiter der Reise.',
      'trip_leader_appointed_others' =>
        'Ein Teilnehmer wurde zum Reiseleiter ernannt.',
      'trip_leader_removed' => 'Du bist nicht mehr Reiseleiter der Reise.',
      'trip_leader_removed_others' => 'Ein Reiseleiter wurde geändert.',
      'standalone_event_leader_appointed' =>
        'Du bist jetzt Veranstalter des Events.',
      'standalone_event_leader_appointed_others' =>
        'Ein Teilnehmer wurde zum Veranstalter ernannt.',
      'standalone_event_leader_removed' =>
        'Du bist nicht mehr Veranstalter des Events.',
      'standalone_event_leader_removed_others' =>
        'Ein Veranstalter wurde geändert.',
      'standalone_event_converted_to_trip' =>
        'Ein Event wurde zu einer Reise hinzugefügt.',
      'trip_event_converted_to_standalone' =>
        'Ein Event wurde von der Reise gelöst.',
      'poll_invite' => 'Du wurdest zu einer Umfrage eingeladen.',
      'poll_counter_proposal' =>
        'Zu einer Terminfindung wurde ein neuer Gegenvorschlag abgegeben.',
      'poll_finalized' => 'Eine Umfrage wurde aktualisiert.',
      'poll_deadline_reminder' => 'Eine Umfrage endet bald.',
      'trip_planning_invite' => 'Du wurdest zu einer Reiseplanung eingeladen.',
      'trip_planning_response' =>
        'Ein Planungsmitglied hat sich zurückgemeldet.',
      'trip_planning_finalized' =>
        'In der Reiseplanung wurde etwas festgelegt.',
      'trip_planning_activated' => 'Die Reiseplanung wurde abgeschlossen.',
      _ => 'Du hast eine neue Benachrichtigung.',
    };
  }

  /// Icon für die Benachrichtigung.
  static IconData icon(String type) {
    return switch (type) {
      'forum_reply' ||
      'forum_comment' ||
      'forum_post' ||
      'forum_upvote' => Icons.forum_rounded,
      'story_post' => Icons.auto_stories_rounded,
      'story_mention' => Icons.alternate_email_rounded,
      'direct_message' => Icons.chat_rounded,
      'announcement' => Icons.campaign_rounded,
      'trip_user_added' ||
      'trip_user_added_others' ||
      'trip_info_changed' => Icons.card_travel,
      'trip_event_added' ||
      'trip_event_user_added' ||
      'trip_event_user_added_others' => Icons.event,
      'trip_event_info_changed' ||
      'standalone_event_info_changed' => Icons.info_outline,
      'trip_event_ticket_added' ||
      'trip_ticket_added' ||
      'standalone_event_ticket_added' => Icons.confirmation_num,
      'trip_accommodation_added' => Icons.hotel,
      'trip_subscription_added' => Icons.receipt_long,
      'standalone_event_user_added' ||
      'standalone_event_user_added_others' => Icons.event,
      'standalone_event_leader_appointed' ||
      'standalone_event_leader_appointed_others' ||
      'standalone_event_leader_removed' ||
      'standalone_event_leader_removed_others' => Icons.event,
      'trip_leader_appointed' ||
      'trip_leader_appointed_others' ||
      'trip_leader_removed' ||
      'trip_leader_removed_others' => Icons.card_travel,
      'standalone_event_converted_to_trip' ||
      'trip_event_converted_to_standalone' => Icons.swap_horiz_rounded,
      'event_user_added' || 'event_user_added_others' => Icons.event,
      'event_info_changed' => Icons.info_outline,
      'event_ticket_added' => Icons.confirmation_num,
      'trip_leader_changed' ||
      'trip_leader_changed_others' => Icons.card_travel,
      'event_leader_changed' || 'event_leader_changed_others' => Icons.event,
      'event_converted' => Icons.swap_horiz_rounded,
      'poll_invite' ||
      'poll_counter_proposal' ||
      'poll_finalized' => Icons.poll_rounded,
      'poll_deadline_reminder' => Icons.alarm_rounded,
      'bowling_match_added' => Icons.sports_rounded,
      'color_hunt_invite' || 'color_hunt_ended' => Icons.palette_rounded,
      'doomlings_invite' ||
      'doomlings_your_turn' ||
      'doomlings_match_ended' ||
      'doomlings_tabletop_added' => Icons.style_rounded,
      'trip_planning_invite' ||
      'trip_planning_response' ||
      'trip_planning_finalized' ||
      'trip_planning_activated' => Icons.groups_rounded,
      _ => Icons.notifications_rounded,
    };
  }

  /// `/forum/{parent_forum}/beitrag/{parent_post}` — beide Relationen sind
  /// laut API-Doku bei `forum_reply` und `forum_comment` Pflicht; ohne sie
  /// ist das Ziel nicht bestimmbar.
  static String? _forumRoute(List<NotificationRelation> data) {
    final forumId = _identifierFor(data, 'parent_forum');
    final postId = _identifierFor(data, 'parent_post');
    if (forumId == null || postId == null) return null;
    return '/forum/$forumId/beitrag/$postId';
  }

  /// `/stories/{story}` — die Story-ID ist laut API-Doku bei `story_post`
  /// Pflicht; ohne sie ist das Ziel nicht bestimmbar.
  static String? _storyRoute(List<NotificationRelation> data) {
    final storyId = _identifierFor(data, 'story');
    if (storyId == null) return null;
    return '/stories/$storyId';
  }

  /// `/home?ankuendigung={announcement}` — die Ankündigungs-ID ist bei
  /// `announcement` Pflicht. Das Dashboard-Widget öffnet damit direkt die
  /// Detailansicht der Meldung.
  static String? _announcementRoute(List<NotificationRelation> data) {
    final announcementId = _identifierFor(data, 'announcement');
    if (announcementId == null) return null;
    return '/home?ankuendigung=$announcementId';
  }

  /// `/chat/{conversation}` — die Konversations-ID ist bei
  /// `direct_message` Pflicht; ohne sie ist das Ziel nicht bestimmbar.
  static String? _directMessageRoute(List<NotificationRelation> data) {
    final conversationId = _identifierFor(data, 'conversation');
    if (conversationId == null) return null;
    return '/chat/$conversationId';
  }

  /// `/karriere/bowling/match/{match}` — ohne Match-ID Fallback auf die Übersicht.
  static String _bowlingMatchRoute(List<NotificationRelation> data) {
    final matchId = _identifierFor(data, 'match');
    if (matchId == null) return '/karriere/bowling';
    return '/karriere/bowling/match/$matchId';
  }

  /// `/arcade/color-hunt/{roundId}` — ohne Runden-ID Fallback auf die Übersicht.
  static String _colorHuntRoute(List<NotificationRelation> data) {
    final roundId = _identifierFor(data, 'color_hunt_round');
    if (roundId == null) return '/arcade/color-hunt';
    return '/arcade/color-hunt/$roundId';
  }

  /// `/arcade/doomlings/matches/{matchId}` — ohne Match-ID Fallback auf Hub.
  static String _doomlingsMatchRoute(List<NotificationRelation> data) {
    final matchId = _identifierFor(data, 'doomlings_match');
    if (matchId == null) return '/arcade/doomlings';
    return '/arcade/doomlings/matches/$matchId';
  }

  /// `/reisen/{trip}` — die Trip-ID ist bei allen `trip_*`-Typen Pflicht.
  static String? _tripRoute(List<NotificationRelation> data) {
    final tripId = _identifierFor(data, 'trip');
    if (tripId == null) return null;
    return '/reisen/$tripId';
  }

  /// `/reisen/einzelevent/{event}` — die Event-ID ist bei allen
  /// `standalone_event_*`-Typen Pflicht.
  static String? _standaloneEventRoute(List<NotificationRelation> data) {
    final eventId = _identifierFor(data, 'event');
    if (eventId == null) return null;
    return '/reisen/einzelevent/$eventId';
  }

  /// `/umfragen/{poll}` — die Poll-ID ist bei allen `poll_*`-Typen Pflicht.
  static String? _pollRoute(List<NotificationRelation> data) {
    final pollId = _identifierFor(data, 'poll');
    if (pollId == null) return null;
    return '/umfragen/$pollId';
  }

  /// `/reisen/planung/{trip}` — die Trip-ID ist bei allen Planungs-Typen
  /// Pflicht. Bewusst nicht `/reisen/{trip}`: Operative Reise-Endpunkte sind
  /// für reine Planungsmitglieder gesperrt.
  static String? _planningRoute(List<NotificationRelation> data) {
    final tripId = _identifierFor(data, 'trip');
    if (tripId == null) return null;
    return '/reisen/planung/$tripId';
  }

  static String? _licensePlateFoundRoute(List<NotificationRelation> data) {
    final plateId = _identifierFor(data, 'plate');
    if (plateId == null) return '/arcade/kennzeichensammler';
    return '/arcade/kennzeichensammler/plate/$plateId';
  }

  /// Kategorie für die Gruppierung im Einstellungen-Screen. `null` für
  /// unbekannte Typen — unbekannte Typen werden nicht angezeigt.
  ///
  /// Arbeitet auf den **Preference-Schlüsseln** des Preferences-Endpoints
  /// (`GET/PUT /notifications/preferences`). Event-Benachrichtigungen werden
  /// dort vereinheitlicht: die internen Reise-/Standalone-Varianten
  /// (`standalone_event_*`, `trip_event_*`) tauchen in den Präferenzen nicht
  /// auf, sondern nur die gemeinsamen Schlüssel `event_user_added`,
  /// `event_user_added_others`, `event_ticket_added` und `event_info_changed`.
  static String? category(String type) {
    return switch (type) {
      'forum_reply' ||
      'forum_comment' ||
      'forum_post' ||
      'forum_upvote' => 'Forum',
      'story_post' || 'story_mention' => 'Stories',
      'direct_message' => 'Chat',
      'trip_user_added' ||
      'trip_user_added_others' ||
      'trip_info_changed' ||
      'trip_event_added' ||
      'trip_leader_changed' ||
      'trip_leader_changed_others' ||
      'trip_planning_invite' ||
      'trip_planning_response' ||
      'trip_planning_finalized' ||
      'trip_planning_activated' => 'Reisen',
      'event_user_added' ||
      'event_user_added_others' ||
      'event_info_changed' ||
      'event_leader_changed' ||
      'event_leader_changed_others' ||
      'event_converted' => 'Events',
      'trip_ticket_added' || 'event_ticket_added' => 'Tickets',
      'trip_accommodation_added' => 'Unterkunft',
      'trip_subscription_added' => 'Abos',
      'poll_invite' ||
      'poll_counter_proposal' ||
      'poll_finalized' ||
      'poll_deadline_reminder' => 'Umfragen',
      _ => null,
    };
  }

  /// Schlüssel der Denylist (`customData`) für `custom`-fähige Typen —
  /// deterministisch laut API-Doku `notifications`: `forumIds` bei den
  /// Forum-Typen, `userIds` bei `story_post`. `null` für alle anderen.
  static String? customDataKey(String type) {
    return switch (type) {
      'forum_reply' || 'forum_comment' || 'forum_post' => 'forumIds',
      'story_post' || 'story_mention' => 'userIds',
      'direct_message' => 'userIds',
      'poll_invite' ||
      'poll_counter_proposal' ||
      'poll_finalized' ||
      'poll_deadline_reminder' => 'pollIds',
      _ => null,
    };
  }

  static String? _identifierFor(
    List<NotificationRelation> data,
    String relation,
  ) {
    for (final entry in data) {
      if (entry.relation == relation && entry.identifier.isNotEmpty) {
        return entry.identifier;
      }
    }
    return null;
  }
}
