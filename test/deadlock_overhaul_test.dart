import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sinclear_beyond/core/utils/date_utils.dart';
import 'package:sinclear_beyond/design/design_variant.dart';
import 'package:sinclear_beyond/design/theme/design_theme.dart';
import 'package:sinclear_beyond/features/games/models/game_models.dart';
import 'package:sinclear_beyond/features/games/screens/deadlock_screen.dart';
import 'package:sinclear_beyond/features/games/utils/deadlock_analytics.dart';
import 'package:sinclear_beyond/features/games/widgets/deadlock_heroes_tab.dart';
import 'package:sinclear_beyond/features/games/widgets/deadlock_matches_tab.dart';
import 'package:sinclear_beyond/features/games/widgets/deadlock_overview_tab.dart';
import 'package:sinclear_beyond/features/games/widgets/deadlock_progress_tab.dart';
import 'package:sinclear_beyond/features/games/widgets/deadlock_rankings_tab.dart';
import 'package:sinclear_beyond/features/home/widgets/deadlock_widget.dart';
import 'package:timezone/data/latest.dart' as tz_data;

Widget _wrap(Widget child, {Size size = const Size(390, 844)}) {
  return MediaQuery(
    data: MediaQueryData(size: size, disableAnimations: true),
    child: DesignScope(
      variant: ValueNotifier<DesignVariant>(DesignVariant.materiaPop),
      child: MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    ),
  );
}

DeadlockStats _sampleStats({
  String accountId = '42',
  int tier = 7,
  int subrank = 3,
  List<DeadlockMatch>? matches,
}) {
  return DeadlockStats(
    accountId: accountId,
    rank: DeadlockRank(
      badge: tier * 10 + subrank,
      tier: tier,
      subrank: subrank,
      name: rankNameForTier(tier),
      lastMatchId: '9001',
      lastMatchStartAt: '2026-12-16T20:00:00Z',
    ),
    heroStats: const <DeadlockHeroStat>[
      DeadlockHeroStat(
        heroId: 7,
        heroName: 'Wraith',
        heroRole: 'Flanker',
        heroTags: <String>['Burst', 'Assassin'],
        matchesPlayed: 25,
        wins: 16,
        losses: 9,
        winRate: 0.64,
        lastPlayed: '2026-12-16T20:00:00Z',
        timePlayedSeconds: 45000,
        endingLevel: 24.5,
        kills: 210,
        deaths: 95,
        assists: 185,
        killsPerMin: 0.28,
        deathsPerMin: 0.13,
        assistsPerMin: 0.25,
        networthPerMin: 1180,
        lastHitsPerMin: 5.2,
        deniesPerMin: 0.45,
        damagePerMin: 1420,
        damageTakenPerMin: 980,
        accuracy: 0.44,
      ),
      DeadlockHeroStat(
        heroId: 2,
        heroName: 'Seven',
        heroRole: 'Carry',
        heroTags: <String>['Spirit'],
        matchesPlayed: 12,
        wins: 5,
        losses: 7,
        winRate: 0.4167,
        lastPlayed: '2026-12-15T18:00:00Z',
        timePlayedSeconds: 21600,
        endingLevel: 22.0,
        kills: 75,
        deaths: 60,
        assists: 105,
        killsPerMin: 0.21,
        deathsPerMin: 0.17,
        assistsPerMin: 0.29,
        networthPerMin: 1050,
        lastHitsPerMin: 4.8,
        deniesPerMin: 0.3,
        damagePerMin: 1290,
        damageTakenPerMin: 1120,
        accuracy: 0.39,
      ),
    ],
    matchHistory:
        matches ??
        const <DeadlockMatch>[
          DeadlockMatch(
            matchId: '9001',
            heroId: 7,
            heroName: 'Wraith',
            heroLevel: 25,
            startTime: '2026-12-16T20:00:00Z',
            gameMode: 1,
            playerTeam: 0,
            kills: 11,
            deaths: 3,
            assists: 14,
            netWorth: 42000,
            lastHits: 170,
            denies: 12,
            matchDurationSeconds: 1800,
            playerMatchOutcome: 1,
          ),
          DeadlockMatch(
            matchId: '9000',
            heroId: 2,
            heroName: 'Seven',
            heroLevel: 21,
            startTime: '2026-12-15T19:00:00Z',
            gameMode: 4,
            playerTeam: 1,
            kills: 5,
            deaths: 7,
            assists: 9,
            netWorth: 28000,
            lastHits: 110,
            denies: 4,
            matchDurationSeconds: 1500,
            playerMatchOutcome: 2,
          ),
        ],
    mmrHistory: const <DeadlockMmrEntry>[
      DeadlockMmrEntry(
        matchId: '8999',
        startTime: '2026-12-10T18:00:00Z',
        playerScore: 1420,
        badge: 71,
        tier: 7,
        subrank: 1,
        name: 'Emissary',
      ),
      DeadlockMmrEntry(
        matchId: '9001',
        startTime: '2026-12-16T20:00:00Z',
        playerScore: 1495,
        badge: 73,
        tier: 7,
        subrank: 3,
        name: 'Emissary',
      ),
    ],
    syncedAt: '2026-12-16T21:00:00Z',
  );
}

void main() {
  setUpAll(() {
    tz_data.initializeTimeZones();
    // Sicherstellen, dass parseApiInstant nutzbar ist.
    expect(parseApiInstant('2026-12-16T20:00:00Z').year, 2026);
  });

  group('Deadlock models & URL routing', () {
    test('parses mmrHistory, enriched heroStats and DeadlockMatchDetail', () {
      final stats = DeadlockStats.fromJson(<String, dynamic>{
        'accountId': '42',
        'heroStats': <Map<String, dynamic>>[
          <String, dynamic>{
            'heroId': 7,
            'heroName': 'Wraith',
            'heroCardUrl': 'https://example.test/wraith_card.png',
            'heroRole': 'Flanker',
            'heroTags': <String>['Burst'],
            'matchesPlayed': 10,
            'wins': 6,
            'losses': 4,
            'winRate': 0.6,
            'timePlayedSeconds': 18000,
            'kills': 80,
            'deaths': 40,
            'assists': 60,
          },
        ],
        'mmrHistory': <Map<String, dynamic>>[
          <String, dynamic>{
            'matchId': '9001',
            'startTime': '2026-12-16T20:00:00Z',
            'playerScore': 1495.5,
            'badge': 73,
            'rank': 7,
            'subrank': 3,
            'name': 'Emissary',
          },
        ],
      });

      expect(stats.heroStats.single.heroRole, 'Flanker');
      expect(stats.heroStats.single.heroTags, <String>['Burst']);
      expect(stats.mmrHistory.single.label, 'Emissary III');
      expect(stats.mmrHistory.single.numericRank, 39);

      final detail = DeadlockMatchDetail.fromJson(<String, dynamic>{
        'matchId': '9001',
        'durationSeconds': 1800,
        'winningTeam': 0,
        'teams': <Map<String, dynamic>>[
          <String, dynamic>{
            'team': 0,
            'kills': 30,
            'averageRank': 7,
            'averageSubrank': 3,
            'averageRankName': 'Emissary',
          },
        ],
        'players': <Map<String, dynamic>>[
          <String, dynamic>{
            'accountId': '42',
            'beyondUserId': 'u-1',
            'beyondDisplayName': 'Marc',
            'team': 0,
            'heroId': 7,
            'heroName': 'Wraith',
            'kills': 10,
            'deaths': 2,
            'assists': 8,
            'netWorth': 40000,
            'items': <Map<String, dynamic>>[
              <String, dynamic>{
                'itemId': 101,
                'name': 'Headshot Booster',
                'slotType': 'weapon',
                'tier': 1,
                'sold': false,
              },
              <String, dynamic>{
                'itemId': 102,
                'name': 'Sold Item',
                'slotType': 'weapon',
                'sold': true,
              },
            ],
          },
        ],
      });

      expect(detail.teamFor(0)?.averageRankLabel, 'Emissary III');
      expect(detail.players.single.isBeyondPlayer, isTrue);
      expect(detail.players.single.activeItems.single.name, 'Headshot Booster');
    });

    test('deadlockRouteLocation and fromQuery round-trip', () {
      final location = deadlockRouteLocation(
        tab: DeadlockTab.progress,
        scope: DeadlockViewScope.community,
        userId: 'user-7',
        mode: DeadlockModeFilter.streetBrawl,
      );
      final uri = Uri.parse(location);
      final screen = DeadlockScreen.fromQuery(uri.queryParameters);
      expect(uri.path, '/karriere/deadlock');
      expect(screen.tab, DeadlockTab.progress);
      expect(screen.scope, DeadlockViewScope.community);
      expect(screen.userId, 'user-7');
      expect(screen.mode, DeadlockModeFilter.streetBrawl);
    });

    test('DeadlockRow round-trips JSON cleanly', () {
      const row = DeadlockRow(
        rankLabel: 'Emissary III',
        winRate: 0.56,
        kda: 3.12,
        matches: 42,
        recentOutcomes: <String>['W', 'L', 'W'],
        lastHeroName: 'Wraith',
        lastKda: '11/3/14',
        lastOutcome: 'W',
      );
      final parsed = DeadlockRow.fromJson(row.toJson());
      expect(parsed.rankLabel, 'Emissary III');
      expect(parsed.matches, 42);
      expect(parsed.recentOutcomes, <String>['W', 'L', 'W']);
      expect(parsed.lastHeroName, 'Wraith');
    });
  });

  group('Deadlock analytics', () {
    test('mode filter, activity buckets, duos and community summary', () {
      final p1Stats = _sampleStats(accountId: '42', tier: 7, subrank: 3);
      final p2Stats = _sampleStats(
        accountId: '99',
        tier: 5,
        subrank: 1,
        matches: const <DeadlockMatch>[
          DeadlockMatch(
            matchId: '9001',
            heroId: 2,
            heroName: 'Seven',
            startTime: '2026-12-16T20:00:00Z',
            gameMode: 1,
            playerTeam: 0,
            playerMatchOutcome: 1,
            matchDurationSeconds: 1800,
          ),
        ],
      );

      final players = <GamePlayer>[
        GamePlayer(
          userId: 'u1',
          displayName: 'Marc',
          stats: GameStatsResponse(
            game: 'deadlock',
            userId: 'u1',
            accountId: '42',
            stats: p1Stats,
          ),
        ),
        GamePlayer(
          userId: 'u2',
          displayName: 'Alex',
          stats: GameStatsResponse(
            game: 'deadlock',
            userId: 'u2',
            accountId: '99',
            stats: p2Stats,
          ),
        ),
      ];

      expect(
        filterDeadlockMatches(p1Stats.matchHistory, DeadlockModeFilter.normal),
        hasLength(1),
      );
      expect(
        filterDeadlockMatches(
          p1Stats.matchHistory,
          DeadlockModeFilter.streetBrawl,
        ),
        hasLength(1),
      );

      final activity = buildDeadlockActivity(
        p1Stats.matchHistory,
        timezone: 'Europe/Berlin',
        days: 30,
        referenceNow: DateTime(2026, 12, 17),
      );
      expect(activity.totalMatches, 2);
      expect(activity.activeDays, 2);
      expect(activity.longestStreakDays, 2);

      final duos = computeDeadlockDuos(players);
      expect(duos, hasLength(1));
      expect(duos.single.sharedMatches, 1);
      expect(duos.single.wins, 1);

      final squadmates = computeSquadmatesByMatch(players, selfUserId: 'u1');
      expect(squadmates['9001']?.single.displayName, 'Alex');

      final community = buildDeadlockCommunitySummary(players);
      expect(community.playerCount, 2);
      expect(community.deduplicatedMatches, hasLength(2));
      expect(community.heroes.first.topPlayer?.displayName, 'Marc');
    });
  });

  group('Deadlock widgets render cleanly on narrow screens', () {
    testWidgets('Overview, Progress, Heroes, Matches and Rankings', (
      tester,
    ) async {
      final stats = _sampleStats();
      final summary = GameSummary.fromStats(stats);
      final players = <GamePlayer>[
        GamePlayer(
          userId: 'u1',
          displayName: 'Marc',
          stats: GameStatsResponse(
            game: 'deadlock',
            userId: 'u1',
            accountId: '42',
            stats: stats,
          ),
        ),
      ];

      await tester.pumpWidget(
        _wrap(
          DeadlockOverviewTab(
            stats: stats,
            summary: summary,
            filteredMatches: stats.matchHistory,
            timezone: 'Europe/Berlin',
            onOpenHeroes: () {},
            onOpenProgress: () {},
            onOpenMatches: () {},
          ),
          size: const Size(360, 800),
        ),
      );
      expect(find.text('Emissary III'), findsOneWidget);
      expect(find.text('Aktuelle Form'), findsOneWidget);

      await tester.pumpWidget(
        _wrap(
          DeadlockProgressTab(
            stats: stats,
            matches: stats.matchHistory,
            timezone: 'Europe/Berlin',
          ),
          size: const Size(360, 800),
        ),
      );
      expect(find.text('MMR- & Rang-Verlauf'), findsOneWidget);
      expect(find.text('Performance-Verlauf'), findsOneWidget);

      await tester.pumpWidget(
        _wrap(
          DeadlockHeroesTab(
            heroes: stats.heroStats,
            matches: stats.matchHistory,
            timezone: 'Europe/Berlin',
          ),
          size: const Size(360, 800),
        ),
      );
      expect(find.text('Wraith'), findsOneWidget);
      expect(find.text('Seven'), findsOneWidget);

      await tester.pumpWidget(
        _wrap(
          DeadlockMatchesTab(
            matches: stats.matchHistory,
            timezone: 'Europe/Berlin',
          ),
          size: const Size(360, 800),
        ),
      );
      expect(find.text('2 Matches'), findsOneWidget);

      await tester.pumpWidget(
        _wrap(
          DeadlockRankingsTab(
            players: players,
            timezone: 'Europe/Berlin',
            onTapPlayer: (_) {},
          ),
          size: const Size(360, 800),
        ),
      );
      expect(find.text('Beyond-Rangliste'), findsOneWidget);
      expect(find.text('Marc'), findsOneWidget);
    });
  });
}
