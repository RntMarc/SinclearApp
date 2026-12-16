import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sinclear_beyond/core/network/api_client.dart';
import 'package:sinclear_beyond/core/storage/token_storage.dart';
import 'package:sinclear_beyond/design/design_variant.dart';
import 'package:sinclear_beyond/design/theme/design_theme.dart';
import 'package:sinclear_beyond/design/widgets/foundation/design_text.dart';
import 'package:sinclear_beyond/features/auth/services/auth_service.dart';
import 'package:sinclear_beyond/features/games/models/game_models.dart';
import 'package:sinclear_beyond/features/games/models/minecraft_overview.dart';
import 'package:sinclear_beyond/features/games/models/minecraft_telemetry.dart';
import 'package:sinclear_beyond/features/games/screens/minecraft_stat_list_screen.dart';
import 'package:sinclear_beyond/features/games/services/games_service.dart';
import 'package:sinclear_beyond/features/games/utils/minecraft_advancements.dart';
import 'package:sinclear_beyond/features/games/utils/minecraft_stats_sort.dart';
import 'package:sinclear_beyond/features/games/widgets/minecraft_achievements_view.dart';
import 'package:sinclear_beyond/features/games/widgets/minecraft_overview_tab.dart';
import 'package:sinclear_beyond/features/games/widgets/minecraft_sessions_view.dart';
import 'package:sinclear_beyond/features/settings/models/minecraft_preferences.dart';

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
}

class _FakeAuth extends AuthService {
  _FakeAuth(ApiClient api) : super(api: api, storage: TokenStorage());

  @override
  Future<String> getAccessToken() async => 'test-token';
}

Widget _wrap(Widget child) {
  return DesignScope(
    variant: ValueNotifier<DesignVariant>(DesignVariant.materiaPop),
    child: MaterialApp(home: Scaffold(body: child)),
  );
}

Map<String, dynamic> _sessionJson({String id = 's1'}) => <String, dynamic>{
  'id': id,
  'serverId': 'survival-1',
  'world': 'world',
  'startedAt': '2026-12-14T18:00:00Z',
  'endedAt': '2026-12-14T20:00:00Z',
  'durationTicks': 144000,
  'durationSeconds': 7200,
  'stats': <String, dynamic>{
    'minecraft:custom': <String, dynamic>{'minecraft:play_time': 144000},
    'minecraft:mined': <String, dynamic>{
      'minecraft:netherrack': 4210,
      'minecraft:stone': 12,
    },
  },
};

MinecraftStats _stats() {
  return const MinecraftStats(
    sources: <MinecraftStatsSource>[
      MinecraftStatsSource(
        serverId: 'survival-1',
        world: 'world',
        collectedAt: '2026-11-27T21:00:00Z',
        stats: <String, Map<String, int>>{
          'minecraft:custom': <String, int>{
            'minecraft:play_time': 72000,
            'minecraft:deaths': 3,
            'minecraft:mob_kills': 14,
          },
          'minecraft:mined': <String, int>{
            'minecraft:stone': 100,
            'minecraft:dirt': 20,
            'minecraft:netherrack': 4210,
          },
          'minecraft:killed': <String, int>{
            'minecraft:zombie': 10,
            'minecraft:skeleton': 3,
          },
        },
      ),
    ],
  );
}

void main() {
  group('Telemetrie-Modelle', () {
    test('parst Sessions mit Delta-Zählern und Top-Einträgen', () {
      final sessions = MinecraftPlayerSessions.fromJson(<String, dynamic>{
        'player': <String, dynamic>{
          'uuid': 'ca48cfb5-bfcb-4f25-bbbf-966cb5892c80',
          'name': 'Notch',
        },
        'sessions': <dynamic>[_sessionJson()],
      });

      expect(sessions.player?.name, 'Notch');
      expect(sessions.sessions, hasLength(1));
      final session = sessions.sessions.single;
      expect(session.durationSeconds, 7200);
      expect(session.topEntries().first.stat, 'minecraft:netherrack');
      expect(session.topEntries().first.value, 4210);
      // play_time wird in den Top-Einträgen ausgeblendet.
      expect(
        session.topEntries().any(
          (entry) => entry.stat == 'minecraft:play_time',
        ),
        isFalse,
      );
    });

    test('parst Advancements, Kategorien und Zusammenfassung', () {
      final data = MinecraftPlayerAdvancements.fromJson(<String, dynamic>{
        'player': <String, dynamic>{
          'uuid': 'ca48cfb5-bfcb-4f25-bbbf-966cb5892c80',
          'name': 'Notch',
        },
        'advancements': <dynamic>[
          <String, dynamic>{
            'key': 'minecraft:story/mine_stone',
            'root': 'minecraft:story/root',
            'titleKey': 'advancements.story.mine_stone.title',
            'title': 'Stone Age',
            'descriptionKey': 'advancements.story.mine_stone.description',
            'description': 'Mine Stone with your new Pickaxe',
            'frame': 'task',
            'done': true,
            'completedAt': '2026-12-14T18:10:00Z',
          },
          <String, dynamic>{
            'key': 'minecraft:nether/root',
            'root': 'minecraft:nether/root',
            'title': 'Nether',
            'frame': 'goal',
            'hidden': true,
            'done': false,
          },
        ],
        'summary': <String, dynamic>{
          'completed': 1,
          'total': 2,
          'byRoot': <String, dynamic>{
            'minecraft:story/root': <String, dynamic>{
              'completed': 1,
              'total': 1,
            },
          },
        },
      });

      expect(data.summary.completed, 1);
      expect(data.summary.total, 2);
      expect(data.advancements.first.categoryKey, 'story');
      expect(data.advancements.last.categoryKey, 'nether');
      expect(data.advancements.last.displayTitle(<String, String>{}), 'Nether');
    });
  });

  group('GamesService-Telemetrie', () {
    late _MockApiClient api;
    late GamesService service;

    setUp(() {
      api = _MockApiClient();
      service = GamesService(api: api, auth: _FakeAuth(api));
    });

    test('minecraftPlayerSessions sendet Server und Limit', () async {
      api.response = <String, dynamic>{
        'data': <String, dynamic>{
          'sessions': <dynamic>[_sessionJson()],
        },
      };

      final result = await service.minecraftPlayerSessions(
        'uuid-1',
        serverId: 'survival-1',
        limit: 3,
      );

      expect(api.paths.single, 'GET /minecraft/players/uuid-1/sessions');
      expect(api.queries.single, <String, String>{
        'serverId': 'survival-1',
        'limit': '3',
      });
      expect(result.sessions, hasLength(1));
    });

    test('minecraftRecentSessions und Advancement-Endpoints', () async {
      api.response = <String, dynamic>{
        'data': <String, dynamic>{
          'sessions': <dynamic>[
            <String, dynamic>{
              ..._sessionJson(),
              'player': <String, dynamic>{
                'uuid': 'p1',
                'name': 'Notch',
                'linkedUserId': 'u1',
              },
            },
          ],
        },
      };
      final sessions = await service.minecraftRecentSessions(
        serverId: 'survival-1',
      );
      expect(api.paths.last, 'GET /minecraft/sessions');
      expect(sessions.single.player?.linkedUserId, 'u1');

      api.response = <String, dynamic>{
        'data': <String, dynamic>{'advancements': <dynamic>[], 'summary': {}},
      };
      await service.minecraftPlayerAdvancements('p1', serverId: 'survival-1');
      expect(api.paths.last, 'GET /minecraft/players/p1/advancements');
      expect(api.queries.last, <String, String>{'serverId': 'survival-1'});

      api.response = <String, dynamic>{
        'data': <String, dynamic>{
          'catalogSize': 126,
          'ranking': <dynamic>[
            <String, dynamic>{
              'rank': 1,
              'uuid': 'p1',
              'name': 'Notch',
              'completedCount': 12,
              'total': 126,
            },
          ],
        },
      };
      final ranking = await service.minecraftAdvancementRanking(
        serverId: 'survival-1',
        limit: 10,
      );
      expect(api.paths.last, 'GET /minecraft/advancements/ranking');
      expect(ranking.ranking.single.completedCount, 12);
    });

    test('parst lastOnlineAt in Ranglisten-Einträgen', () {
      final advancementEntry =
          MinecraftAdvancementRankingEntry.fromJson(<String, dynamic>{
            'rank': 1,
            'uuid': 'p1',
            'name': 'Notch',
            'completedCount': 5,
            'total': 127,
            'lastOnlineAt': '2026-12-14T20:00:00Z',
          });
      expect(advancementEntry.lastOnlineAt, '2026-12-14T20:00:00Z');

      final overviewEntry = MinecraftRankingEntry.fromJson(<String, dynamic>{
        'rank': 1,
        'uuid': 'p1',
        'name': 'Notch',
        'value': 144000,
        'lastOnlineAt': '2026-12-14T20:00:00Z',
      });
      expect(overviewEntry.lastOnlineAt, '2026-12-14T20:00:00Z');
    });
  });

  group('Minecraft-Telemetrie-UI', () {
    testWidgets('Top-Karte öffnet vollständige Liste mit Wert-Sortierung', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _wrap(
          SingleChildScrollView(
            child: MinecraftOverviewTab(
              data: _stats(),
              timezone: 'Europe/Berlin',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Alle anzeigen'), findsNWidgets(2));
      await tester.ensureVisible(find.text('Alle anzeigen').last);
      await tester.tap(find.text('Alle anzeigen').last);
      await tester.pumpAndSettle();

      expect(find.text('Alle Blöcke'), findsOneWidget);
      expect(find.text('Netherrack'), findsOneWidget);
      expect(find.text('4.210'), findsOneWidget);
      expect(find.text('Stein'), findsNothing);
      expect(find.text('Stone'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, 'dirt');
      await tester.pumpAndSettle();
      expect(find.text('Dirt'), findsOneWidget);
      expect(find.text('Stone'), findsNothing);
    });

    testWidgets('Statistikliste sortiert standardmäßig absteigend', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _wrap(
          const MinecraftStatListScreen(
            title: 'Test',
            entries: <MinecraftStatEntry>[
              MinecraftStatEntry(
                category: 'minecraft:mined',
                stat: 'minecraft:dirt',
                value: 20,
              ),
              MinecraftStatEntry(
                category: 'minecraft:mined',
                stat: 'minecraft:stone',
                value: 100,
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      final labels = tester
          .widgetList<DesignText>(find.byType(DesignText))
          .map((text) => text.text)
          .toList();
      expect(labels.indexOf('Stone'), lessThan(labels.indexOf('Dirt')));
    });

    testWidgets('Sessions-Ansicht zeigt Dauer und Delta-Zähler', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _wrap(
          SingleChildScrollView(
            child: MinecraftSessionsView(
              sessions: <MinecraftSession>[
                MinecraftSession.fromJson(_sessionJson()),
              ],
              timezone: 'Europe/Berlin',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('2 Std. 0 Min.'), findsOneWidget);
      expect(find.textContaining('survival-1 · world'), findsOneWidget);
      expect(find.textContaining('Zuletzt abgeschlossen:'), findsOneWidget);
      expect(find.text('Abgebaute Blöcke'), findsOneWidget);
      expect(find.text('Netherrack'), findsOneWidget);
      expect(find.text('4.210'), findsOneWidget);
    });

    testWidgets('Erfolge-Ansicht filtert fehlend/erledigt und übersetzt', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final data = MinecraftPlayerAdvancements.fromJson(<String, dynamic>{
        'advancements': <dynamic>[
          <String, dynamic>{
            'key': 'minecraft:story/mine_stone',
            'root': 'minecraft:story/root',
            'titleKey': 'advancements.story.mine_stone.title',
            'title': 'Stone Age',
            'descriptionKey': 'advancements.story.mine_stone.description',
            'description': 'Mine Stone',
            'frame': 'task',
            'done': true,
            'completedAt': '2026-12-14T18:10:00Z',
          },
          <String, dynamic>{
            'key': 'minecraft:nether/root',
            'root': 'minecraft:nether/root',
            'title': 'Nether',
            'frame': 'goal',
            'hidden': true,
            'done': false,
          },
        ],
        'summary': <String, dynamic>{'completed': 1, 'total': 2},
      });

      await tester.pumpWidget(
        _wrap(
          SingleChildScrollView(
            child: MinecraftAchievementsView(
              data: data,
              translations: const <String, String>{
                'advancements.story.mine_stone.title': 'Steinzeit',
              },
              timezone: 'Europe/Berlin',
              hideHidden: false,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('1 / 2'), findsOneWidget);
      expect(find.text('Steinzeit'), findsOneWidget);
      expect(find.text('Nether'), findsAtLeastNWidgets(1));

      await tester.tap(find.text('Fehlend'));
      await tester.pumpAndSettle();
      expect(find.text('Steinzeit'), findsNothing);
      expect(find.text('Nether'), findsAtLeastNWidgets(1));
      expect(find.text('Story 1/1'), findsOneWidget);
    });

    testWidgets(
      'Erfolge-Ansicht zeigt Geheimnisse in SGA-Schrift und deckt sie per Tap auf',
      (tester) async {
        tester.view.physicalSize = const Size(390, 1600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final data = MinecraftPlayerAdvancements.fromJson(<String, dynamic>{
          'advancements': <dynamic>[
            <String, dynamic>{
              'key': 'minecraft:adventure/secret',
              'root': 'minecraft:adventure/root',
              'titleKey': 'advancements.adventure.secret.title',
              'title': 'Secret',
              'descriptionKey': 'advancements.adventure.secret.description',
              'description': 'Hidden description',
              'frame': 'challenge',
              'hidden': true,
              'done': true,
              'completedAt': '2026-12-14T18:10:00Z',
            },
          ],
          'summary': <String, dynamic>{'completed': 1, 'total': 1},
        });
        const translations = <String, String>{
          'advancements.adventure.secret.title': 'Geheimnis',
          'advancements.adventure.secret.description': 'Beschreibung',
        };

        await tester.pumpWidget(
          _wrap(
            SingleChildScrollView(
              child: MinecraftAchievementsView(
                data: data,
                translations: translations,
                timezone: 'Europe/Berlin',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final spoilerTexts = tester
            .widgetList<DesignText>(find.byType(DesignText))
            .where((text) => text.fontFamily == 'Monocraft')
            .map((text) => text.text)
            .toList();
        expect(
          spoilerTexts,
          containsAll(<String>[
            minecraftEnchantmentText('Geheimnis'),
            minecraftEnchantmentText('Beschreibung'),
          ]),
        );
        expect(find.text('Geheimnis'), findsNothing);

        await tester.tap(find.text(minecraftEnchantmentText('Geheimnis')));
        await tester.pumpAndSettle();
        expect(find.text('Geheimnis'), findsOneWidget);
        expect(find.text('Beschreibung'), findsOneWidget);
        expect(
          tester
              .widgetList<DesignText>(find.byType(DesignText))
              .where((text) => text.fontFamily == 'Monocraft'),
          isEmpty,
        );

        await tester.tap(find.text('Geheimnis'));
        await tester.pumpAndSettle();
        expect(find.text('Geheimnis'), findsNothing);
      },
    );
  });

  test('deutsche und englische Advancement-Assets werden geladen', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final de = await loadMinecraftAdvancementTranslations(MinecraftLanguage.de);
    final en = await loadMinecraftAdvancementTranslations(MinecraftLanguage.en);
    expect(de['advancements.story.mine_stone.title'], 'Steinzeit');
    expect(en['advancements.story.mine_stone.title'], 'Stone Age');
    expect(de.keys.toSet(), en.keys.toSet());
    expect(de.length, 254);
  });

  test('minecraftEnchantmentText bildet Buchstaben und Umlaute ab', () {
    final encoded = minecraftEnchantmentText('Äö?');
    expect(encoded.codeUnitAt(0), 0xEB40);
    expect(
      encoded.codeUnitAt(1),
      0xEB40 + ('o'.codeUnitAt(0) - 'a'.codeUnitAt(0)),
    );
    expect(encoded.codeUnitAt(2), '?'.codeUnitAt(0));
  });

  test('minecraftStatSort Standard ist absteigend', () {
    final sorted = sortedMinecraftStats(const <MinecraftStatEntry>[
      MinecraftStatEntry(
        category: 'minecraft:mined',
        stat: 'minecraft:dirt',
        value: 2,
      ),
      MinecraftStatEntry(
        category: 'minecraft:mined',
        stat: 'minecraft:stone',
        value: 5,
      ),
    ], MinecraftStatSort.valueDesc);
    expect(sorted.first.stat, 'minecraft:stone');
  });
}
