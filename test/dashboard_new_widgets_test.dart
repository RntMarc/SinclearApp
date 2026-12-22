import 'package:flutter_test/flutter_test.dart';
import 'package:sinclear_beyond/features/announcements/models/announcement.dart';
import 'package:sinclear_beyond/features/games/models/minecraft_overview.dart';
import 'package:sinclear_beyond/features/games/models/minecraft_server_status.dart';
import 'package:sinclear_beyond/features/home/widgets/announcements_widget.dart';
import 'package:sinclear_beyond/features/home/widgets/minecraft_widget.dart';
import 'package:sinclear_beyond/features/widgets/widget_payloads.dart';

void main() {
  group('Announcement', () {
    test('parst Severity, Link und Zeitfenster', () {
      final announcement = Announcement.fromJson({
        'id': 'a1',
        'title': 'Wartung',
        'text': 'Server kurz offline.',
        'severity': 'critical',
        'linkUrl': '/forum',
        'linkLabel': 'Zum Forum',
        'validFrom': '2026-12-03T17:00:00Z',
        'validUntil': '2026-12-04T05:00:00Z',
      });

      expect(announcement.severity, AnnouncementSeverity.critical);
      expect(announcement.linkUrl, '/forum');
      expect(announcement.hasInternalLink, isTrue);
      expect(announcement.validFrom, DateTime.utc(2026, 12, 3, 17));
      expect(announcement.validUntil, DateTime.utc(2026, 12, 4, 5));
    });

    test('unbekannte Severity fällt auf info zurück', () {
      final announcement = Announcement.fromJson({
        'id': 'a2',
        'title': 'T',
        'text': 'X',
        'severity': 'urgent',
      });

      expect(announcement.severity, AnnouncementSeverity.info);
      expect(announcement.linkUrl, isNull);
    });

    test('parst den Admin-Status und notifiedAt', () {
      final active = Announcement.fromJson({
        'id': 'a4',
        'title': 'T',
        'text': 'X',
        'isActive': true,
        'state': 'active',
        'notifiedAt': '2026-12-07T09:10:00Z',
      });
      expect(active.isActive, isTrue);
      expect(active.state, AnnouncementState.active);
      expect(active.notifiedAt, DateTime.utc(2026, 12, 7, 9, 10));

      final scheduled = Announcement.fromJson({
        'id': 'a5',
        'title': 'T',
        'text': 'X',
        'state': 'scheduled',
      });
      expect(scheduled.state, AnnouncementState.scheduled);
      expect(scheduled.notifiedAt, isNull);
      expect(scheduled.isActive, isTrue);

      final inactive = Announcement.fromJson({
        'id': 'a6',
        'title': 'T',
        'text': 'X',
        'isActive': false,
        'state': 'inactive',
      });
      expect(inactive.isActive, isFalse);
      expect(inactive.state, AnnouncementState.inactive);
    });

    test('Sichtbarkeit respektiert Zeitfenster', () {
      final announcement = Announcement.fromJson({
        'id': 'a3',
        'title': 'T',
        'text': 'X',
        'validFrom': '2026-12-03T10:00:00Z',
        'validUntil': '2026-12-03T12:00:00Z',
      });

      expect(
        announcement.isVisibleAt(DateTime.utc(2026, 12, 3, 9, 59)),
        isFalse,
      );
      expect(announcement.isVisibleAt(DateTime.utc(2026, 12, 3, 11)), isTrue);
      expect(announcement.isVisibleAt(DateTime.utc(2026, 12, 3, 12)), isFalse);
    });

    test('AnnouncementRow überlebt JSON-Roundtrip', () {
      final row = AnnouncementRow(
        Announcement.fromJson({
          'id': 'a4',
          'title': 'Titel',
          'text': 'Text',
          'severity': 'warning',
          'linkUrl': 'https://sinclear.de',
        }),
      );

      final restored = AnnouncementRow.fromJson(row.toJson());
      expect(restored.announcement.title, 'Titel');
      expect(restored.announcement.severity, AnnouncementSeverity.warning);
      expect(restored.announcement.hasInternalLink, isFalse);
    });
  });

  group('MinecraftRow', () {
    test('JSON-Roundtrip erhält Status und Zähler', () {
      const row = MinecraftRow(
        serverId: 'MedionSMP',
        online: true,
        statusAvailable: true,
        playersOnline: 3,
        playersMax: 20,
      );

      final restored = MinecraftRow.fromJson(row.toJson());
      expect(restored.serverId, 'MedionSMP');
      expect(restored.online, isTrue);
      expect(restored.statusAvailable, isTrue);
      expect(restored.playersOnline, 3);
      expect(restored.playersMax, 20);
    });

    test('fehlende Felder fallen auf offline/unbekannt zurück', () {
      final restored = MinecraftRow.fromJson({'serverId': 'S'});
      expect(restored.online, isFalse);
      expect(restored.statusAvailable, isFalse);
      expect(restored.playersOnline, 0);
    });
  });

  group('MinecraftWidgetPayload', () {
    test('nur Server mit Adresse und bekannte Status', () {
      const overview = MinecraftOverview(
        servers: [
          MinecraftServerOverview(
            serverId: 'A',
            address: 'play.a.example:25565',
          ),
          MinecraftServerOverview(serverId: 'OhneAdresse'),
          MinecraftServerOverview(serverId: 'B', address: 'play.b.example'),
        ],
      );

      final payload = MinecraftWidgetPayload.fromOverview(
        overview,
        statuses: {
          'A': const MinecraftServerStatus(
            online: true,
            playersOnline: 3,
            playersMax: 20,
          ),
          'B': null,
          'OhneAdresse': const MinecraftServerStatus(online: true),
        },
        fetchedAt: DateTime.utc(2026, 12, 3, 12),
      );

      expect(payload.servers.map((s) => s.serverId), ['A', 'B']);
      expect(payload.servers.first.address, 'play.a.example:25565');
      expect(payload.statuses.length, 1);
      expect(payload.statuses.first.serverId, 'A');
      expect(payload.statuses.first.playersOnline, 3);

      final json = payload.toJson();
      expect((json['servers'] as List).length, 2);
      expect((json['statuses'] as List).length, 1);
    });

    test('behält vorherigen Fallback-Status bei fehlgeschlagenem Ping', () {
      const overview = MinecraftOverview(
        servers: [
          MinecraftServerOverview(
            serverId: 'A',
            address: 'play.a.example:25565',
          ),
          MinecraftServerOverview(serverId: ' ', address: 'invalid.example'),
        ],
      );
      final prevTime = DateTime.utc(2026, 12, 3, 11);
      final previous = MinecraftWidgetPayload.parsePreviousStatuses(
        '{"statuses":[{"serverId":"A","online":true,"playersOnline":5,'
        '"playersMax":20,"fetchedAt":${prevTime.millisecondsSinceEpoch}},'
        '{"serverId":"B","online":null,"fetchedAt":123}]}',
      );

      final payload = MinecraftWidgetPayload.fromOverview(
        overview,
        statuses: {'A': null},
        fetchedAt: DateTime.utc(2026, 12, 3, 12),
        previousStatuses: previous,
      );

      expect(payload.servers.map((s) => s.serverId), ['A']);
      expect(payload.statuses.length, 1);
      expect(payload.statuses.first.serverId, 'A');
      expect(payload.statuses.first.playersOnline, 5);
      expect(payload.statuses.first.fetchedAt, prevTime);
    });

    test('parsePreviousStatuses ignoriert ungültige Payloads', () {
      expect(MinecraftWidgetPayload.parsePreviousStatuses(null), isEmpty);
      expect(MinecraftWidgetPayload.parsePreviousStatuses('not json'), isEmpty);
      expect(MinecraftWidgetPayload.parsePreviousStatuses('[]'), isEmpty);
    });
  });
}
