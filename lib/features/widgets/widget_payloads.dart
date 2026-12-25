import 'dart:convert';

import '../../core/config/notification_config.dart';
import '../../core/utils/date_utils.dart';
import '../calendar/models/calendar_models.dart';
import '../games/models/minecraft_overview.dart';
import '../games/models/minecraft_server_status.dart';
import '../notifications/models/notification_item.dart';
import '../travel/models/travel_models.dart';

/// Schemata der Widget-Payloads. Flutter baut hier die Anzeige-Daten und die
/// fertigen Deep-Link-Routen; die native Seite rendert sie nur noch.

/// Höchstzahl tappbarer Einträge im Aktivität-Widget.
const int activityMaxItems = 3;

/// Forum-Benachrichtigungstypen, die im Aktivität-Widget zählen.
const Set<String> forumNotificationTypes = <String>{
  'forum_reply',
  'forum_comment',
  'forum_post',
};

/// Eine ungelesene Forum-Aktivität (ein Post).
class ActivityItem {
  const ActivityItem({required this.route, required this.label});

  /// Route des Posts, z. B. `/forum/{id}/beitrag/{postId}`.
  final String route;
  final String label;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'route': route,
    'label': label,
  };
}

/// Payload des Aktivität-Widgets (Zähler + Liste ungelesener Posts).
class ActivityPayload {
  const ActivityPayload({required this.total, required this.items});

  final int total;
  final List<ActivityItem> items;

  /// Baut den Payload aus der Liste ungelesener Benachrichtigungen.
  /// Gezählt werden alle Forum-Typen; als tappbare Einträge erscheinen die
  /// ersten [activityMaxItems] unterschiedlichen Posts.
  static ActivityPayload fromUnread(List<NotificationItem> unread) {
    final seenPosts = <String>{};
    final items = <ActivityItem>[];
    var total = 0;

    for (final item in unread) {
      if (!forumNotificationTypes.contains(item.type)) continue;
      total++;

      final forumId = item.identifierFor('parent_forum');
      final postId = item.identifierFor('parent_post');
      if (forumId == null || postId == null) continue;
      if (items.length >= activityMaxItems) continue;

      final key = '$forumId:$postId';
      if (!seenPosts.add(key)) continue;

      final trimmedTitle = item.title?.trim();
      final trimmedText = item.text?.trim();
      final label = (trimmedTitle != null && trimmedTitle.isNotEmpty)
          ? trimmedTitle
          : ((trimmedText != null && trimmedText.isNotEmpty)
                ? trimmedText
                : NotificationTypeLabel.title(item.type));
      items.add(
        ActivityItem(route: '/forum/$forumId/beitrag/$postId', label: label),
      );
    }

    return ActivityPayload(total: total, items: items);
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'total': total,
    'items': items.map((e) => e.toJson()).toList(),
  };
}

/// Ein heutiger Termin im Widget.
class TodayItem {
  const TodayItem({
    required this.route,
    required this.title,
    this.time,
    this.allDay = false,
  });

  final String route;
  final String title;

  /// `HH:mm` bei getakteten Einträgen, `null` bei ganztägigen.
  final String? time;
  final bool allDay;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'route': route,
    'title': title,
    if (time != null) 'time': time,
    'allDay': allDay,
  };
}

/// Payload des Heute-Widgets (heutige Termine aus `/calendar/all`).
class TodayPayload {
  const TodayPayload({required this.items, this.date});

  final List<TodayItem> items;

  /// Ziviler Tag (`YYYY-MM-DD`), für den [items] geladen wurden.
  final String? date;

  static TodayPayload fromEntries(List<CalendarEntry> entries, {String? date}) {
    final items = <TodayItem>[];
    for (final entry in entries) {
      final route = _todayRoute(entry);
      if (route == null) continue;
      final trimmedTitle = entry.title?.trim();
      items.add(
        TodayItem(
          route: route,
          title: (trimmedTitle != null && trimmedTitle.isNotEmpty)
              ? trimmedTitle
              : _typeFallback(entry.type),
          time: entry.allDay
              ? null
              : (entry.startAt == null
                    ? null
                    : formatTimeInZone(entry.startAt!, entry.timezone)),
          allDay: entry.allDay,
        ),
      );
    }
    return TodayPayload(items: items, date: date);
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    if (date != null) 'date': date,
    'items': items.map((e) => e.toJson()).toList(),
  };
}

/// Payload des Nächste-Reise-Widgets.
class TripPayload {
  const TripPayload({
    this.route,
    this.title,
    this.dateLabel,
    this.daysUntil,
    this.startDay,
    this.endDay,
  });

  /// `null`, wenn keine bevorstehende/laufende Reise existiert.
  final String? route;
  final String? title;
  final String? dateLabel;

  /// Kalendertage bis zum Start (0 = heute, negativ = läuft bereits).
  final int? daysUntil;

  /// Ziviler Start-/Endtag (`YYYY-MM-DD`), damit das native Widget den
  /// Countdown über Mitternacht hinweg selbst aktualisieren kann.
  final String? startDay;
  final String? endDay;

  /// Wählt die nächste (laufende oder bevorstehende) Reise aus.
  static TripPayload fromTrips(List<TravelTrip> trips, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);

    TravelTrip? next;
    DateTime? nextStartDay;
    DateTime? nextEndDay;
    for (final trip in trips) {
      final startDay = _tripDay(trip, isEnd: false);
      final endDay = _tripDay(trip, isEnd: true);
      if (startDay == null || endDay == null) continue;
      if (endDay.isBefore(today)) continue; // bereits vorbei
      if (next == null || startDay.isBefore(nextStartDay!)) {
        next = trip;
        nextStartDay = startDay;
        nextEndDay = endDay;
      }
    }

    if (next == null || nextStartDay == null || nextEndDay == null) {
      return const TripPayload();
    }

    return TripPayload(
      route: '/reisen/${next.id}',
      title: next.name,
      dateLabel: next.allDay
          ? formatDayRange(nextStartDay, nextEndDay)
          : formatInstantRangeInZone(
              next.startInstant,
              next.endInstant,
              next.timezone,
            ),
      daysUntil: daysBetween(today, nextStartDay),
      startDay: toApiDateOnly(nextStartDay),
      endDay: toApiDateOnly(nextEndDay),
    );
  }

  bool get isEmpty => route == null;

  Map<String, dynamic> toJson() => <String, dynamic>{
    if (route != null) 'route': route,
    if (title != null) 'title': title,
    if (dateLabel != null) 'dateLabel': dateLabel,
    if (daysUntil != null) 'daysUntil': daysUntil,
    if (startDay != null) 'startDay': startDay,
    if (endDay != null) 'endDay': endDay,
  };
}

/// Ziviler Start-/Endtag einer Reise (ganztägig direkt, getaktet in ihrer
/// eigenen IANA-Zeitzone).
DateTime? _tripDay(TravelTrip trip, {required bool isEnd}) {
  if (trip.allDay) {
    final date = isEnd
        ? (trip.endDate ?? trip.startDate)
        : (trip.startDate ?? trip.endDate);
    return date == null ? null : DateTime(date.year, date.month, date.day);
  }
  final instant = isEnd
      ? (trip.endAt ?? trip.startAt)
      : (trip.startAt ?? trip.endAt);
  if (instant == null) return null;
  final wall = instantToWallTime(instant, trip.timezone);
  return DateTime(wall.year, wall.month, wall.day);
}

/// Route für einen Kalender-Eintrag, abhängig vom Typ.
String? _todayRoute(CalendarEntry entry) {
  switch (entry.type) {
    case CalendarEntryType.calendarEvent:
      return '/kalender/${entry.id}';
    case CalendarEntryType.travelEvent:
      return '/reisen/einzelevent/${entry.id}';
    case CalendarEntryType.trip:
      return '/reisen/${entry.id}';
    case CalendarEntryType.ptJourney:
      return '/reisen/pt/${entry.id}';
    case CalendarEntryType.birthday:
      final userId = entry.targetId;
      return userId == null ? null : '/kontakte/$userId';
    default:
      return null;
  }
}

String _typeFallback(String type) {
  switch (type) {
    case CalendarEntryType.calendarEvent:
      return 'Termin';
    case CalendarEntryType.travelEvent:
      return 'Event';
    case CalendarEntryType.trip:
      return 'Reise';
    case CalendarEntryType.birthday:
      return 'Geburtstag';
    case CalendarEntryType.ptJourney:
      return 'Fahrt';
    default:
      return 'Termin';
  }
}

/// Ein im Homescreen-Widget wählbarer Minecraft-Server.
class MinecraftServerEntry {
  const MinecraftServerEntry({required this.serverId, required this.address});

  final String serverId;
  final String address;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'serverId': serverId,
    'address': address,
  };
}

/// Live-Status eines Servers als Fallback/Erstrender im nativen Widget.
class MinecraftStatusEntry {
  const MinecraftStatusEntry({
    required this.serverId,
    required this.online,
    required this.playersOnline,
    required this.playersMax,
    required this.fetchedAt,
  });

  final String serverId;
  final bool online;
  final int playersOnline;
  final int playersMax;
  final DateTime fetchedAt;

  static MinecraftStatusEntry? fromJson(Map<String, dynamic> json) {
    final serverId = (json['serverId'] as String?)?.trim();
    final online = json['online'];
    final fetchedAtMs = json['fetchedAt'];
    if (serverId == null ||
        serverId.isEmpty ||
        online is! bool ||
        fetchedAtMs is! num) {
      return null;
    }
    return MinecraftStatusEntry(
      serverId: serverId,
      online: online,
      playersOnline: ((json['playersOnline'] as num?)?.toInt() ?? 0).clamp(
        0,
        1 << 30,
      ),
      playersMax: ((json['playersMax'] as num?)?.toInt() ?? 0).clamp(
        0,
        1 << 30,
      ),
      fetchedAt: DateTime.fromMillisecondsSinceEpoch(
        fetchedAtMs.toInt(),
        isUtc: true,
      ),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'serverId': serverId,
    'online': online,
    'playersOnline': playersOnline,
    'playersMax': playersMax,
    'fetchedAt': fetchedAt.toUtc().millisecondsSinceEpoch,
  };
}

/// Payload des Minecraft-Homescreen-Widgets.
///
/// `servers` speist die Serverauswahl beim Platzieren, `statuses` ist der
/// zuletzt bekannte Live-Status als Fallback, falls das Widget selbst gerade
/// nicht abfragen kann. Den aktuellen Status holt das Widget nativ direkt bei
/// mcstatus.io.
class MinecraftWidgetPayload {
  const MinecraftWidgetPayload({
    this.servers = const <MinecraftServerEntry>[],
    this.statuses = const <MinecraftStatusEntry>[],
  });

  final List<MinecraftServerEntry> servers;
  final List<MinecraftStatusEntry> statuses;

  static MinecraftWidgetPayload fromOverview(
    MinecraftOverview overview, {
    required Map<String, MinecraftServerStatus?> statuses,
    required DateTime fetchedAt,
    Map<String, MinecraftStatusEntry> previousStatuses =
        const <String, MinecraftStatusEntry>{},
  }) {
    final servers = <MinecraftServerEntry>[];
    final statusEntries = <MinecraftStatusEntry>[];

    for (final server in overview.servers) {
      final serverId = server.serverId.trim();
      final address = server.address?.trim();
      if (serverId.isEmpty || address == null || address.isEmpty) continue;
      servers.add(MinecraftServerEntry(serverId: serverId, address: address));

      final status = statuses[server.serverId];
      if (status != null) {
        statusEntries.add(
          MinecraftStatusEntry(
            serverId: serverId,
            online: status.online,
            playersOnline: status.playersOnline,
            playersMax: status.playersMax,
            fetchedAt: fetchedAt,
          ),
        );
      } else if (previousStatuses[serverId] != null) {
        // Bei kurzzeitigem Ping-Fehler den zuletzt bekannten Status behalten.
        statusEntries.add(previousStatuses[serverId]!);
      }
    }

    return MinecraftWidgetPayload(servers: servers, statuses: statusEntries);
  }

  /// Liest bekannte Fallback-Status aus einem zuvor gespeicherten JSON-Payload.
  static Map<String, MinecraftStatusEntry> parsePreviousStatuses(String? raw) {
    if (raw == null || raw.isEmpty) {
      return const <String, MinecraftStatusEntry>{};
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return const <String, MinecraftStatusEntry>{};
      }
      final list = decoded['statuses'];
      if (list is! List) return const <String, MinecraftStatusEntry>{};
      final result = <String, MinecraftStatusEntry>{};
      for (final item in list.whereType<Map<String, dynamic>>()) {
        final entry = MinecraftStatusEntry.fromJson(item);
        if (entry != null) result[entry.serverId] = entry;
      }
      return result;
    } catch (_) {
      return const <String, MinecraftStatusEntry>{};
    }
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'servers': [for (final server in servers) server.toJson()],
    'statuses': [for (final status in statuses) status.toJson()],
  };
}
