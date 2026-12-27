// ignore_for_file: prefer_initializing_formals

import 'dart:convert';
import 'dart:developer' as developer;

import '../../../core/config/notification_config.dart';
import '../../../core/notifications/local_notification_helper.dart';
import '../../announcements/models/announcement.dart';
import '../../announcements/services/announcement_service.dart';
import '../../forum/services/forum_service.dart';
import '../../polls/services/polls_service.dart';
import '../../user/services/user_service.dart';
import '../models/notification_item.dart';

/// Deterministische, prozessübergreifend stabile Android-Notification-ID
/// aus der Notification-UUID (FNV-1a 32 Bit, >= 0).
///
/// `String.hashCode` ist in Dart nicht über Isolates/Prozesse hinweg stabil —
/// dieselbe UUID würde in Main-Isolate und Background-Isolate sonst zwei
/// verschiedene Android-Notification-IDs erzeugen.
int localNotificationId(String id) {
  var hash = 0x811c9dc5;
  for (final unit in id.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xffffffff;
  }
  return hash & 0x7fffffff;
}

/// Vollständig aufbereiteter Inhalt einer Benachrichtigung: bereit zur
/// Anzeige und zur Navigation. [route] ist `null`, wenn kein Ziel bestimmt
/// werden kann (Aufrufer nutzt dann den Inbox- bzw. `/home`-Fallback).
class ResolvedNotificationContent {
  final String title;
  final String body;
  final String? route;

  const ResolvedNotificationContent({
    required this.title,
    required this.body,
    required this.route,
  });
}

/// Bereitet eine rohe [NotificationItem] für die Anzeige auf.
///
/// Ablauf pro Benachrichtigung:
/// 1. Liefert die API `title` und `text` mit (Regelfall), werden sie direkt
///    verwendet — kein Extra-Aufruf gegen die API.
/// 2. Fehlen sie, erzeugt der Client den Inhalt lokal: Deep-Link aus den
///    Relation-IDs (siehe [NotificationTypeLabel]) und Anzeigetext durch
///    Nachladen der referenzierten Ressourcen (z. B. „Tom hat auf deinen
///    Kommentar unter dem Post „X“ geantwortet“).
/// 3. Schlägt das Nachladen fehl (offline, gelöschtes Objekt, …), greifen
///    die generalisierten Texte von [NotificationTypeLabel] (Fallback).
///
/// Neue Benachrichtigungstypen werden hier (lokale Anreicherung) und in
/// [NotificationTypeLabel] (Fallback-Texte, Icon, Route) ergänzt.
class NotificationContentResolver {
  final UserService _user;
  final ForumService _forum;
  final PollsService _polls;
  final AnnouncementService _announcements;

  NotificationContentResolver({
    required UserService user,
    required ForumService forum,
    required PollsService polls,
    required AnnouncementService announcements,
  }) : _user = user,
       _forum = forum,
       _polls = polls,
       _announcements = announcements;

  /// Bereitet [item] vollständig auf. Wirft nie — bei Fehlern wird auf
  /// die generalisierten Fallback-Texte zurückgefallen.
  Future<ResolvedNotificationContent> resolve(NotificationItem item) async {
    final route = NotificationTypeLabel.route(item.type, item.data);
    if (item.hasApiContent) {
      return ResolvedNotificationContent(
        title: item.title!,
        body: item.text!,
        route: route,
      );
    }
    return switch (item.type) {
      'forum_reply' => _resolveForumReply(item, route),
      'forum_comment' => _resolveForumComment(item, route),
      'forum_post' => _resolveForumPost(item, route),
      'forum_upvote' => _resolveForumUpvote(item, route),
      'story_post' => _resolveStoryPost(item, route),
      'story_mention' => _resolveStoryMention(item, route),
      'direct_message' => _resolveDirectMessage(item, route),
      'announcement' => _resolveAnnouncement(item, route),
      'poll_invite' => _resolvePollInvite(item, route),
      'poll_counter_proposal' => _resolvePollCounterProposal(item, route),
      'poll_finalized' => _resolvePollFinalized(item, route),
      'poll_deadline_reminder' => _resolvePollDeadlineReminder(item, route),
      'trip_leader_appointed' ||
      'trip_leader_appointed_others' ||
      'trip_leader_removed' ||
      'trip_leader_removed_others' ||
      'standalone_event_leader_appointed' ||
      'standalone_event_leader_appointed_others' ||
      'standalone_event_leader_removed' ||
      'standalone_event_leader_removed_others' => _resolveLeaderChange(
        item,
        route,
      ),
      'standalone_event_converted_to_trip' ||
      'trip_event_converted_to_standalone' => _resolveEventConversion(
        item,
        route,
      ),
      _ => _fallback(item.type, route),
    };
  }

  /// Zeigt die Benachrichtigung als lokale System-Benachrichtigung an.
  ///
  /// Das Tap-Payload enthält die komplette Benachrichtigung als JSON,
  /// damit der Tap-Handler daraus Zielroute und `markRead`-ID
  /// rekonstruieren kann.
  Future<void> showLocal(NotificationItem item) async {
    try {
      final content = await resolve(item);
      await LocalNotificationHelper.show(
        id: localNotificationId(item.id),
        title: content.title,
        body: content.body,
        payload: jsonEncode(item.toJson()),
      );
    } catch (e, st) {
      developer.log(
        'Lokale Anzeige der Benachrichtigung fehlgeschlagen',
        error: e,
        stackTrace: st,
        name: 'notification_content',
      );
    }
  }

  /// `forum_reply`: „{Autor} hat auf deinen Kommentar unter dem Post
  /// „{Post}“ geantwortet“ — Autor und Post-Text werden nachgeladen,
  /// fehlende Teile fallen auf die generalisierte Form zurück.
  Future<ResolvedNotificationContent> _resolveForumReply(
    NotificationItem item,
    String? route,
  ) async {
    final authorId = item.identifierFor('reply_author');
    final forumId = item.identifierFor('parent_forum');
    final postId = item.identifierFor('parent_post');

    final results = await Future.wait([
      _attempt('reply_author', () async {
        if (authorId == null) return null;
        return (await _user.get(authorId)).base.displayName;
      }),
      _attempt('parent_post', () async {
        if (forumId == null || postId == null) return null;
        return (await _forum.getPost(forumId, postId)).text;
      }),
    ]);

    final authorName = results[0];
    final postSnippet = switch (results[1]) {
      final text? => _snippet(text),
      null => null,
    };

    // Nichts nachladbar: generalisierter Fallback-Text (identisch mit der
    // API-Formulierung), statt einer selbst zusammengesetzten Variante.
    if (authorName == null && postSnippet == null) {
      return _fallback(item.type, route);
    }

    final author = authorName == null || authorName.isEmpty
        ? 'Jemand'
        : authorName;
    final postPart = postSnippet == null
        ? ''
        : ' unter dem Post „$postSnippet“';

    return ResolvedNotificationContent(
      title: NotificationTypeLabel.title(item.type),
      body: '$author hat auf deinen Kommentar$postPart geantwortet',
      route: route,
    );
  }

  /// `forum_comment`: „{Autor} hat deinen Beitrag kommentiert“ — der Autor
  /// wird nachgeladen; schlägt das fehl, greift der generalisierte
  /// Fallback-Text.
  Future<ResolvedNotificationContent> _resolveForumComment(
    NotificationItem item,
    String? route,
  ) async {
    final authorId = item.identifierFor('comment_author');
    final authorName = await _attempt('comment_author', () async {
      if (authorId == null) return null;
      return (await _user.get(authorId)).base.displayName;
    });

    if (authorName == null || authorName.isEmpty) {
      return _fallback(item.type, route);
    }

    return ResolvedNotificationContent(
      title: NotificationTypeLabel.title(item.type),
      body: '$authorName hat deinen Beitrag kommentiert',
      route: route,
    );
  }

  /// `forum_post`: „{Autor} hat einen neuen Beitrag im Forum veröffentlicht"
  /// — der Autor wird nachgeladen; schlägt das fehl, greift der
  /// generalisierte Fallback-Text.
  Future<ResolvedNotificationContent> _resolveForumPost(
    NotificationItem item,
    String? route,
  ) async {
    final authorId = item.identifierFor('post_author');
    final authorName = await _attempt('post_author', () async {
      if (authorId == null) return null;
      return (await _user.get(authorId)).base.displayName;
    });

    if (authorName == null || authorName.isEmpty) {
      return _fallback(item.type, route);
    }

    return ResolvedNotificationContent(
      title: NotificationTypeLabel.title(item.type),
      body: '$authorName hat einen neuen Beitrag im Forum veröffentlicht',
      route: route,
    );
  }

  /// `forum_upvote`: „{Voter} hat deinen Beitrag „{Vorschau}“ positiv
  /// bewertet" — Voter und Post-Text werden nachgeladen; fehlende Teile
  /// fallen auf die generalisierte Form zurück.
  Future<ResolvedNotificationContent> _resolveForumUpvote(
    NotificationItem item,
    String? route,
  ) async {
    final voterId = item.identifierFor('voter');
    final forumId = item.identifierFor('parent_forum');
    final postId = item.identifierFor('parent_post');

    final results = await Future.wait([
      _attempt('voter', () async {
        if (voterId == null) return null;
        return (await _user.get(voterId)).base.displayName;
      }),
      _attempt('parent_post', () async {
        if (forumId == null || postId == null) return null;
        return (await _forum.getPost(forumId, postId)).text;
      }),
    ]);

    final voterName = results[0];
    final postSnippet = switch (results[1]) {
      final text? => _snippet(text),
      null => null,
    };

    if (voterName == null && postSnippet == null) {
      return _fallback(item.type, route);
    }

    final voter = voterName == null || voterName.isEmpty ? 'Jemand' : voterName;
    final postPart = postSnippet == null ? '' : ' \u201e$postSnippet\u201c';

    return ResolvedNotificationContent(
      title: NotificationTypeLabel.title(item.type),
      body: '$voter hat deinen Beitrag$postPart positiv bewertet',
      route: route,
    );
  }

  /// `story_post`: „{Autor} hat eine neue Story veröffentlicht" — der Autor
  /// wird nachgeladen; schlägt das fehl, greift der generalisierte
  /// Fallback-Text.
  Future<ResolvedNotificationContent> _resolveStoryPost(
    NotificationItem item,
    String? route,
  ) async {
    final authorId = item.identifierFor('story_author');
    final authorName = await _attempt('story_author', () async {
      if (authorId == null) return null;
      return (await _user.get(authorId)).base.displayName;
    });

    if (authorName == null || authorName.isEmpty) {
      return _fallback(item.type, route);
    }

    return ResolvedNotificationContent(
      title: NotificationTypeLabel.title(item.type),
      body: '$authorName hat eine neue Story veröffentlicht',
      route: route,
    );
  }

  /// `story_mention`: „{Autor} hat dich in einer Story erwähnt." — der Autor
  /// wird nachgeladen; schlägt das fehl, greift der generalisierte
  /// Fallback-Text.
  Future<ResolvedNotificationContent> _resolveStoryMention(
    NotificationItem item,
    String? route,
  ) async {
    final authorId = item.identifierFor('story_author');
    final authorName = await _attempt('story_author', () async {
      if (authorId == null) return null;
      return (await _user.get(authorId)).base.displayName;
    });

    if (authorName == null || authorName.isEmpty) {
      return _fallback(item.type, route);
    }

    return ResolvedNotificationContent(
      title: NotificationTypeLabel.title(item.type),
      body: '$authorName hat dich in einer Story erwähnt.',
      route: route,
    );
  }

  /// `announcement`: Titel und Text der Ankündigung. Die API liefert beide
  /// bereits mit (Regelfall); fehlen sie, wird die Ankündigung über ihre ID
  /// aus `GET /announcements` nachgeladen.
  Future<ResolvedNotificationContent> _resolveAnnouncement(
    NotificationItem item,
    String? route,
  ) async {
    final announcementId = item.identifierFor('announcement');
    final announcement = await _attempt<Announcement>('announcement', () async {
      if (announcementId == null) return null;
      final list = await _announcements.listActive();
      for (final entry in list) {
        if (entry.id == announcementId) return entry;
      }
      return null;
    });

    if (announcement == null ||
        announcement.title.isEmpty ||
        announcement.text.isEmpty) {
      return _fallback(item.type, route);
    }

    return ResolvedNotificationContent(
      title: announcement.title,
      body: announcement.text,
      route: route,
    );
  }

  /// `direct_message`: „{Absender} hat dir geschrieben" — der Absender wird
  /// nachgeladen; schlägt das fehl, greift der generalisierte Fallback-Text.
  Future<ResolvedNotificationContent> _resolveDirectMessage(
    NotificationItem item,
    String? route,
  ) async {
    final senderId = item.identifierFor('sender');
    final senderName = await _attempt('sender', () async {
      if (senderId == null) return null;
      return (await _user.get(senderId)).base.displayName;
    });

    if (senderName == null || senderName.isEmpty) {
      return _fallback(item.type, route);
    }

    return ResolvedNotificationContent(
      title: NotificationTypeLabel.title(item.type),
      body: '$senderName hat dir geschrieben',
      route: route,
    );
  }

  /// `poll_invite`: „{Einladender} hat dich zur Umfrage „{Titel}“ eingeladen"
  /// — Einladender und Titel werden nachgeladen.
  Future<ResolvedNotificationContent> _resolvePollInvite(
    NotificationItem item,
    String? route,
  ) async {
    final inviterId = item.identifierFor('inviter');
    final results = await Future.wait([
      _pollTitle(item.identifierFor('poll')),
      _attempt('inviter', () async {
        if (inviterId == null) return null;
        return (await _user.get(inviterId)).base.displayName;
      }),
    ]);
    final title = results[0];
    final inviter = results[1];
    if (title == null && inviter == null) {
      return _fallback(item.type, route);
    }
    final body = title == null
        ? 'Du wurdest zu einer Umfrage eingeladen.'
        : inviter == null || inviter.isEmpty
        ? 'Du wurdest zur Umfrage \u201e$title\u201c eingeladen.'
        : '$inviter hat dich zur Umfrage \u201e$title\u201c eingeladen.';
    return ResolvedNotificationContent(
      title: NotificationTypeLabel.title(item.type),
      body: body,
      route: route,
    );
  }

  /// `poll_counter_proposal`: „{Vorschlagender} hat einen Gegenvorschlag zur
  /// Umfrage „{Titel}“ gemacht" — Vorschlagender und Titel werden nachgeladen.
  Future<ResolvedNotificationContent> _resolvePollCounterProposal(
    NotificationItem item,
    String? route,
  ) async {
    final proposerId = item.identifierFor('proposer');
    final results = await Future.wait([
      _pollTitle(item.identifierFor('poll')),
      _attempt('proposer', () async {
        if (proposerId == null) return null;
        return (await _user.get(proposerId)).base.displayName;
      }),
    ]);
    final title = results[0];
    final proposer = results[1];
    if (title == null && proposer == null) {
      return _fallback(item.type, route);
    }
    final body = title == null
        ? 'Zu einer Terminfindung wurde ein neuer Gegenvorschlag abgegeben.'
        : proposer == null || proposer.isEmpty
        ? 'Neuer Gegenvorschlag zur Umfrage \u201e$title\u201c.'
        : '$proposer hat einen Gegenvorschlag zur Umfrage \u201e$title\u201c '
              'gemacht.';
    return ResolvedNotificationContent(
      title: NotificationTypeLabel.title(item.type),
      body: body,
      route: route,
    );
  }

  /// `poll_finalized`: „Der Termin für „{Titel}“ steht fest: {Option}" bzw.
  /// „Die Umfrage „{Titel}“ wurde abgeschlossen" — Titel und finalisierte
  /// Option werden nachgeladen.
  Future<ResolvedNotificationContent> _resolvePollFinalized(
    NotificationItem item,
    String? route,
  ) async {
    final pollId = item.identifierFor('poll');
    final optionId = item.identifierFor('finalized_option');
    final results = await Future.wait([
      _pollTitle(pollId),
      _pollOptionLabel(pollId, optionId),
    ]);
    final title = results[0];
    final optionLabel = results[1];
    if (title == null) {
      return _fallback(item.type, route);
    }
    final body = optionLabel == null
        ? 'Die Umfrage \u201e$title\u201c wurde abgeschlossen.'
        : 'Der Termin für \u201e$title\u201c steht fest: $optionLabel';
    return ResolvedNotificationContent(
      title: NotificationTypeLabel.title(item.type),
      body: body,
      route: route,
    );
  }

  /// `poll_deadline_reminder`: „Die Umfrage „{Titel}“ endet bald" — der Titel
  /// wird nachgeladen.
  Future<ResolvedNotificationContent> _resolvePollDeadlineReminder(
    NotificationItem item,
    String? route,
  ) async {
    final title = await _pollTitle(item.identifierFor('poll'));
    if (title == null) {
      return _fallback(item.type, route);
    }
    return ResolvedNotificationContent(
      title: NotificationTypeLabel.title(item.type),
      body: 'Die Umfrage \u201e$title\u201c endet bald.',
      route: route,
    );
  }

  /// Lädt den Titel einer Umfrage; `null` bei fehlender ID oder Fehler.
  Future<String?> _pollTitle(String? pollId) {
    return _attempt('poll', () async {
      if (pollId == null) return null;
      final title = (await _polls.get(pollId)).poll.title;
      return title.isEmpty ? null : title;
    });
  }

  /// Lädt das Anzeigelabel einer finalisierten Option; `null` bei Fehler.
  Future<String?> _pollOptionLabel(String? pollId, String? optionId) {
    return _attempt('finalized_option', () async {
      if (pollId == null || optionId == null) return null;
      final detail = await _polls.get(pollId);
      for (final option in detail.options) {
        if (option.id == optionId) return option.displayLabel;
      }
      return null;
    });
  }

  /// Rollenwechsel-Benachrichtigungen: für „others"-Varianten wird der Name
  /// des betroffenen Nutzers nachgeladen; für self-Varianten reicht der
  /// Fallback-Titel/-Text der API.
  Future<ResolvedNotificationContent> _resolveLeaderChange(
    NotificationItem item,
    String? route,
  ) async {
    final type = item.type;
    final isSelf = !type.endsWith('_others');
    final role = type.startsWith('trip_') ? 'Reiseleiter' : 'Veranstalter';
    final appointed = type.contains('_appointed');
    final changedUserId = item.identifierFor('changed_user');

    if (isSelf) return _fallback(type, route);

    final name = await _attempt('changed_user', () async {
      if (changedUserId == null) return null;
      return (await _user.get(changedUserId)).base.displayName;
    });

    if (name == null || name.isEmpty) return _fallback(type, route);

    final body = appointed
        ? '$name wurde zum $role ernannt.'
        : '$name ist nicht mehr $role.';
    return ResolvedNotificationContent(
      title: NotificationTypeLabel.title(type),
      body: body,
      route: route,
    );
  }

  /// Event-Konversions-Benachrichtigungen: lädt den Namen des Auslösers
  /// nach; schlägt das fehl, greift der generalisierte Fallback.
  Future<ResolvedNotificationContent> _resolveEventConversion(
    NotificationItem item,
    String? route,
  ) async {
    final toTrip = item.type == 'standalone_event_converted_to_trip';
    final converterId = item.identifierFor('converted_by');
    final name = await _attempt('converted_by', () async {
      if (converterId == null) return null;
      return (await _user.get(converterId)).base.displayName;
    });

    if (name == null || name.isEmpty) return _fallback(item.type, route);

    final body = toTrip
        ? '$name hat ein Event zu einer Reise hinzugefügt.'
        : '$name hat ein Event von der Reise gelöst.';
    return ResolvedNotificationContent(
      title: NotificationTypeLabel.title(item.type),
      body: body,
      route: route,
    );
  }

  /// Generalisierter Fallback für unbekannte Typen.
  ResolvedNotificationContent _fallback(String type, String? route) {
    return ResolvedNotificationContent(
      title: NotificationTypeLabel.title(type),
      body: NotificationTypeLabel.fallbackBody(type),
      route: route,
    );
  }

  /// Kürzt Post-Texte für die einzeilige Benachrichtigungsanzeige.
  static String? _snippet(String text) {
    final collapsed = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (collapsed.isEmpty) return null;
    const max = 80;
    return collapsed.length <= max
        ? collapsed
        : '${collapsed.substring(0, max)}…';
  }

  /// Führt [task] aus und liefert bei Fehlern `null` — die Anzeige darf
  /// an einem fehlgeschlagenen Nachlade-Schritt nicht scheitern.
  Future<T?> _attempt<T>(String label, Future<T?> Function() task) async {
    try {
      return await task();
    } catch (e, st) {
      developer.log(
        'Nachladen von $label fehlgeschlagen',
        error: e,
        stackTrace: st,
        name: 'notification_content',
      );
      return null;
    }
  }
}
