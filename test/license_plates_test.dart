import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:sinclear_beyond/core/image/image_compressor.dart';
import 'package:sinclear_beyond/core/network/api_client.dart';
import 'package:sinclear_beyond/core/storage/token_storage.dart';
import 'package:sinclear_beyond/features/arcade/models/arcade_models.dart';
import 'package:sinclear_beyond/features/auth/services/auth_service.dart';
import 'package:sinclear_beyond/features/license_plates/models/license_plate_models.dart';
import 'package:sinclear_beyond/features/license_plates/services/license_plate_service.dart';
import 'package:sinclear_beyond/features/moderation/models/moderation_models.dart';

class _FakeApiClient extends ApiClient {
  _FakeApiClient() : super(baseUrl: 'http://localhost');

  final List<String> calls = <String>[];
  Map<String, dynamic> response = <String, dynamic>{};

  @override
  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, String>? queryParams,
    String? token,
  }) async {
    calls.add('GET $path');
    return response;
  }

  @override
  Future<Map<String, dynamic>> delete(
    String path, {
    Map<String, dynamic>? body,
    String? token,
    bool parseResponse = false,
  }) async {
    calls.add('DELETE $path');
    return <String, dynamic>{};
  }
}

class _FakeAuth extends AuthService {
  _FakeAuth(ApiClient api) : super(api: api, storage: TokenStorage());

  @override
  Future<String> getAccessToken() async => 'test-token';
}

void main() {
  group('ArcadeGame launchMode', () {
    test('parses flutter launchMode and flutterRoute', () {
      final game = ArcadeGame.fromJson(<String, dynamic>{
        'id': 'g-1',
        'slug': 'kennzeichensammler',
        'title': 'Kennzeichensammler',
        'scoreDirection': 'desc',
        'scoringMode': 'all_time',
        'launchMode': 'flutter',
        'flutterRoute': '/arcade/kennzeichensammler',
        'playUrl': '',
      });
      expect(game.launchMode, ArcadeLaunchMode.flutter);
      expect(game.isFlutter, isTrue);
      expect(game.flutterRoute, '/arcade/kennzeichensammler');
    });

    test('defaults missing launchMode to web', () {
      final game = ArcadeGame.fromJson(<String, dynamic>{
        'id': 'g-2',
        'slug': 'rocket-boost',
        'title': 'Rocket Boost',
        'scoreDirection': 'desc',
        'scoringMode': 'all_time',
        'playUrl': 'https://example.com/api/arcade/rocket-boost/index.html',
      });
      expect(game.launchMode, ArcadeLaunchMode.web);
      expect(game.isFlutter, isFalse);
      expect(game.flutterRoute, isNull);
    });
  });

  group('ModerationObjectType', () {
    test('recognizes license_plate_entry', () {
      expect(
        ModerationObjectType.fromApi('license_plate_entry'),
        ModerationObjectType.licensePlateEntry,
      );
    });
  });

  group('LicensePlate models', () {
    test('parses country, catalog item, detail, leaderboard, and settings', () {
      final country = LicensePlateCountry.fromJson(<String, dynamic>{
        'code': 'DE',
        'name': 'Deutschland',
        'totalPlates': 712,
        'myCaughtCount': 12,
        'communityCaughtCount': 120,
      });
      expect(country.code, 'DE');
      expect(country.totalPlates, 712);

      final item = LicensePlateCatalogItem.fromJson(<String, dynamic>{
        'id': 'p-1',
        'countryCode': 'DE',
        'code': 'MON',
        'regionName': 'Städteregion Aachen',
        'subdivision': 'Nordrhein-Westfalen',
        'category': 'altkennzeichen',
        'myCatchId': 'c-1',
        'myCaughtAt': '2026-12-29T18:00:00+01:00',
        'communityFinderCount': 3,
      });
      expect(item.category, LicensePlateCategory.altkennzeichen);
      expect(item.isCaughtByMe, isTrue);
      expect(item.isCaughtByCommunity, isTrue);

      final detail = LicensePlateDetail.fromJson(<String, dynamic>{
        'plate': <String, dynamic>{
          'id': 'p-1',
          'countryCode': 'DE',
          'code': 'MON',
          'regionName': 'Städteregion Aachen',
          'subdivision': 'Nordrhein-Westfalen',
          'category': 'altkennzeichen',
        },
        'myCatch': <String, dynamic>{
          'catchId': 'c-1',
          'user': <String, dynamic>{
            'id': 'u-1',
            'displayName': 'Marc',
            'image': null,
          },
          'caughtAt': '2026-12-29T18:00:00+01:00',
          'timezone': 'Europe/Berlin',
          'latitude': 50.55,
          'longitude': 6.24,
          'gpsPrecision': 'approx',
          'isOwn': true,
        },
        'finders': <dynamic>[],
      });
      expect(detail.myCatch, isNotNull);
      expect(detail.myCatch!.hasCoordinates, isTrue);
      expect(detail.myCatch!.gpsPrecision, LicensePlateGpsMode.approx);

      final board = LicensePlateLeaderboard.fromJson(<String, dynamic>{
        'data': <dynamic>[
          <String, dynamic>{
            'rank': 1,
            'userId': 'u-1',
            'name': 'Marc',
            'image': null,
            'score': 42,
            'reachedAt': '2026-12-29T17:00:00Z',
          },
        ],
        'meta': <String, dynamic>{
          'page': 1,
          'limit': 20,
          'total': 1,
          'totalPages': 1,
          'country': 'DE',
        },
        'me': <String, dynamic>{'rank': 1, 'userId': 'u-1', 'score': 42},
      });
      expect(board.entries.single.score, 42);
      expect(board.meRank, 1);

      final settings = LicensePlateSettings.fromJson(<String, dynamic>{
        'gpsMode': 'approx',
        'gpsVisibility': 'close_friends',
        'onboardingCompleted': true,
      });
      expect(settings.gpsMode, LicensePlateGpsMode.approx);
      expect(settings.gpsVisibility, LicensePlateGpsVisibility.closeFriends);
      expect(settings.onboardingCompleted, isTrue);
    });
  });

  group('compressImage for license plates', () {
    test('scales down to max 480 px and fits within 20 KB JPEG', () {
      final source = img.Image(width: 1200, height: 600);
      img.fill(source, color: img.ColorRgb8(240, 240, 240));
      img.fillRect(
        source,
        x1: 0,
        y1: 0,
        x2: 140,
        y2: 600,
        color: img.ColorRgb8(0, 51, 153),
      );
      final encodedInput = Uint8List.fromList(img.encodePng(source));

      final output = compressImage(
        encodedInput,
        maxDimension: 480,
        maxBytes: 20 * 1024,
        initialQuality: 70,
        minQuality: 10,
      );

      expect(output, isNotNull);
      expect(output!.length, lessThanOrEqualTo(20 * 1024));
      final decoded = img.decodeJpg(output);
      expect(decoded, isNotNull);
      expect(decoded!.width, lessThanOrEqualTo(480));
      expect(decoded.height, lessThanOrEqualTo(480));
    });
  });

  group('LicensePlateService photo cache', () {
    test('caches on-demand photos and evicts them on delete', () async {
      final api = _FakeApiClient();
      final auth = _FakeAuth(api);
      final service = LicensePlateService(api: api, auth: auth);

      api.response = <String, dynamic>{
        'data': <String, dynamic>{
          'image': base64Encode(<int>[1, 2, 3]),
          'mimeType': 'image/jpeg',
          'width': 320,
          'height': 160,
          'sizeBytes': 3,
        },
      };

      final first = await service.getCatchPhoto('c-1');
      final second = await service.getCatchPhoto('c-1');

      expect(first.bytes, equals(<int>[1, 2, 3]));
      expect(second.bytes, equals(<int>[1, 2, 3]));
      expect(
        api.calls,
        equals(<String>['GET /arcade/license-plates/catches/c-1/photo']),
      );

      await service.deleteCatch('c-1');
      await service.getCatchPhoto('c-1');
      expect(
        api.calls,
        equals(<String>[
          'GET /arcade/license-plates/catches/c-1/photo',
          'DELETE /arcade/license-plates/catches/c-1',
          'GET /arcade/license-plates/catches/c-1/photo',
        ]),
      );
    });
  });
}
