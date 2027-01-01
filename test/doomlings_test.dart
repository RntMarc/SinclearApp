import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sinclear_beyond/core/config/notification_config.dart';
import 'package:sinclear_beyond/core/network/api_client.dart';
import 'package:sinclear_beyond/core/storage/token_storage.dart';
import 'package:sinclear_beyond/features/auth/services/auth_service.dart';
import 'package:sinclear_beyond/features/doomlings/models/doomlings_models.dart';
import 'package:sinclear_beyond/features/doomlings/services/doomlings_card_cache_service.dart';
import 'package:sinclear_beyond/features/notifications/models/notification_item.dart';
import 'package:sinclear_beyond/features/notifications/services/notification_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DoomlingsCard & language switching', () {
    test('defaults to English and switches cleanly to German', () {
      final card = DoomlingsCard.fromJson({
        'cardKey': 'trait-echolocation',
        'edition': 'first_edition',
        'cardType': 'trait',
        'subtypes': ['dominant', 'persistent'],
        'colors': ['blue'],
        'points': 4,
        'copies': 1,
        'imageHash': 'abc123',
        'en': {
          'name': 'Echolocation',
          'text': 'Draw 1 card at the start of your turn.',
          'flavor': '',
        },
        'de': {
          'name': 'Echoortung',
          'text': 'Ziehe zu Beginn deines Zuges 1 Karte.',
          'flavor': '',
        },
      });

      expect(card.isDominant, isTrue);
      expect(card.pointsLabel, '4');
      expect(card.name(DoomlingsCardLanguage.english), 'Echolocation');
      expect(card.name(DoomlingsCardLanguage.german), 'Echoortung');
      expect(
        card.text(DoomlingsCardLanguage.german),
        'Ziehe zu Beginn deines Zuges 1 Karte.',
      );
    });
  });

  group('DoomlingsCardCacheService remote cache invalidation', () {
    test(
      'syncCacheGeneration clears cached catalog on higher generation',
      () async {
        SharedPreferences.setMockInitialValues({});
        final cache = DoomlingsCardCacheService(
          apiBaseUrl: 'https://example.test/api/v2',
          auth: AuthService(
            api: ApiClient(baseUrl: 'https://example.test/api/v2'),
            storage: TokenStorage(),
          ),
          enableDiskCache: false,
        );

        await cache.ensureInitialized();
        expect(cache.cacheGeneration, 1);
        expect(cache.language, DoomlingsCardLanguage.english);

        await cache.writeCachedCatalog({
          'meta': {'cacheGeneration': 1, 'cardCount': 1},
          'cards': [
            {
              'cardKey': 'trait-adorable',
              'cardType': 'trait',
              'en': {'name': 'Adorable', 'text': ''},
              'de': {'name': 'Bezaubernd', 'text': ''},
            },
          ],
        });
        expect((await cache.readCachedCatalog())?.cards.length, 1);

        var notified = 0;
        cache.addListener(() => notified++);

        // Same generation -> no wipe
        expect(await cache.syncCacheGeneration(1), isFalse);
        expect((await cache.readCachedCatalog())?.cards.length, 1);

        // Admin bumped cacheGeneration remotely -> wipes local catalog cache!
        expect(await cache.syncCacheGeneration(2), isTrue);
        expect(cache.cacheGeneration, 2);
        expect(await cache.readCachedCatalog(), isNull);
        expect(notified, greaterThan(0));

        // Language setting persists
        await cache.setLanguage(DoomlingsCardLanguage.german);
        expect(cache.language, DoomlingsCardLanguage.german);
      },
    );
  });

  group('Doomlings notifications & routes', () {
    test('maps Doomlings notification types to correct routes and titles', () {
      const matchRel = [
        NotificationRelation(
          relation: 'doomlings_match',
          object: 'DoomlingsMatch',
          identifier: 'match-42',
        ),
      ];
      expect(
        NotificationTypeLabel.route('doomlings_invite', matchRel),
        '/arcade/doomlings/matches/match-42',
      );
      expect(
        NotificationTypeLabel.route('doomlings_your_turn', matchRel),
        '/arcade/doomlings/matches/match-42',
      );
      expect(
        NotificationTypeLabel.route('doomlings_match_ended', matchRel),
        '/arcade/doomlings/matches/match-42',
      );
      expect(
        NotificationTypeLabel.route('doomlings_tabletop_added', const []),
        '/karriere/doomlings',
      );
      expect(
        NotificationTypeLabel.title('doomlings_your_turn'),
        'Du bist dran in Doomlings!',
      );
    });

    test('tracks unread Doomlings notifications per match', () async {
      final service = NotificationService(
        api: ApiClient(baseUrl: 'https://example.test/api/v2'),
      );
      addTearDown(service.dispose);

      expect(service.hasUnreadDoomlings, isFalse);
      expect(service.unreadIdsForDoomlingsMatch('match-42'), isEmpty);

      await service.registerIncoming(
        NotificationItem(
          id: 'notif-1',
          type: 'doomlings_your_turn',
          isRead: false,
          createdAt: DateTime.utc(2027, 1, 1, 12, 0),
          data: const [
            NotificationRelation(
              relation: 'doomlings_match',
              object: 'DoomlingsMatch',
              identifier: 'match-42',
            ),
          ],
        ),
      );
      await service.registerIncoming(
        NotificationItem(
          id: 'notif-2',
          type: 'doomlings_invite',
          isRead: false,
          createdAt: DateTime.utc(2027, 1, 1, 12, 5),
          data: const [
            NotificationRelation(
              relation: 'doomlings_match',
              object: 'DoomlingsMatch',
              identifier: 'match-99',
            ),
          ],
        ),
      );

      expect(service.hasUnreadDoomlings, isTrue);
      expect(service.unreadIdsForDoomlingsMatch('match-42'), ['notif-1']);
      expect(service.unreadIdsForDoomlingsMatch('match-99'), ['notif-2']);
      expect(service.unreadIdsForDoomlingsMatch('other'), isEmpty);
    });
  });
}
