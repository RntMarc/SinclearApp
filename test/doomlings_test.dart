import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sinclear_beyond/core/config/notification_config.dart';
import 'package:sinclear_beyond/core/network/api_client.dart';
import 'package:sinclear_beyond/core/storage/token_storage.dart';
import 'package:sinclear_beyond/features/auth/services/auth_service.dart';
import 'package:sinclear_beyond/features/doomlings/models/doomlings_models.dart';
import 'package:sinclear_beyond/features/doomlings/screens/doomlings_match_screen.dart';
import 'package:sinclear_beyond/features/doomlings/services/doomlings_card_cache_service.dart';
import 'package:sinclear_beyond/features/doomlings/services/doomlings_service.dart';
import 'package:sinclear_beyond/features/doomlings/widgets/doomlings_era_tracker.dart';
import 'package:sinclear_beyond/features/doomlings/widgets/doomlings_event_log.dart';
import 'package:sinclear_beyond/features/doomlings/widgets/doomlings_table_animations.dart';
import 'package:sinclear_beyond/features/doomlings/widgets/doomlings_trait_piles.dart';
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

  group('DoomlingsService realtime reload rules', () {
    DoomlingsMatchDetail makeMatch({
      required String status,
      required int stateVersion,
    }) => DoomlingsMatchDetail.fromJson({
      'id': 'match-1',
      'title': 'Test',
      'mode': 'live',
      'status': status,
      'stateVersion': stateVersion,
      'currentEra': 1,
      'catastropheCount': 0,
      'phase': status == 'lobby' ? 'lobby' : 'player_turn',
      'timezone': 'Europe/Berlin',
      'players': const [],
      'events': const [],
    });

    test('reloads lobby events even when stateVersion did not change', () {
      final lobby = makeMatch(status: 'lobby', stateVersion: 1);
      expect(
        DoomlingsService.shouldReloadMatch(
          current: lobby,
          remoteVersion: 1,
          eventType: 'player_joined',
        ),
        isTrue,
      );
    });

    test('reloads active match on higher stateVersion or match_deleted', () {
      final active = makeMatch(status: 'active', stateVersion: 5);
      expect(
        DoomlingsService.shouldReloadMatch(
          current: active,
          remoteVersion: 5,
          eventType: 'action_applied',
        ),
        isFalse,
      );
      expect(
        DoomlingsService.shouldReloadMatch(
          current: active,
          remoteVersion: 6,
          eventType: 'action_applied',
        ),
        isTrue,
      );
      expect(
        DoomlingsService.shouldReloadMatch(
          current: active,
          remoteVersion: 5,
          eventType: 'match_deleted',
        ),
        isTrue,
      );
    });
  });

  group('Doomlings color-grouped trait piles', () {
    DoomlingsCard card(
      String key,
      List<String> colors, {
      List<String> subtypes = const [],
    }) => DoomlingsCard.fromJson({
      'cardKey': key,
      'cardType': 'trait',
      'colors': colors,
      'subtypes': subtypes,
      'en': {'name': key, 'text': ''},
      'de': {'name': key, 'text': ''},
    });

    test('groups dominants separately first, then color buckets and multi', () {
      final byKey = <String, DoomlingsCard>{
        't-dom': card('t-dom', ['red'], subtypes: const ['dominant']),
        't-red': card('t-red', ['red']),
        't-blue': card('t-blue', ['blue']),
        't-dual': card('t-dual', ['green', 'purple']),
        't-cl': card('t-cl', ['colorless']),
        't-blue-2': card('t-blue-2', ['blue']),
      };

      final groups = groupDoomlingsTraitsByColor([
        't-cl',
        't-red',
        't-dom',
        't-dual',
        't-blue',
        't-blue-2',
      ], byKey);

      expect(groups.map((g) => g.bucketKey).toList(), [
        'dominant',
        'blue',
        'red',
        'multi',
        'colorless',
      ]);
      expect(groups[0].label, 'Dominant');
      expect(groups[0].cardKeys, ['t-dom']);
      expect(groups[1].cardKeys, ['t-blue', 't-blue-2']);
      expect(groups[3].label, 'Mehrfarbig');
      expect(groups[3].cardKeys, ['t-dual']);
    });
  });

  group('Doomlings prompt classification & transition diff', () {
    test('distinguishes own-hand prompts from opponent-hand prompts', () {
      expect(isDoomlingsOwnHandPrompt({'op': 'discard_hand'}), isTrue);
      expect(isDoomlingsOwnHandPrompt({'op': 'stabilize_discard'}), isTrue);
      expect(isDoomlingsOwnHandPrompt({'op': 'give_hand_card'}), isTrue);
      expect(isDoomlingsOwnHandPrompt({'op': 'play_hand_card_now'}), isTrue);
      expect(isDoomlingsOwnHandPrompt({'op': 'brave_actor_steal'}), isFalse);
      expect(isDoomlingsOwnHandPrompt({'op': 'nosy_steal_and_play'}), isFalse);
      expect(
        isDoomlingsOwnHandPrompt({'op': 'replay_action_from_pile'}),
        isFalse,
      );
      expect(isDoomlingsOwnHandPrompt(null), isFalse);
    });

    test('detects played, discarded, drawn cards, turn & age changes', () {
      DoomlingsMatchDetail snapshot({
        required int version,
        required String ageKey,
        required int waitingSeat,
        required List<String> hand,
        required List<String> pile,
        List<Map<String, dynamic>> events = const [],
        List<String> cats = const [],
      }) => DoomlingsMatchDetail.fromJson({
        'id': 'm-1',
        'title': 'Live',
        'mode': 'live',
        'status': 'active',
        'stateVersion': version,
        'currentEra': 1,
        'catastropheCount': cats.length,
        'phase': 'player_turn',
        'players': const [],
        'events': events,
        'state': {
          'phase': 'player_turn',
          'currentEra': 1,
          'currentAgeKey': ageKey,
          'catastrophesRevealed': cats,
          'traitDeckCount': 50,
          'discardPileCount': 2,
          'ageDeckRemaining': 8,
          'firstPlayerSeat': 0,
          'activePlayerSeat': waitingSeat,
          'waitingOnSeat': waitingSeat,
          'viewerSeat': 0,
          'players': [
            {
              'seatIndex': 0,
              'userId': 'u-0',
              'username': 'Alice',
              'displayName': 'Alice',
              'genePool': 5,
              'handCount': hand.length,
              'hand': hand,
              'traitPile': pile,
              'dominantCount': 0,
              'denialActive': false,
            },
            {
              'seatIndex': 1,
              'userId': 'u-1',
              'username': 'Bob',
              'displayName': 'Bob',
              'genePool': 5,
              'handCount': 4,
              'traitPile': const [],
              'dominantCount': 0,
              'denialActive': false,
            },
          ],
        },
      });

      final prev = snapshot(
        version: 2,
        ageKey: 'age-birth',
        waitingSeat: 0,
        hand: ['t-a', 't-a', 't-b'],
        pile: ['t-old'],
        events: [
          {'seq': 1, 'eventType': 'match_started', 'payload': {}},
        ],
      );
      final next = snapshot(
        version: 3,
        ageKey: 'cat-ice-age',
        waitingSeat: 1,
        hand: ['t-c', 't-d'],
        pile: ['t-old', 't-a'],
        cats: ['cat-ice-age'],
        events: [
          {'seq': 1, 'eventType': 'match_started', 'payload': {}},
          {
            'seq': 2,
            'actorUserId': 'u-1',
            'eventType': 'trait_played',
            'payload': {'cardKey': 't-opp'},
          },
        ],
      );

      final diff = analyzeDoomlingsTransition(prev, next, const {});
      expect(diff.revealedAgeKey, 'cat-ice-age');
      expect(diff.revealedIsCatastrophe, isTrue);
      expect(diff.turnChangedFromSeat, 0);
      expect(diff.turnChangedToSeat, 1);
      expect(diff.viewerDrawnCount, 2);
      expect(diff.viewerPlayedCardKeys, ['t-a']);
      expect(diff.viewerDiscardedCardKeys, ['t-a', 't-b']);
      expect(diff.opponentPlayed.length, 1);
      expect(diff.opponentPlayed.first.seatIndex, 1);
      expect(diff.opponentPlayed.first.cardKey, 't-opp');
    });
  });

  group('Doomlings 3x4 era progress tracker', () {
    DoomlingsGameState makeState({
      required int ageDeckRemaining,
      required List<List<String>> eras,
      List<String> cats = const [],
      String phase = 'player_turn',
    }) => DoomlingsGameState.fromJson({
      'phase': phase,
      'currentEra': (cats.length + 1).clamp(1, 3),
      'currentAgeKey': eras.expand((e) => e).lastOrNull ?? 'age-birth-of-life',
      'eras': eras,
      'catastrophesRevealed': cats,
      'traitDeckCount': 40,
      'discardPileCount': 0,
      'ageDeckRemaining': ageDeckRemaining,
      'firstPlayerSeat': 0,
      'activePlayerSeat': 0,
      'players': const [],
    });

    test('parses eras and starts at 0/12 with 4 remaining in pile 1', () {
      final state = makeState(
        ageDeckRemaining: 12,
        eras: [
          ['age-birth-of-life'],
          const [],
          const [],
        ],
      );
      expect(state.eras[0], ['age-birth-of-life']);
      final progress = computeDoomlingsEraProgress(state, const {});
      expect(progress.consumedTotal, 0);
      expect(progress.activePileIndex, 0);
      expect(progress.remainingInActivePile, 4);
      expect(progress.nextCatastropheGuaranteed, isFalse);
      expect(progress.activePileCatastrophePassed, isFalse);
    });

    test(
      'flags guaranteed catastrophe when 3/4 in pile have no catastrophe',
      () {
        final state = makeState(
          ageDeckRemaining: 9,
          eras: [
            ['age-birth-of-life', 'age-1', 'age-2', 'age-3'],
            const [],
            const [],
          ],
        );
        final progress = computeDoomlingsEraProgress(state, const {});
        expect(progress.consumedTotal, 3);
        expect(progress.activePileIndex, 0);
        expect(progress.remainingInActivePile, 1);
        expect(progress.nextCatastropheGuaranteed, isTrue);
        expect(progress.nextCatastropheNumber, 1);
      },
    );

    test('marks remaining cards in pile as safe after early catastrophe', () {
      final state = makeState(
        ageDeckRemaining: 10,
        eras: [
          ['age-birth-of-life', 'age-1', 'cat-1'],
          const [],
          const [],
        ],
        cats: ['cat-1'],
      );
      final progress = computeDoomlingsEraProgress(state, const {});
      expect(progress.consumedTotal, 2);
      expect(progress.activePileIndex, 0);
      expect(progress.activePileCatastrophePassed, isTrue);
      expect(progress.remainingInActivePile, 2);
      expect(progress.nextCatastropheGuaranteed, isFalse);
      expect(progress.piles[0].slots, [
        DoomlingsEraSlotKind.age,
        DoomlingsEraSlotKind.catastrophe,
        DoomlingsEraSlotKind.unrevealed,
        DoomlingsEraSlotKind.unrevealed,
      ]);
    });

    test(
      'flags guaranteed World End on 11/12 with 2 catastrophes revealed',
      () {
        final state = makeState(
          ageDeckRemaining: 1,
          eras: [
            ['age-birth-of-life', 'age-1', 'age-2', 'age-3', 'cat-1'],
            ['age-4', 'age-5', 'age-6', 'cat-2'],
            ['age-7', 'age-8', 'age-9'],
          ],
          cats: ['cat-1', 'cat-2'],
        );
        final progress = computeDoomlingsEraProgress(state, const {});
        expect(progress.consumedTotal, 11);
        expect(progress.activePileIndex, 2);
        expect(progress.nextCatastropheGuaranteed, isTrue);
        expect(progress.nextCatastropheNumber, 3);
      },
    );

    test(
      'ignores age-the-birth-of-life so Age of Dracula is never mislabeled as catastrophe',
      () {
        final byKey = <String, DoomlingsCard>{
          'age-the-birth-of-life': DoomlingsCard.fromJson({
            'cardKey': 'age-the-birth-of-life',
            'cardType': 'age',
            'en': {'name': 'The Birth of Life', 'text': ''},
            'de': {'name': 'Die Geburt des Lebens', 'text': ''},
          }),
          'age-age-of-dracula': DoomlingsCard.fromJson({
            'cardKey': 'age-age-of-dracula',
            'cardType': 'age',
            'en': {'name': 'Age of Dracula', 'text': ''},
            'de': {'name': 'Zeitalter von Dracula', 'text': ''},
          }),
          'catastrophe-ice-age': DoomlingsCard.fromJson({
            'cardKey': 'catastrophe-ice-age',
            'cardType': 'catastrophe',
            'en': {'name': 'Ice Age', 'text': ''},
            'de': {'name': 'Eiszeit', 'text': ''},
          }),
        };
        final state = makeState(
          ageDeckRemaining: 7,
          eras: [
            [
              'age-the-birth-of-life',
              'age-1',
              'age-2',
              'age-3',
              'catastrophe-ice-age',
            ],
            ['age-age-of-dracula'],
            const [],
          ],
          cats: ['catastrophe-ice-age'],
        );
        final progress = computeDoomlingsEraProgress(state, byKey);
        expect(progress.consumedTotal, 5);
        expect(progress.piles[0].slots, [
          DoomlingsEraSlotKind.age,
          DoomlingsEraSlotKind.age,
          DoomlingsEraSlotKind.age,
          DoomlingsEraSlotKind.catastrophe,
        ]);
        expect(progress.piles[1].slots[0], DoomlingsEraSlotKind.age);
      },
    );
  });

  group('Doomlings discard pile & chronological event log', () {
    test('parses discardPile and formats events chronologically', () {
      final state = DoomlingsGameState.fromJson({
        'phase': 'player_turn',
        'currentEra': 1,
        'currentAgeKey': 'age-the-birth-of-life',
        'catastrophesRevealed': const [],
        'traitDeckCount': 30,
        'discardPile': ['trait-bark', 'trait-adorable'],
        'discardPileCount': 2,
        'discardTopCardKey': 'trait-adorable',
        'ageDeckRemaining': 12,
        'firstPlayerSeat': 0,
        'activePlayerSeat': 0,
        'players': const [],
      });
      expect(state.discardPile, ['trait-bark', 'trait-adorable']);

      final players = [
        DoomlingsMatchPlayer.fromJson({
          'seatIndex': 0,
          'userId': 'u-1',
          'displayName': 'Marc',
        }),
      ];
      final byKey = {
        'trait-adorable': DoomlingsCard.fromJson({
          'cardKey': 'trait-adorable',
          'cardType': 'trait',
          'en': {'name': 'Adorable', 'text': ''},
          'de': {'name': 'Bezaubernd', 'text': ''},
        }),
      };

      final log = formatDoomlingsEventLog(
        events: [
          {
            'seq': 2,
            'actorUserId': 'u-1',
            'eventType': 'trait_played',
            'payload': {'cardKey': 'trait-adorable'},
          },
          {'seq': 1, 'eventType': 'match_started', 'payload': {}},
        ],
        players: players,
        byKey: byKey,
        lang: DoomlingsCardLanguage.english,
      );
      expect(log.map((e) => e.seq).toList(), [1, 2]);
      expect(log[1].summary, contains('Marc'));
      expect(log[1].summary, contains('Adorable'));
      expect(log[1].summary, contains('Trait Pile'));
    });
  });
}
