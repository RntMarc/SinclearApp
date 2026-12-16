import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sinclear_beyond/design/design_variant.dart';
import 'package:sinclear_beyond/design/theme/design_theme.dart';
import 'package:sinclear_beyond/design/widgets/composite/design_activity_heatmap.dart';
import 'package:sinclear_beyond/design/widgets/composite/design_donut_chart.dart';
import 'package:sinclear_beyond/design/widgets/composite/design_line_chart.dart';
import 'package:sinclear_beyond/features/games/models/minecraft_server_status.dart';
import 'package:sinclear_beyond/features/games/models/minecraft_telemetry.dart';
import 'package:sinclear_beyond/features/games/screens/minecraft_screen.dart';
import 'package:sinclear_beyond/features/games/services/minecraft_status_service.dart';
import 'package:sinclear_beyond/features/games/utils/minecraft_advancements.dart';
import 'package:sinclear_beyond/features/games/utils/minecraft_icon_resolver.dart';
import 'package:sinclear_beyond/features/games/utils/minecraft_taxonomy.dart';
import 'package:sinclear_beyond/features/games/widgets/minecraft_achievements_view.dart';
import 'package:sinclear_beyond/features/games/widgets/minecraft_activity_card.dart';
import 'package:sinclear_beyond/features/games/widgets/minecraft_sessions_view.dart';

Widget _wrap(Widget child) {
  return DesignScope(
    variant: ValueNotifier<DesignVariant>(DesignVariant.materiaPop),
    child: MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  );
}

void main() {
  group('Minecraft Routing & URL-Kontext', () {
    test(
      'minecraftRouteLocation behält Tab, Scope, Spieler, Server & Welt',
      () {
        final url = minecraftRouteLocation(
          tab: MinecraftTab.achievements,
          scope: MinecraftViewScope.player,
          userId: 'usr_42',
          serverId: 'MedionSMP',
          world: 'world_nether',
        );
        final uri = Uri.parse(url);
        expect(uri.path, '/karriere/minecraft');
        expect(uri.queryParameters['tab'], 'erfolge');
        expect(uri.queryParameters['spieler'], 'usr_42');
        expect(uri.queryParameters['server'], 'MedionSMP');
        expect(uri.queryParameters['welt'], 'world_nether');

        final screen = MinecraftScreen.fromQuery(uri.queryParameters);
        expect(screen.tab, MinecraftTab.achievements);
        expect(screen.scope, MinecraftViewScope.player);
        expect(screen.userId, 'usr_42');
        expect(screen.serverId, 'MedionSMP');
        expect(screen.world, 'world_nether');
      },
    );

    test('welt wird ohne serverId verworfen', () {
      final url = minecraftRouteLocation(world: 'world');
      expect(url, '/karriere/minecraft');
    });

    test('Server-Deep-Link setzt Server-Scope als Default', () {
      final screen = MinecraftScreen.fromQuery(
        const <String, String>{'tab': 'sessions'},
        pathServerId: 'MedionSMP',
        defaultScope: MinecraftViewScope.server,
      );
      expect(screen.scope, MinecraftViewScope.server);
      expect(screen.serverId, 'MedionSMP');
      expect(screen.tab, MinecraftTab.sessions);
    });
  });

  group('Online-Spielerzahl & reaktiver Status-Service', () {
    test(
      'gleicht zu kleine players.online-Zahl mit echter players.list ab',
      () {
        final status = MinecraftServerStatus.fromJson(<String, dynamic>{
          'online': true,
          'players': <String, dynamic>{
            'online': 0,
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
              // Dummy-MOTD-Zeile darf nicht als echter Spieler zählen
              <String, dynamic>{
                'uuid': '00000000-0000-0000-0000-000000000000',
                'name_clean': 'Willkommen!',
              },
            ],
          },
        });

        expect(status.online, isTrue);
        expect(status.playersOnline, 2);
        expect(status.isPlayerOnline(name: 'Notch'), isTrue);
      },
    );

    test('offline setzt playersOnline immer auf 0', () {
      final status = MinecraftServerStatus.fromJson(<String, dynamic>{
        'online': false,
        'players': <String, dynamic>{'online': 4, 'max': 20},
      });

      expect(status.online, isFalse);
      expect(status.playersOnline, 0);
    });

    test(
      'MinecraftStatusService benachrichtigt Listener und liefert Cache',
      () async {
        var notified = 0;
        final service = MinecraftStatusService(
          client: MockClient(
            (_) async => http.Response(
              '{"online":true,"players":{"online":5,"max":20}}',
              200,
            ),
          ),
        );
        service.addListener(() => notified++);

        expect(service.cached('play.example.de'), isNull);
        await service.fetch('play.example.de');
        expect(notified, 1);
        expect(service.cached('PLAY.example.de')?.playersOnline, 5);
      },
    );
  });

  group('Minecraft Taxonomie & Icon-Resolver', () {
    test('klassifiziert Mobs nach Verhalten', () {
      expect(
        classifyMinecraftMob('minecraft:creeper'),
        MinecraftMobCategory.hostile,
      );
      expect(
        classifyMinecraftMob('minecraft:enderman'),
        MinecraftMobCategory.neutral,
      );
      expect(
        classifyMinecraftMob('minecraft:cow'),
        MinecraftMobCategory.friendly,
      );
      expect(
        classifyMinecraftMob('minecraft:ender_dragon'),
        MinecraftMobCategory.boss,
      );
      expect(
        classifyMinecraftMob('mod:custom_mob'),
        MinecraftMobCategory.other,
      );
    });

    test('klassifiziert Blöcke nach Gruppen', () {
      expect(
        classifyMinecraftBlock('minecraft:diamond_ore'),
        MinecraftBlockCategory.ores,
      );
      expect(
        classifyMinecraftBlock('minecraft:oak_log'),
        MinecraftBlockCategory.wood,
      );
      expect(
        classifyMinecraftBlock('minecraft:deepslate'),
        MinecraftBlockCategory.stoneEarth,
      );
      expect(
        classifyMinecraftBlock('minecraft:netherrack'),
        MinecraftBlockCategory.nether,
      );
      expect(
        classifyMinecraftBlock('minecraft:end_stone'),
        MinecraftBlockCategory.end,
      );
      expect(
        classifyMinecraftBlock('minecraft:wheat'),
        MinecraftBlockCategory.farmingNature,
      );
    });

    test('trennt Einheiten und Custom-Stat-Gruppen korrekt', () {
      expect(
        minecraftStatUnit('minecraft:custom', 'minecraft:walk_one_cm'),
        MinecraftStatUnit.distance,
      );
      expect(
        minecraftStatUnit('minecraft:custom', 'minecraft:play_time'),
        MinecraftStatUnit.time,
      );
      expect(
        minecraftStatUnit('minecraft:custom', 'minecraft:damage_dealt'),
        MinecraftStatUnit.damage,
      );
      expect(
        classifyMinecraftCustomStat('minecraft:open_chest'),
        MinecraftCustomStatGroup.interaction,
      );
    });

    test('Icon-Resolver erzeugt CDN-URLs für Vanilla und leer für Mods', () {
      final pickaxe = MinecraftIconResolver.candidateUrls(
        'minecraft:wooden_pickaxe',
      );
      expect(pickaxe, isNotEmpty);
      expect(pickaxe.first, contains('/item/wooden_pickaxe.png'));

      final grass = MinecraftIconResolver.candidateUrls(
        'minecraft:grass_block',
        category: 'minecraft:mined',
      );
      expect(grass.first, contains('/block/grass_block_side.png'));

      final mob = MinecraftIconResolver.candidateUrls(
        'minecraft:creeper',
        category: 'minecraft:killed',
      );
      expect(mob.single, contains('/item/gunpowder.png'));

      expect(MinecraftIconResolver.candidateUrls('create:cogwheel'), isEmpty);
    });
  });

  group('Advancements: Baum-Sortierung, Filter & Spoiler-Schutz', () {
    final catalog = <MinecraftAdvancement>[
      const MinecraftAdvancement(
        key: 'minecraft:story/root',
        root: 'minecraft:story/root',
        title: 'Minecraft',
        frame: 'task',
        done: true,
        completedAt: '2026-12-10T10:00:00Z',
      ),
      const MinecraftAdvancement(
        key: 'minecraft:story/mine_stone',
        parent: 'minecraft:story/root',
        root: 'minecraft:story/root',
        title: 'Steinzeit',
        frame: 'task',
        done: true,
        completedAt: '2026-12-12T10:00:00Z',
      ),
      const MinecraftAdvancement(
        key: 'minecraft:story/upgrade_tools',
        parent: 'minecraft:story/mine_stone',
        root: 'minecraft:story/root',
        title: 'Werkzeug-Upgrade',
        frame: 'goal',
        done: false,
      ),
      const MinecraftAdvancement(
        key: 'minecraft:adventure/secret',
        parent: 'minecraft:story/root',
        root: 'minecraft:story/root',
        title: 'Geheimer Drache',
        frame: 'challenge',
        hidden: true,
        done: false,
      ),
    ];

    test('Tree-Sortierung ordnet Parent vor Child inklusive Baumtiefe', () {
      final nodes = filterAndSortAdvancements(
        advancements: catalog,
        translations: const <String, String>{},
        sort: MinecraftAdvancementSort.tree,
      );
      final keys = nodes.map((n) => n.advancement.key).toList();
      final depths = nodes.map((n) => n.depth).toList();

      expect(keys.indexOf('minecraft:story/root'), 0);
      expect(
        keys.indexOf('minecraft:story/mine_stone'),
        lessThan(keys.indexOf('minecraft:story/upgrade_tools')),
      );
      expect(depths[keys.indexOf('minecraft:story/root')], 0);
      expect(depths[keys.indexOf('minecraft:story/mine_stone')], 1);
      expect(depths[keys.indexOf('minecraft:story/upgrade_tools')], 2);
    });

    test('Datum-Sortierung zeigt zuletzt erledigte Erfolge zuerst', () {
      final nodes = filterAndSortAdvancements(
        advancements: catalog,
        translations: const <String, String>{},
        sort: MinecraftAdvancementSort.completedDate,
      );
      expect(nodes.first.advancement.key, 'minecraft:story/mine_stone');
      expect(nodes[1].advancement.key, 'minecraft:story/root');
    });

    test('Typ-Filter und Spoiler-sichere Suche greifen korrekt', () {
      final goals = filterAndSortAdvancements(
        advancements: catalog,
        translations: const <String, String>{},
        frame: MinecraftAdvancementFrameFilter.goal,
      );
      expect(goals.map((n) => n.advancement.key), <String>[
        'minecraft:story/upgrade_tools',
      ]);

      final hiddenSearchBlocked = filterAndSortAdvancements(
        advancements: catalog,
        translations: const <String, String>{},
        query: 'drache',
        hideHidden: true,
      );
      expect(hiddenSearchBlocked, isEmpty);

      final hiddenSearchAllowed = filterAndSortAdvancements(
        advancements: catalog,
        translations: const <String, String>{},
        query: 'drache',
        hideHidden: false,
      );
      expect(hiddenSearchAllowed.length, 1);
    });

    testWidgets('Info-Button öffnet die Erfolge-Legende', (tester) async {
      await tester.pumpWidget(
        _wrap(
          MinecraftAchievementsView(
            data: MinecraftPlayerAdvancements(
              advancements: catalog,
              summary: const MinecraftAdvancementSummary(
                completed: 2,
                total: 4,
              ),
            ),
            translations: const <String, String>{},
            timezone: 'Europe/Berlin',
          ),
        ),
      );

      await tester.tap(find.byIcon(Icons.info_outline_rounded));
      await tester.pumpAndSettle();

      expect(find.text('Erfolge-Legende'), findsOneWidget);
      expect(find.text('Aufgabe (Advancement / Task)'), findsOneWidget);
      expect(find.text('Ziel (Goal)'), findsOneWidget);
      expect(find.text('Herausforderung (Challenge)'), findsOneWidget);
    });
  });

  group('Einheitenreine Sessions & Diagramme', () {
    testWidgets('MinecraftSessionsView trennt Blöcke, Mobs und Bewegung', (
      tester,
    ) async {
      const session = MinecraftSession(
        id: 's1',
        serverId: 'MedionSMP',
        world: 'world',
        startedAt: '2026-12-16T18:00:00Z',
        endedAt: '2026-12-16T19:00:00Z',
        durationTicks: 72000,
        durationSeconds: 3600,
        stats: <String, Map<String, int>>{
          'minecraft:mined': <String, int>{'minecraft:stone': 200},
          'minecraft:killed': <String, int>{'minecraft:zombie': 12},
          'minecraft:custom': <String, int>{
            'minecraft:play_time': 72000,
            'minecraft:walk_one_cm': 500000,
            'minecraft:sprint_one_cm': 200000,
          },
        },
      );

      await tester.pumpWidget(
        _wrap(
          const MinecraftSessionsView(
            sessions: <MinecraftSession>[session],
            timezone: 'Europe/Berlin',
          ),
        ),
      );

      expect(find.text('Abgebaute Blöcke'), findsOneWidget);
      expect(find.text('Getötete Mobs'), findsOneWidget);

      await tester.tap(find.text('Alle Kategorien & Änderungen anzeigen'));
      await tester.pump();
      expect(find.text('Bewegung'), findsOneWidget);
    });

    testWidgets(
      'MinecraftActivityCard wechselt zwischen Heatmap, Balken & Linie',
      (tester) async {
        const activity = MinecraftActivity(
          scope: 'player',
          timezone: 'Europe/Berlin',
          days: 30,
          startDate: '2026-11-17',
          endDate: '2026-12-16',
          summary: MinecraftActivitySummary(
            totalDurationTicks: 144000,
            totalDurationSeconds: 7200,
            totalSessions: 3,
            activeDays: 2,
            longestStreakDays: 2,
            currentStreakDays: 1,
          ),
          daily: <MinecraftActivityDay>[
            MinecraftActivityDay(
              date: '2026-12-15',
              durationTicks: 72000,
              durationSeconds: 3600,
              sessionCount: 1,
              playerCount: 1,
            ),
            MinecraftActivityDay(
              date: '2026-12-16',
              durationTicks: 72000,
              durationSeconds: 3600,
              sessionCount: 2,
              playerCount: 1,
            ),
          ],
        );

        await tester.pumpWidget(
          _wrap(
            const MinecraftActivityCard(activity: activity, selectedDays: 30),
          ),
        );

        expect(find.byType(DesignActivityHeatmap), findsOneWidget);

        await tester.tap(find.text('Linie'));
        await tester.pump();
        expect(find.byType(DesignLineChart), findsOneWidget);

        await tester.tap(find.text('Balken'));
        await tester.pump();
        expect(find.text('Aktivität & Spielzeit'), findsOneWidget);
      },
    );

    testWidgets('DesignDonutChart rendert Segmente und Legende', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          const DesignDonutChart(
            centerTitle: '10,0 km',
            centerSubtitle: 'Distanz',
            slices: <DesignDonutSlice>[
              DesignDonutSlice(
                label: 'Gelaufen',
                value: 600000,
                valueText: '6,0 km',
              ),
              DesignDonutSlice(
                label: 'Gesprintet',
                value: 400000,
                valueText: '4,0 km',
              ),
            ],
          ),
        ),
      );

      expect(find.text('Gelaufen'), findsOneWidget);
      expect(find.text('Gesprintet'), findsOneWidget);
      expect(find.text('60 %'), findsOneWidget);
      expect(find.text('40 %'), findsOneWidget);
    });

    testWidgets('Heatmap und Erfolge-Fortschritt erzeugen bei 272px keinen Overflow', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(300, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _wrap(
          SizedBox(
            width: 272,
            child: Column(
              children: <Widget>[
                DesignActivityHeatmap(
                  startDate: DateTime(2026, 11, 17),
                  endDate: DateTime(2026, 12, 16),
                  days: <DesignHeatmapDay>[
                    DesignHeatmapDay(
                      date: DateTime(2026, 12, 16),
                      value: 3600,
                      detailText: '1 Std. 0 Min. · 1 Session',
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });
  });
}
