import 'package:flutter_test/flutter_test.dart';
import 'package:sinclear_beyond/core/network/api_client.dart';
import 'package:sinclear_beyond/core/storage/token_storage.dart';
import 'package:sinclear_beyond/features/auth/services/auth_service.dart';
import 'package:sinclear_beyond/features/stories/models/stories_models.dart';
import 'package:sinclear_beyond/features/stories/services/stories_service.dart';

class _MockApiClient extends ApiClient {
  final List<Map<String, dynamic>> feedResponses = [];
  final List<String> calledPaths = [];
  bool throwOnGet = false;

  _MockApiClient() : super(baseUrl: 'http://localhost');

  @override
  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, String>? queryParams,
    String? token,
  }) async {
    calledPaths.add(path);
    if (throwOnGet) {
      throw const ApiException(errorCode: 'boom', statusCode: 500);
    }
    if (feedResponses.isNotEmpty) return feedResponses.removeAt(0);
    return {'data': <Map<String, dynamic>>[]};
  }

  @override
  Future<Map<String, dynamic>> post(
    String path, {
    Map<String, dynamic>? body,
    String? token,
  }) async {
    calledPaths.add(path);
    return {};
  }

  @override
  Future<Map<String, dynamic>> put(
    String path, {
    Map<String, dynamic>? body,
    String? token,
  }) async {
    calledPaths.add(path);
    if (path.endsWith('/memory')) {
      return {
        'data': {
          'id': path.split('/')[2],
          'tripId': body?['tripId'],
          'userId': 'u1',
          'user': {'id': 'u1', 'displayName': 'Marc', 'avatar': null},
          'image': 'aGVsbG8=',
          'caption': null,
          'createdAt': '2026-08-15 12:00:00',
          'expiresAt': '2026-08-22 12:00:00',
          'viewed': false,
          'viewCount': 0,
        },
      };
    }
    return {
      'data': [
        {
          'userId': 'me',
          'displayName': 'Ich',
          'avatar': null,
          'emoji': body?['emoji'],
          'createdAt': '2026-11-22 10:00:00',
        },
      ],
    };
  }

  @override
  Future<Map<String, dynamic>> delete(
    String path, {
    Map<String, dynamic>? body,
    String? token,
    bool parseResponse = false,
  }) async {
    calledPaths.add(path);
    return {'data': <Map<String, dynamic>>[]};
  }
}

class _FakeAuth extends AuthService {
  _FakeAuth(ApiClient api) : super(api: api, storage: TokenStorage());

  @override
  Future<String> getAccessToken() async => 'test-token';
}

Map<String, dynamic> _feedJson(List<Map<String, dynamic>> stories) => {
  'data': [
    {'userId': 'u1', 'displayName': 'Marc', 'avatar': null, 'stories': stories},
  ],
};

Map<String, dynamic> _storyJson(
  String id, {
  bool viewed = false,
  String createdAt = '2026-08-15 12:00:00',
  String? tripId,
}) => {
  'id': id,
  'tripId': tripId,
  'image': 'aGVsbG8=',
  'caption': null,
  'createdAt': createdAt,
  'expiresAt': '2026-08-22 12:00:00',
  'viewed': viewed,
};

void main() {
  late _MockApiClient api;
  late StoriesService service;
  var notified = 0;

  setUp(() {
    api = _MockApiClient();
    service = StoriesService(api: api, auth: _FakeAuth(api));
    notified = 0;
    service.addListener(() => notified++);
  });

  tearDown(() {
    service.dispose();
  });

  test(
    'refreshFeed sortiert Stories defensiv chronologisch (alt -> neu) und übernimmt viewed',
    () async {
      api.feedResponses.add(
        _feedJson([
          _storyJson('s-new', createdAt: '2026-08-15 18:00:00'),
          _storyJson('s-old', viewed: true, createdAt: '2026-08-15 09:00:00'),
          _storyJson('s-mid', createdAt: '2026-08-15 12:00:00'),
        ]),
      );

      await service.refreshFeed();

      expect(service.groups, isNotNull);
      expect(service.groups!.single.stories.map((s) => s.id).toList(), [
        's-old',
        's-mid',
        's-new',
      ]);
      expect(service.isViewed('s-old'), isTrue);
      expect(service.isViewed('s-mid'), isFalse);
      expect(service.error, isNull);
      expect(notified, greaterThanOrEqualTo(1));
    },
  );

  test(
    'initialStoryIndex wählt älteste ungelesene Story, sonst Index 0, sonst targetStoryId',
    () async {
      api.feedResponses.add(
        _feedJson([
          _storyJson('s1', viewed: true, createdAt: '2026-08-15 09:00:00'),
          _storyJson('s2', viewed: false, createdAt: '2026-08-15 10:00:00'),
          _storyJson('s3', viewed: false, createdAt: '2026-08-15 11:00:00'),
        ]),
      );
      await service.refreshFeed();
      final group = service.groups!.single;

      // Fortsetzen bei ältester ungelesener Story (s2 -> Index 1)
      expect(service.initialStoryIndex(group), 1);

      // Expliziter Deep-Link überschreibt Unread-Start
      expect(service.initialStoryIndex(group, targetStoryId: 's3'), 2);

      // Sobald alle gelesen sind, beginnt erneutes Öffnen wieder bei ältester Story (Index 0)
      await service.markViewed('s2');
      await service.markViewed('s3');
      expect(service.firstUnreadIndex(group), isNull);
      expect(service.initialStoryIndex(group), 0);
    },
  );

  test(
    'partitionForBar trennt eigene Gruppe, ungelesene Kontakte und komplett gesehene Kontakte',
    () async {
      api.feedResponses.add({
        'data': [
          {
            'userId': 'seen-recent',
            'displayName': 'Anna',
            'avatar': null,
            'stories': [_storyJson('a1', viewed: true)],
          },
          {
            'userId': 'me',
            'displayName': 'Ich',
            'avatar': null,
            'stories': [_storyJson('m1', viewed: false)],
          },
          {
            'userId': 'unread-1',
            'displayName': 'Ben',
            'avatar': null,
            'stories': [
              _storyJson('b1', viewed: true, createdAt: '2026-08-15 09:00:00'),
              _storyJson('b2', viewed: false, createdAt: '2026-08-15 10:00:00'),
            ],
          },
          {
            'userId': 'unread-2',
            'displayName': 'Clara',
            'avatar': null,
            'stories': [_storyJson('c1', viewed: false)],
          },
        ],
      });

      await service.refreshFeed();
      final partition = service.partitionForBar('me');

      expect(partition.ownGroup?.userId, 'me');
      expect(partition.unreadGroups.map((g) => g.userId).toList(), [
        'unread-1',
        'unread-2',
      ]);
      expect(partition.readGroups.map((g) => g.userId).toList(), [
        'seen-recent',
      ]);
      expect(partition.otherGroups.map((g) => g.userId).toList(), [
        'unread-1',
        'unread-2',
        'seen-recent',
      ]);
    },
  );

  test(
    'markViewed meldet idempotent und hält die Session-Markierung',
    () async {
      api.feedResponses.add(_feedJson([_storyJson('s1')]));
      await service.refreshFeed();

      await service.markViewed('s1');
      await service.markViewed('s1');
      expect(
        api.calledPaths.where((p) => p == '/stories/s1/view'),
        hasLength(1),
      );

      api.feedResponses.add(_feedJson([_storyJson('s1')]));
      await service.refreshFeed();
      expect(service.isViewed('s1'), isTrue);
    },
  );

  test(
    'delete und memory-Updates aktualisieren den lokalen Feed-Zustand',
    () async {
      api.feedResponses.add(
        _feedJson([
          _storyJson('s1', createdAt: '2026-08-15 09:00:00'),
          _storyJson('s2', createdAt: '2026-08-15 10:00:00'),
        ]),
      );
      await service.refreshFeed();

      await service.setMemoryTrip('s1', 'trip-1');
      expect(service.groups!.single.stories.first.tripId, 'trip-1');

      await service.removeMemoryTrip('s1');
      expect(service.groups!.single.stories.first.tripId, isNull);

      await service.delete('s1');
      expect(service.groups!.single.stories.map((s) => s.id).toList(), ['s2']);

      await service.delete('s2');
      expect(service.groups, isEmpty);
    },
  );

  test('Fehler landen in error und alte Daten bleiben sichtbar', () async {
    api.feedResponses.add(_feedJson([_storyJson('s1')]));
    await service.refreshFeed();

    api.throwOnGet = true;
    await service.refreshFeed();

    expect(service.error, isNotNull);
    expect(service.groups, isNotNull);
    expect(service.groups!.single.stories.single.id, 's1');
  });

  test('react/removeReaction treffen die richtigen Endpunkte', () async {
    final updated = await service.react('s1', '🔥');
    expect(api.calledPaths, contains('/stories/s1/reaction'));
    expect(updated.single.emoji, '🔥');
    expect(updated.single.isMine('me'), isTrue);

    final removed = await service.removeReaction('s1');
    expect(api.calledPaths, contains('/stories/s1/reaction'));
    expect(removed, isEmpty);
  });

  test('StoryReaction.fromJson parst Felder und isMine', () {
    final reaction = StoryReaction.fromJson({
      'userId': 'u2',
      'displayName': 'Bob',
      'avatar': 'abc',
      'emoji': '🎉',
      'createdAt': '2026-11-22 10:00:00',
    });

    expect(reaction.emoji, '🎉');
    expect(reaction.displayName, 'Bob');
    expect(reaction.isMine('u2'), isTrue);
    expect(reaction.isMine('u1'), isFalse);
    expect(reaction.isMine(null), isFalse);
  });
}
