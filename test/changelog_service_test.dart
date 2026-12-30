import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sinclear_beyond/core/services/changelog_service.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('fresh install records current version without fetching', () async {
    var requests = 0;
    final prefs = await SharedPreferences.getInstance();
    final client = MockClient((_) async {
      requests++;
      return http.Response('{}', 200);
    });
    final service = ChangelogService(
      baseUrl: 'https://api.example.de/api/v2',
      currentVersionCode: 100049,
      prefs: prefs,
      client: client,
    );

    final entries = await service.fetchUnseenChangelogs();
    expect(entries, isEmpty);
    expect(requests, 0);
    expect(prefs.getInt(ChangelogService.lastSeenVersionCodeKey), 100049);
  });

  test('same version skips network request', () async {
    SharedPreferences.setMockInitialValues({
      ChangelogService.lastSeenVersionCodeKey: 100049,
    });
    var requests = 0;
    final prefs = await SharedPreferences.getInstance();
    final client = MockClient((_) async {
      requests++;
      return http.Response('{}', 200);
    });
    final service = ChangelogService(
      baseUrl: 'https://api.example.de/api/v2',
      currentVersionCode: 100049,
      prefs: prefs,
      client: client,
    );

    final entries = await service.fetchUnseenChangelogs();
    expect(entries, isEmpty);
    expect(requests, 0);
  });

  test('upgrade fetches entries since last seen version', () async {
    SharedPreferences.setMockInitialValues({
      ChangelogService.lastSeenVersionCodeKey: 100047,
    });
    Uri? requestedUri;
    final prefs = await SharedPreferences.getInstance();
    final client = MockClient((request) async {
      requestedUri = request.url;
      return http.Response(
        jsonEncode({
          'entries': [
            {
              'version': '0.15.5',
              'versionCode': 100049,
              'releasedAt': '2026-12-30T22:15:00Z',
              'changelog': ['Neuigkeit A'],
            },
            {
              'version': '0.15.4',
              'versionCode': 100048,
              'releasedAt': null,
              'changelog': ['Neuigkeit B'],
            },
          ],
        }),
        200,
      );
    });
    final service = ChangelogService(
      baseUrl: 'https://api.example.de/api/v2',
      currentVersionCode: 100049,
      prefs: prefs,
      client: client,
    );

    final entries = await service.fetchUnseenChangelogs();
    expect(requestedUri?.path, '/api/v2/app/changelogs');
    expect(requestedUri?.queryParameters['sinceVersionCode'], '100047');
    expect(entries, hasLength(2));
    expect(entries.first.version, '0.15.5');
    expect(entries.first.changelog, ['Neuigkeit A']);
    expect(entries.first.releasedAt, isNotNull);
    expect(entries.last.releasedAt, isNull);
    // Caller marks seen only once shown to the user.
    expect(prefs.getInt(ChangelogService.lastSeenVersionCodeKey), 100047);

    await service.markCurrentVersionSeen();
    expect(prefs.getInt(ChangelogService.lastSeenVersionCodeKey), 100049);
  });

  test('network error does not advance last seen version', () async {
    SharedPreferences.setMockInitialValues({
      ChangelogService.lastSeenVersionCodeKey: 100047,
    });
    final prefs = await SharedPreferences.getInstance();
    final client = MockClient((_) async => http.Response('err', 500));
    final service = ChangelogService(
      baseUrl: 'https://api.example.de/api/v2',
      currentVersionCode: 100049,
      prefs: prefs,
      client: client,
    );

    await expectLater(service.fetchUnseenChangelogs(), throwsStateError);
    expect(prefs.getInt(ChangelogService.lastSeenVersionCodeKey), 100047);
  });

  test('empty api response advances last seen version', () async {
    SharedPreferences.setMockInitialValues({
      ChangelogService.lastSeenVersionCodeKey: 100047,
    });
    final prefs = await SharedPreferences.getInstance();
    final client = MockClient(
      (_) async => http.Response(jsonEncode({'entries': []}), 200),
    );
    final service = ChangelogService(
      baseUrl: 'https://api.example.de/api/v2',
      currentVersionCode: 100049,
      prefs: prefs,
      client: client,
    );

    final entries = await service.fetchUnseenChangelogs();
    expect(entries, isEmpty);
    expect(prefs.getInt(ChangelogService.lastSeenVersionCodeKey), 100049);
  });
}
