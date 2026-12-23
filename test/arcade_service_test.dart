import 'package:flutter_test/flutter_test.dart';
import 'package:sinclear_beyond/core/network/api_client.dart';
import 'package:sinclear_beyond/core/storage/token_storage.dart';
import 'package:sinclear_beyond/features/arcade/models/arcade_models.dart';
import 'package:sinclear_beyond/features/arcade/services/arcade_service.dart';
import 'package:sinclear_beyond/features/auth/services/auth_service.dart';

class _MockApiClient extends ApiClient {
  _MockApiClient() : super(baseUrl: 'http://localhost');

  final List<String> paths = <String>[];
  final List<Map<String, String>?> queries = <Map<String, String>?>[];
  Map<String, dynamic> response = <String, dynamic>{};

  @override
  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, String>? queryParams,
    String? token,
  }) async {
    paths.add('GET $path');
    queries.add(queryParams);
    return response;
  }

  @override
  Future<Map<String, dynamic>> post(
    String path, {
    Map<String, dynamic>? body,
    String? token,
  }) async {
    paths.add('POST $path');
    return response;
  }
}

class _FakeAuth extends AuthService {
  _FakeAuth(ApiClient api) : super(api: api, storage: TokenStorage());

  @override
  Future<String> getAccessToken() async => 'test-token';
}

Map<String, dynamic> _gameJson({String scoreDirection = 'desc'}) =>
    <String, dynamic>{
      'id': 'g1',
      'slug': 'rocket-boost',
      'title': 'Rocket Boost',
      'description': 'Flieg die Rakete durch die Korridore.',
      'thumbnailUrl': null,
      'scoreDirection': scoreDirection,
      'isActive': true,
      'sortOrder': 1,
      'playUrl': 'https://example.com/arcade/rocket-boost/index.html',
      'createdAt': '2026-11-01T16:00:00Z',
      'updatedAt': '2026-11-01T16:00:00Z',
    };

void main() {
  late _MockApiClient api;
  late ArcadeService service;

  setUp(() {
    api = _MockApiClient();
    service = ArcadeService(api: api, auth: _FakeAuth(api));
  });

  test('listGames liest den Katalog', () async {
    api.response = <String, dynamic>{
      'data': <dynamic>[_gameJson()],
    };
    final games = await service.listGames();
    expect(api.paths.single, 'GET /arcade/games');
    expect(games.single.slug, 'rocket-boost');
    expect(games.single.title, 'Rocket Boost');
    expect(games.single.scoreDirection, ScoreDirection.desc);
  });

  test('listGames parst asc-Score-Richtung', () async {
    api.response = <String, dynamic>{
      'data': <dynamic>[_gameJson(scoreDirection: 'asc')],
    };
    final games = await service.listGames();
    expect(games.single.scoreDirection, ScoreDirection.asc);
  });

  test('startSession stellt ein Token aus', () async {
    api.response = <String, dynamic>{
      'token': 'abc123',
      'expiresAt': '2026-11-01T16:15:00Z',
      'playUrl':
          'https://example.com/arcade/rocket-boost/index.html#arcade_token=abc123',
    };
    final session = await service.startSession('rocket-boost');
    expect(api.paths.single, 'POST /arcade/games/rocket-boost/session');
    expect(session.token, 'abc123');
    expect(session.playUrl, contains('arcade_token=abc123'));
  });

  test('getGame lädt ein einzelnes Spiel', () async {
    api.response = <String, dynamic>{'data': _gameJson()};
    final game = await service.getGame('rocket-boost');
    expect(api.paths.single, 'GET /arcade/games/rocket-boost');
    expect(game.id, 'g1');
    expect(game.slug, 'rocket-boost');
  });

  test('getLeaderboard parst Einträge, Pagination und me', () async {
    api.response = <String, dynamic>{
      'data': <dynamic>[
        <String, dynamic>{
          'rank': 1,
          'userId': 'u1',
          'displayName': 'Ada',
          'image': 'https://example.com/ada.png',
          'score': 1234,
          'meta': <String, dynamic>{'durationMs': 61230},
          'achievedAt': '2026-11-01T16:15:00Z',
        },
        <String, dynamic>{
          'rank': 2,
          'userId': 'u2',
          'displayName': null,
          'image': null,
          'score': 900,
          'meta': null,
          'achievedAt': '2026-11-01T16:10:00Z',
        },
      ],
      'meta': <String, dynamic>{
        'page': 1,
        'limit': 2,
        'total': 5,
        'totalPages': 3,
        'scoreDirection': 'desc',
      },
      'me': <String, dynamic>{
        'rank': 4,
        'userId': 'u4',
        'displayName': 'Marc',
        'image': null,
        'score': 42,
        'meta': <String, dynamic>{'durationMs': 12400},
        'achievedAt': '2026-11-01T16:05:00Z',
      },
    };

    final board = await service.getLeaderboard(
      'rocket-boost',
      page: 1,
      limit: 2,
    );
    expect(api.paths.single, 'GET /arcade/games/rocket-boost/leaderboard');
    expect(api.queries.single, <String, String>{'page': '1', 'limit': '2'});
    expect(board.scoreDirection, ScoreDirection.desc);
    expect(board.meta.hasMore, isTrue);
    expect(board.meta.total, 5);
    expect(board.entries, hasLength(2));
    expect(board.entries[0].name, 'Ada');
    expect(board.entries[0].score, 1234);
    expect(board.entries[1].name, 'Spieler');
    expect(board.me?.rank, 4);
    expect(board.me?.userId, 'u4');
  });

  test('getScoreHistory parst Versuche und Bestwert', () async {
    api.response = <String, dynamic>{
      'data': <dynamic>[
        <String, dynamic>{
          'id': 's2',
          'userId': 'u1',
          'gameId': 'g1',
          'score': 42,
          'meta': <String, dynamic>{'durationMs': 5000},
          'createdAt': '2026-11-01T16:15:00Z',
        },
        <String, dynamic>{
          'id': 's1',
          'userId': 'u1',
          'gameId': 'g1',
          'score': 10,
          'meta': null,
          'createdAt': '2026-11-01T16:00:00Z',
        },
      ],
      'meta': <String, dynamic>{
        'page': 2,
        'limit': 2,
        'total': 4,
        'totalPages': 2,
      },
      'bestScore': 42,
      'scoreDirection': 'desc',
      'userId': 'u1',
    };

    final history = await service.getScoreHistory(
      'rocket-boost',
      'u1',
      page: 2,
      limit: 2,
    );
    expect(api.paths.single, 'GET /arcade/games/rocket-boost/scores/u1');
    expect(api.queries.single, <String, String>{'page': '2', 'limit': '2'});
    expect(history.bestScore, 42);
    expect(history.userId, 'u1');
    expect(history.meta.hasMore, isFalse);
    expect(history.scores, hasLength(2));
    expect(history.scores.first.score, 42);
  });

  test('formatArcadeScore und formatArcadeDurationMs', () {
    expect(formatArcadeScore(0), '0');
    expect(formatArcadeScore(1234567), '1.234.567');
    expect(formatArcadeDurationMs(null), isNull);
    expect(formatArcadeDurationMs(<String, dynamic>{}), isNull);
    expect(
      formatArcadeDurationMs(<String, dynamic>{'durationMs': 12400}),
      '12,4 s',
    );
    expect(
      formatArcadeDurationMs(<String, dynamic>{'durationMs': 61230}),
      '1:01 min',
    );
  });
}
