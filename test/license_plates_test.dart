import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:sinclear_beyond/core/config/notification_config.dart';
import 'package:sinclear_beyond/core/image/image_compressor.dart';
import 'package:sinclear_beyond/core/network/api_client.dart';
import 'package:sinclear_beyond/core/storage/token_storage.dart';
import 'package:sinclear_beyond/features/arcade/models/arcade_models.dart';
import 'package:sinclear_beyond/features/auth/services/auth_service.dart';
import 'package:sinclear_beyond/features/license_plates/models/license_plate_models.dart';
import 'package:sinclear_beyond/features/license_plates/services/license_plate_service.dart';
import 'package:sinclear_beyond/features/license_plates/utils/license_plate_geo.dart';
import 'package:sinclear_beyond/features/license_plates/utils/license_plate_search.dart';
import 'package:sinclear_beyond/features/license_plates/utils/license_plate_stats.dart';
import 'package:sinclear_beyond/features/moderation/models/moderation_models.dart';
import 'package:sinclear_beyond/features/notifications/models/notification_item.dart';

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

  group('licensePlateSearchRank & sorting', () {
    test('puts exact plate code before prefixes and region matches', () {
      const items = <LicensePlateCatalogItem>[
        LicensePlateCatalogItem(
          id: '1',
          countryCode: 'DE',
          code: 'BI',
          regionName: 'Bielefeld',
          subdivision: 'Nordrhein-Westfalen',
          category: LicensePlateCategory.regular,
          communityFinderCount: 0,
        ),
        LicensePlateCatalogItem(
          id: '2',
          countryCode: 'DE',
          code: 'K',
          regionName: 'Stadt Köln (B-Test)',
          subdivision: 'Bayern',
          category: LicensePlateCategory.regular,
          communityFinderCount: 0,
        ),
        LicensePlateCatalogItem(
          id: '3',
          countryCode: 'DE',
          code: 'B',
          regionName: 'Berlin',
          subdivision: 'Berlin',
          category: LicensePlateCategory.regular,
          communityFinderCount: 0,
        ),
        LicensePlateCatalogItem(
          id: '4',
          countryCode: 'DE',
          code: 'BA',
          regionName: 'Bamberg',
          subdivision: 'Bayern',
          category: LicensePlateCategory.regular,
          communityFinderCount: 0,
        ),
        LicensePlateCatalogItem(
          id: '5',
          countryCode: 'DE',
          code: 'AB',
          regionName: 'Aschaffenburg',
          subdivision: 'Bayern',
          category: LicensePlateCategory.regular,
          communityFinderCount: 0,
        ),
      ];

      final sorted = filterAndSortLicensePlates(items, 'b');
      expect(
        sorted.map((e) => e.code).toList(),
        equals(<String>['B', 'BA', 'BI', 'AB', 'K']),
      );
    });
  });

  group('LicensePlateStats', () {
    test('computes counts, streaks, subdivisions, and badges', () {
      const catalog = <LicensePlateCatalogItem>[
        LicensePlateCatalogItem(
          id: 'p-1',
          countryCode: 'DE',
          code: 'B',
          regionName: 'Berlin',
          subdivision: 'Berlin',
          category: LicensePlateCategory.regular,
          communityFinderCount: 1,
        ),
        LicensePlateCatalogItem(
          id: 'p-2',
          countryCode: 'DE',
          code: 'HH',
          regionName: 'Hamburg',
          subdivision: 'Hamburg',
          category: LicensePlateCategory.regular,
          communityFinderCount: 1,
        ),
        LicensePlateCatalogItem(
          id: 'p-3',
          countryCode: 'DE',
          code: 'MON',
          regionName: 'Städteregion Aachen',
          subdivision: 'Nordrhein-Westfalen',
          category: LicensePlateCategory.altkennzeichen,
          communityFinderCount: 1,
        ),
        LicensePlateCatalogItem(
          id: 'p-4',
          countryCode: 'DE',
          code: 'AC',
          regionName: 'Städteregion Aachen',
          subdivision: 'Nordrhein-Westfalen',
          category: LicensePlateCategory.regular,
          communityFinderCount: 0,
        ),
      ];

      final catches = <LicensePlateUserCatch>[
        const LicensePlateUserCatch(
          id: 'c-1',
          plateId: 'p-1',
          countryCode: 'DE',
          code: 'B',
          regionName: 'Berlin',
          subdivision: 'Berlin',
          category: LicensePlateCategory.regular,
          caughtAt: '2026-12-30T10:00:00+01:00',
          timezone: 'Europe/Berlin',
          hasCoordinates: true,
        ),
        const LicensePlateUserCatch(
          id: 'c-2',
          plateId: 'p-3',
          countryCode: 'DE',
          code: 'MON',
          regionName: 'Städteregion Aachen',
          subdivision: 'Nordrhein-Westfalen',
          category: LicensePlateCategory.altkennzeichen,
          caughtAt: '2026-12-29T10:00:00+01:00',
          timezone: 'Europe/Berlin',
        ),
      ];

      final stats = LicensePlateStats.compute(
        catalog: catalog,
        catches: catches,
        now: DateTime.utc(2026, 12, 30, 12),
        displayTimezone: 'Europe/Berlin',
      );

      expect(stats.caughtCount, 2);
      expect(stats.regularCaught, 1);
      expect(stats.altCaught, 1);
      expect(stats.completedSubdivisions, 1); // Berlin 1/1
      expect(stats.startedSubdivisions, 2); // Berlin + NRW
      expect(stats.gpsCatchCount, 1);
      expect(stats.badges.any((b) => b.id == 'state_1' && b.unlocked), isTrue);
      expect(stats.badges.any((b) => b.id.startsWith('streak_')), isFalse);
    });
  });

  group('Vector map projection aspect ratio', () {
    test(
      'mercatorY uses degrees so Germany keeps realistic portrait ratio',
      () {
        const minLng = 5.87;
        const maxLng = 15.04;
        const minLat = 47.27;
        const maxLat = 55.06;
        final geoW = maxLng - minLng;
        final geoH = mercatorY(maxLat) - mercatorY(minLat);
        final ratio = geoW / geoH;
        // Real Germany width/height in Web Mercator is ~0.73 (portrait).
        expect(ratio, greaterThan(0.6));
        expect(ratio, lessThan(0.9));
      },
    );
  });

  group('originName & OCR models', () {
    test(
      'formats Altkennzeichen, regular with originName, and special plates',
      () {
        const cas = LicensePlateCatalogItem(
          id: 'p-cas',
          countryCode: 'DE',
          code: 'CAS',
          regionName: 'Kreis Recklinghausen',
          originName: 'Castrop-Rauxel',
          subdivision: 'Nordrhein-Westfalen',
          category: LicensePlateCategory.altkennzeichen,
          communityFinderCount: 0,
        );
        expect(cas.displayTitle, 'Castrop-Rauxel');
        expect(
          cas.displaySubtitle,
          'Kreis Recklinghausen · Nordrhein-Westfalen',
        );
        expect(
          filterAndSortLicensePlates(<LicensePlateCatalogItem>[cas], 'castrop'),
          equals(<LicensePlateCatalogItem>[cas]),
        );

        const aa = LicensePlateCatalogItem(
          id: 'p-aa',
          countryCode: 'DE',
          code: 'AA',
          regionName: 'Ostalbkreis',
          originName: 'Aalen',
          subdivision: 'Baden-Württemberg',
          category: LicensePlateCategory.regular,
          communityFinderCount: 0,
        );
        expect(aa.displayTitle, 'Ostalbkreis');
        expect(aa.displaySubtitle, 'Aalen · Baden-Württemberg');

        const bp = LicensePlateCatalogItem(
          id: 'p-bp',
          countryCode: 'DE',
          code: 'BP',
          regionName: 'Bundespolizei',
          subdivision: 'Bundesweit',
          category: LicensePlateCategory.special,
          communityFinderCount: 0,
        );
        expect(bp.displayTitle, 'Bundespolizei');
        expect(bp.displaySubtitle, 'Bundesweit · Behörden');
        expect(
          LicensePlateCategory.fromApi('special'),
          LicensePlateCategory.special,
        );
      },
    );

    test('parses OCR response and ocrAvailable flag', () {
      final settings = LicensePlateSettings.fromJson(<String, dynamic>{
        'gpsMode': 'approx',
        'gpsVisibility': 'all',
        'onboardingCompleted': true,
        'ocrAvailable': true,
      });
      expect(settings.ocrAvailable, isTrue);

      final ocr = LicensePlateOcrResult.fromJson(<String, dynamic>{
        'rawPlate': 'MON AB 12',
        'candidates': <dynamic>[
          <String, dynamic>{
            'plateId': 'p-mon',
            'code': 'MON',
            'regionName': 'Städteregion Aachen',
            'originName': 'Monschau',
            'subdivision': 'Nordrhein-Westfalen',
            'score': 0.94,
            'alreadyCaught': false,
          },
        ],
      });
      expect(ocr.rawPlate, 'MON AB 12');
      expect(ocr.candidates.single.code, 'MON');
      expect(ocr.candidates.single.originName, 'Monschau');
    });
  });

  group('Geo matching', () {
    test('matches combined and special German district names', () {
      const candidates = <GeoRegion>[
        GeoRegion(
          id: '09761',
          name: 'Augsburg',
          type: 'Kreisfreie Stadt',
          state: 'Bayern',
          polygons: <List<GeoRing>>[],
          bounds: GeoBounds(minLng: 0, maxLng: 1, minLat: 0, maxLat: 1),
          normalizedName: 'augsburg',
        ),
        GeoRegion(
          id: '09772',
          name: 'Augsburg',
          type: 'Landkreis',
          state: 'Bayern',
          polygons: <List<GeoRing>>[],
          bounds: GeoBounds(minLng: 0, maxLng: 1, minLat: 0, maxLat: 1),
          normalizedName: 'augsburg',
        ),
        GeoRegion(
          id: '09373',
          name: 'Neumarkt i.d.OPf.',
          type: 'Landkreis',
          state: 'Bayern',
          polygons: <List<GeoRing>>[],
          bounds: GeoBounds(minLng: 0, maxLng: 1, minLat: 0, maxLat: 1),
          normalizedName: 'neumarkt',
        ),
      ];

      expect(
        matchRegionToDistricts(
          'Stadt Augsburg / Landkreis Augsburg',
          candidates,
        ),
        containsAll(<String>['09761', '09772']),
      );
      expect(
        matchRegionToDistricts(
          'Landkreis Neumarkt in der Oberpfalz',
          candidates,
        ),
        equals(<String>['09373']),
      );
    });
  });

  group('LicensePlateUserProfile parsing', () {
    test('parses player profile response without photos', () {
      final profile = LicensePlateUserProfile.fromJson(<String, dynamic>{
        'user': <String, dynamic>{
          'id': 'u-2',
          'displayName': 'Alex',
          'image': null,
        },
        'country': 'DE',
        'isMe': false,
        'canViewMap': true,
        'rank': <String, dynamic>{'rank': 2, 'score': 15, 'reachedAt': null},
        'globalRank': <String, dynamic>{
          'rank': 2,
          'score': 15,
          'reachedAt': null,
        },
        'countries': <dynamic>[
          <String, dynamic>{
            'code': 'DE',
            'name': 'Deutschland',
            'totalPlates': 712,
            'caughtCount': 15,
          },
        ],
        'catches': <dynamic>[
          <String, dynamic>{
            'id': 'c-1',
            'plateId': 'p-1',
            'countryCode': 'DE',
            'code': 'K',
            'regionName': 'Stadt Köln',
            'subdivision': 'Nordrhein-Westfalen',
            'category': 'regular',
            'caughtAt': '2026-12-30T10:00:00+01:00',
            'timezone': 'Europe/Berlin',
            'hasCoordinates': true,
          },
        ],
      });
      expect(profile.user.displayName, 'Alex');
      expect(profile.rank?.rank, 2);
      expect(profile.canViewMap, isTrue);
      expect(profile.catches.single.hasCoordinates, isTrue);
    });
  });

  group('LicensePlateSettings, displayMode, rarity & notifications', () {
    test('parses extended settings with safe defaults', () {
      final settings = LicensePlateSettings.fromJson(<String, dynamic>{
        'gpsMode': 'approx',
        'gpsVisibility': 'all',
        'onboardingCompleted': true,
        'displayMode': 'origin_first',
        'notificationMode': 'daily_digest',
        'defaultTab': 'collection',
        'defaultCollectionView': 'subdivisions',
        'notificationOnboardingCompleted': true,
        'ocrAvailable': true,
      });

      expect(settings.displayMode, LicensePlateDisplayMode.originFirst);
      expect(
        settings.notificationMode,
        LicensePlateNotificationMode.dailyDigest,
      );
      expect(settings.defaultTab, LicensePlateDefaultTab.collection);
      expect(
        settings.defaultCollectionView,
        LicensePlateDefaultCollectionView.subdivisions,
      );
      expect(settings.notificationOnboardingCompleted, isTrue);
      expect(settings.ocrAvailable, isTrue);
    });

    test(
      'switches regular display order while keeping Altkennzeichen origin-first',
      () {
        expect(
          formatPlateDisplayTitle(
            regionName: 'Ostalbkreis',
            originName: 'Aalen',
            category: LicensePlateCategory.regular,
            displayMode: LicensePlateDisplayMode.districtFirst,
          ),
          'Ostalbkreis',
        );
        expect(
          formatPlateDisplaySubtitle(
            regionName: 'Ostalbkreis',
            originName: 'Aalen',
            subdivision: 'Baden-Württemberg',
            category: LicensePlateCategory.regular,
            displayMode: LicensePlateDisplayMode.districtFirst,
          ),
          'Aalen · Baden-Württemberg',
        );
        expect(
          formatPlateDisplayTitle(
            regionName: 'Ostalbkreis',
            originName: 'Aalen',
            category: LicensePlateCategory.regular,
            displayMode: LicensePlateDisplayMode.originFirst,
          ),
          'Aalen',
        );
        expect(
          formatPlateDisplaySubtitle(
            regionName: 'Ostalbkreis',
            originName: 'Aalen',
            subdivision: 'Baden-Württemberg',
            category: LicensePlateCategory.regular,
            displayMode: LicensePlateDisplayMode.originFirst,
          ),
          'Ostalbkreis · Baden-Württemberg',
        );
        expect(
          formatPlateDisplayTitle(
            regionName: 'Kreis Recklinghausen',
            originName: 'Castrop-Rauxel',
            category: LicensePlateCategory.altkennzeichen,
            displayMode: LicensePlateDisplayMode.districtFirst,
          ),
          'Castrop-Rauxel',
        );
      },
    );

    test('classifies and formats KBA vehicle counts', () {
      expect(
        LicensePlateRarity.fromVehicleCount(null),
        LicensePlateRarity.unknown,
      );
      expect(
        LicensePlateRarity.fromVehicleCount(23788),
        LicensePlateRarity.veryRare,
      );
      expect(
        LicensePlateRarity.fromVehicleCount(95000),
        LicensePlateRarity.rare,
      );
      expect(
        LicensePlateRarity.fromVehicleCount(150000),
        LicensePlateRarity.uncommon,
      );
      expect(
        LicensePlateRarity.fromVehicleCount(280000),
        LicensePlateRarity.common,
      );
      expect(
        LicensePlateRarity.fromVehicleCount(1502052),
        LicensePlateRarity.veryCommon,
      );
      expect(formatVehicleCount(23788), '23.788 Kfz');
      expect(formatVehicleCount(1502052), '1,50 Mio. Kfz');
    });

    test('resolves notification routes for license plate events', () {
      expect(
        NotificationTypeLabel.route(
          'license_plate_found',
          <NotificationRelation>[
            const NotificationRelation(
              relation: 'plate',
              object: 'LicensePlate',
              identifier: 'plate-123',
            ),
          ],
        ),
        '/arcade/kennzeichensammler/plate/plate-123',
      );
      expect(
        NotificationTypeLabel.route(
          'license_plate_daily_digest',
          <NotificationRelation>[
            const NotificationRelation(
              relation: 'digest_date',
              object: 'LicensePlateDigest',
              identifier: '2026-12-31',
            ),
          ],
        ),
        '/arcade/kennzeichensammler',
      );
    });
  });
}
