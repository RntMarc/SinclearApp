import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sinclear_beyond/features/games/models/minecraft_server_status.dart';
import 'package:sinclear_beyond/features/games/services/minecraft_status_service.dart';

Map<String, dynamic> _onlineJson() => <String, dynamic>{
  'online': true,
  'players': <String, dynamic>{
    'online': 2,
    'max': 20,
    'list': <dynamic>[
      <String, dynamic>{
        'uuid': 'f6d584ff-9577-472b-9aa2-88b7878eac37',
        'name_clean': 'Notch',
      },
      <String, dynamic>{
        'uuid': 'ca48cfb5-bfcb-4f25-bbbf-966cb5892c80',
        'name_clean': 'Alex',
      },
    ],
  },
};

void main() {
  group('MinecraftServerStatus', () {
    test('parst Online-Status und Spieler-Sample', () {
      final status = MinecraftServerStatus.fromJson(_onlineJson());

      expect(status.online, isTrue);
      expect(status.playersOnline, 2);
      expect(status.playersMax, 20);
      expect(
        status.isPlayerOnline(uuid: 'F6D584FF9577472B9AA288B7878EAC37'),
        isTrue,
      );
      expect(status.isPlayerOnline(name: 'notch'), isTrue);
      expect(
        status.isPlayerOnline(uuid: '00000000-0000-0000-0000-000000000000'),
        isFalse,
      );
      expect(status.isPlayerOnline(), isFalse);
    });

    test('offline ohne players-Objekt bleibt gültig', () {
      final status = MinecraftServerStatus.fromJson(<String, dynamic>{
        'online': false,
        'host': 'play.example.de',
      });

      expect(status.online, isFalse);
      expect(status.playersOnline, 0);
      expect(status.playerUuids, isEmpty);
    });

    test('Sample-Einträge ohne Namen oder UUID werden ignoriert', () {
      final status = MinecraftServerStatus.fromJson(<String, dynamic>{
        'online': true,
        'players': <String, dynamic>{
          'online': 1,
          'max': 10,
          'list': <dynamic>[
            <String, dynamic>{'uuid': '', 'name_clean': ''},
            <String, dynamic>{'name_clean': '  Steve  '},
          ],
        },
      });

      expect(status.playerNames, <String>{'steve'});
      expect(status.playerUuids, isEmpty);
      expect(status.isPlayerOnline(name: 'Steve'), isTrue);
    });
  });

  group('MinecraftStatusService', () {
    test('cached Antworten und respektiert force', () async {
      var requests = 0;
      final service = MinecraftStatusService(
        client: MockClient((request) async {
          requests++;
          expect(request.headers['user-agent'], contains('SinclearBeyond'));
          return http.Response(
            '{"online":true,"players":{"online":3,"max":10}}',
            200,
            headers: <String, String>{'content-type': 'application/json'},
          );
        }),
        baseUrl: 'https://status.test/java',
      );

      final first = await service.fetch('play.example.de');
      final second = await service.fetch('PLAY.example.de');
      final forced = await service.fetch('play.example.de', force: true);

      expect(first?.online, isTrue);
      expect(second?.playersOnline, 3);
      expect(forced?.online, isTrue);
      expect(requests, 2);
    });

    test('Fehler und Nicht-200 liefern null', () async {
      final service = MinecraftStatusService(
        client: MockClient((request) async {
          if (request.url.path.endsWith('broken')) {
            return http.Response('not json', 500);
          }
          throw http.ClientException('boom');
        }),
        baseUrl: 'https://status.test/java',
      );

      expect(await service.fetch('broken'), isNull);
      expect(await service.fetch('offline'), isNull);
    });

    test('parallele Abfragen teilen sich einen Request', () async {
      var requests = 0;
      final gate = Completer<void>();
      final service = MinecraftStatusService(
        client: MockClient((request) async {
          requests++;
          await gate.future;
          return http.Response('{"online":true}', 200);
        }),
      );

      final first = service.fetch('play.example.de');
      final second = service.fetch('play.example.de');
      gate.complete();
      final results = await Future.wait(<Future<MinecraftServerStatus?>>[
        first,
        second,
      ]);

      expect(requests, 1);
      expect(results.map((status) => status?.online), <bool?>[true, true]);
    });

    test('leere Adresse macht keinen Request', () async {
      var requests = 0;
      final service = MinecraftStatusService(
        client: MockClient((request) async {
          requests++;
          return http.Response('{}', 200);
        }),
      );

      expect(await service.fetch('  '), isNull);
      expect(requests, 0);
    });
  });
}
