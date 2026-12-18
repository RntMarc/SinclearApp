import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sinclear_beyond/core/network/api_client.dart';
import 'package:sinclear_beyond/design/design_variant.dart';
import 'package:sinclear_beyond/design/theme/design_theme.dart';
import 'package:sinclear_beyond/design/widgets/foundation/design_surface.dart';
import 'package:sinclear_beyond/design/widgets/primitives/design_button.dart';
import 'package:sinclear_beyond/design/widgets/primitives/design_card.dart';
import 'package:sinclear_beyond/features/games/models/game_models.dart';
import 'package:sinclear_beyond/features/games/utils/game_account.dart';
import 'package:sinclear_beyond/features/games/utils/game_error_messages.dart';
import 'package:sinclear_beyond/features/games/widgets/siege_tabs.dart';
import 'package:sinclear_beyond/features/games/widgets/stats_cc_attribution.dart';

void main() {
  group('normalizeGameAccountId (siege)', () {
    test('accepts PC Ubisoft username and strips optional pc: prefix', () {
      expect(normalizeGameAccountId('siege', 'Nordwind'), 'Nordwind');
      expect(normalizeGameAccountId('siege', 'pc:Nordwind_01'), 'Nordwind_01');
    });

    test('normalizes profile UUID to lowercase', () {
      expect(
        normalizeGameAccountId('siege', 'F67508FB-FD32-414E-8C8C-E1DFF7B2EB92'),
        'f67508fb-fd32-414e-8c8c-e1dff7b2eb92',
      );
    });

    test('rejects invalid input', () {
      expect(normalizeGameAccountId('siege', 'a'), isNull);
      expect(normalizeGameAccountId('siege', 'bad name!'), isNull);
    });
  });

  group('SiegeStats & SiegeMatchDetail parsing', () {
    test('parses GameStatsResponse for siege', () {
      final response = GameStatsResponse.fromJson(<String, dynamic>{
        'game': 'siege',
        'userId': 'u-1',
        'accountId': 'f67508fb-fd32-414e-8c8c-e1dff7b2eb92',
        'stats': <String, dynamic>{
          'accountId': 'f67508fb-fd32-414e-8c8c-e1dff7b2eb92',
          'username': 'Nordwind',
          'platform': 'pc',
          'level': 312,
          'headshotRate': 0.581,
          'profileUrl':
              'https://stats.cc/siege/Nordwind/f67508fb-fd32-414e-8c8c-e1dff7b2eb92',
          'rank': <String, dynamic>{
            'rankName': 'Gold II',
            'tierColor': '#ffe14c',
            'rankPoints': 2850,
            'minPoints': 2800,
            'maxPoints': 2900,
          },
          'overall': <String, dynamic>{
            'matches': 20,
            'wins': 12,
            'losses': 8,
            'winRate': 0.6,
            'kd': 1.2,
          },
          'operators': <Map<String, dynamic>>[
            <String, dynamic>{
              'operatorSlug': 'ram',
              'operatorName': 'Ram',
              'side': 'attacker',
              'roundsPlayed': 40,
              'wins': 24,
              'losses': 16,
              'winRate': 0.6,
              'kd': 1.25,
            },
          ],
          'maps': <Map<String, dynamic>>[
            <String, dynamic>{
              'mapSlug': 'club-house',
              'mapName': 'Clubhouse',
              'matchesPlayed': 10,
              'wins': 6,
              'losses': 4,
              'winRate': 0.6,
            },
          ],
          'matchHistory': <Map<String, dynamic>>[
            <String, dynamic>{
              'matchId': '66ed352f-47e3-4eb5-958a-f45640a1a928',
              'mapName': 'Clubhouse',
              'outcome': 'win',
              'teamScore': 4,
              'enemyScore': 2,
              'kills': 8,
              'deaths': 4,
              'assists': 2,
              'rankPointsDelta': 28,
            },
          ],
        },
      });

      expect(response.hasStats, isTrue);
      expect(response.siege, isNotNull);
      expect(response.siege!.rank!.rankName, 'Gold II');
      expect(response.siege!.rank!.tierProgress, closeTo(0.5, 0.001));
      expect(response.siege!.operators.single.operatorName, 'Ram');
      expect(response.siege!.maps.single.mapName, 'Clubhouse');
      expect(response.siege!.matchHistory.single.isWin, isTrue);
    });

    test('parses SiegeMatchDetail and Beyond user mapping', () {
      final detail = SiegeMatchDetail.fromJson(<String, dynamic>{
        'matchId': '66ed352f-47e3-4eb5-958a-f45640a1a928',
        'mapName': 'Clubhouse',
        'scores': <int>[4, 2],
        'players': <Map<String, dynamic>>[
          <String, dynamic>{
            'profileId': 'f67508fb-fd32-414e-8c8c-e1dff7b2eb92',
            'username': 'Nordwind',
            'team': 0,
            'kills': 8,
            'deaths': 4,
            'assists': 2,
            'beyondUser': <String, dynamic>{
              'userId': 'beyond-1',
              'displayName': 'Nordwind',
            },
          },
        ],
        'rounds': <Map<String, dynamic>>[
          <String, dynamic>{
            'index': 0,
            'winnerTeam': 0,
            'endReasonName': 'Entschärft',
            'scores': <int>[1, 0],
            'players': <Map<String, dynamic>>[
              <String, dynamic>{
                'profileId': 'f67508fb-fd32-414e-8c8c-e1dff7b2eb92',
                'username': 'Nordwind',
                'operatorName': 'Ram',
                'kills': 2,
              },
            ],
          },
        ],
      });

      expect(detail.playersForTeam(0).single.beyondUser?.userId, 'beyond-1');
      expect(detail.rounds.single.players.single.operatorName, 'Ram');
    });

    test('maps profile_not_allowed error message', () {
      const err = ApiException(
        statusCode: 403,
        message: 'Not allowed',
        errorCode: 'profile_not_allowed',
      );
      expect(gameErrorMessage(err, game: 'siege'), contains('Sandbox'));
    });
  });

  testWidgets('Siege widgets render cleanly with active semantics', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final stats = SiegeStats.fromJson(<String, dynamic>{
      'accountId': 'f67508fb-fd32-414e-8c8c-e1dff7b2eb92',
      'username': 'Nordwind',
      'level': 312,
      'headshotRate': 0.581,
      'profileUrl':
          'https://stats.cc/siege/Nordwind/f67508fb-fd32-414e-8c8c-e1dff7b2eb92',
      'rank': <String, dynamic>{
        'rankName': 'Gold II',
        'tierColor': '#ffe14c',
        'rankPoints': 2850,
        'minPoints': 2800,
        'maxPoints': 2900,
      },
      'overall': <String, dynamic>{
        'matches': 20,
        'wins': 12,
        'losses': 8,
        'winRate': 0.6,
        'kd': 1.2,
      },
      'operators': <Map<String, dynamic>>[
        <String, dynamic>{
          'operatorSlug': 'ram',
          'operatorName': 'Ram',
          'side': 'attacker',
          'roundsPlayed': 40,
          'wins': 24,
          'losses': 16,
          'winRate': 0.6,
          'kd': 1.25,
        },
      ],
      'maps': <Map<String, dynamic>>[
        <String, dynamic>{
          'mapSlug': 'club-house',
          'mapName': 'Clubhouse',
          'matchesPlayed': 10,
          'wins': 6,
          'losses': 4,
          'winRate': 0.6,
        },
      ],
      'matchHistory': <Map<String, dynamic>>[
        <String, dynamic>{
          'matchId': '66ed352f-47e3-4eb5-958a-f45640a1a928',
          'mapName': 'Clubhouse',
          'outcome': 'win',
          'teamScore': 4,
          'enemyScore': 2,
          'kills': 8,
          'deaths': 4,
          'assists': 2,
          'rankPointsDelta': 28,
        },
      ],
    });

    await tester.pumpWidget(
      DesignScope(
        variant: ValueNotifier<DesignVariant>(DesignVariant.auroraGlass),
        child: MaterialApp(
          home: DesignSurface(
            child: ListView(
              children: <Widget>[
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Expanded(
                        child: DesignCard(
                          onTap: () {},
                          child: const StatsCcAttribution(
                            profileUrl: 'https://stats.cc/siege/Nordwind/123',
                          ),
                        ),
                      ),
                      Expanded(
                        child: DesignCard(
                          child: DesignButton(
                            label: 'Rainbow Six Siege verknüpfen',
                            icon: Icons.add_link_rounded,
                            fullWidth: true,
                            onPressed: () {},
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                SiegeOverviewTab(
                  stats: stats,
                  onOpenOperators: () {},
                  onOpenMaps: () {},
                  onOpenMatches: () {},
                ),
                SiegeRankingsTab(
                  players: <GamePlayer>[
                    GamePlayer(
                      userId: 'u-1',
                      displayName: 'Nordwind',
                      stats: GameStatsResponse(
                        game: 'siege',
                        userId: 'u-1',
                        accountId: 'a-1',
                        siege: stats,
                      ),
                    ),
                  ],
                  onTapPlayer: (_) {},
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(gesture.removePointer);
    await gesture.moveTo(tester.getCenter(find.text('Powered by stats.cc')));
    await tester.pumpAndSettle();

    expect(find.text('Powered by stats.cc'), findsOneWidget);
    expect(find.text('Gold II'), findsOneWidget);

    handle.dispose();
  });
}
