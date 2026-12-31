import 'package:flutter_test/flutter_test.dart';
import 'package:sinclear_beyond/features/games/models/bowling_models.dart';
import 'package:sinclear_beyond/features/games/utils/bowling_achievements.dart';
import 'package:sinclear_beyond/features/games/utils/bowling_score_engine.dart';

void main() {
  group('BowlingScoreEngine', () {
    test('berechnet perfektes Spiel (300) korrekt', () {
      final frames = <BowlingFrame>[
        for (var i = 0; i < 9; i++) const BowlingFrame(rolls: <String>['X']),
        const BowlingFrame(rolls: <String>['X', 'X', 'X']),
      ];

      final calc = BowlingScoreEngine.calculate(frames);
      expect(calc.isComplete, isTrue);
      expect(calc.totalScore, 300);
      expect(calc.maxPossibleScore, 300);
      expect(calc.strikes, 12);
      expect(calc.spares, 0);
      expect(calc.frames.first.score, 30);
      expect(calc.frames.last.score, 300);
    });

    test('berechnet Dutch 200 korrekt', () {
      final frames = <BowlingFrame>[
        for (var i = 0; i < 9; i++)
          BowlingFrame(
            rolls: i.isEven ? const <String>['X'] : const <String>['9', '/'],
          ),
        const BowlingFrame(rolls: <String>['9', '/', 'X']),
      ];

      final calc = BowlingScoreEngine.calculate(frames);
      expect(calc.isComplete, isTrue);
      expect(calc.totalScore, 200);
    });

    test(
      'Live-Spiel: offene Frames liefern Max-Score und null auf ausstehenden Bonus-Frames',
      () {
        final frames = BowlingScoreEngine.emptyFrames();
        frames[0] = const BowlingFrame(rolls: <String>['X']);
        final calc = BowlingScoreEngine.calculate(frames);

        expect(calc.isComplete, isFalse);
        expect(calc.frames[0].score, isNull);
        expect(calc.maxPossibleScore, 300);
      },
    );

    test('allowedNextSymbols sperrt unmögliche Pins nach erstem Wurf', () {
      final allowed = BowlingScoreEngine.allowedNextSymbols(0, const <String>[
        '4',
      ]);
      expect(allowed.contains('5'), isTrue);
      expect(allowed.contains('6'), isFalse);
      expect(allowed.contains('/'), isTrue);
      expect(allowed.contains('X'), isFalse);
    });
  });

  group('BowlingAchievements', () {
    test(
      'erkennt Turkey, 200er-Club, Clean Game, Split-Jäger und Dutch 200',
      () {
        final dutchFrames = <BowlingFrame>[
          for (var i = 0; i < 9; i++)
            BowlingFrame(
              rolls: i.isEven ? const <String>['X'] : const <String>['7', '/'],
              splits: i == 1 ? const <int>[0] : const <int>[],
            ),
          const BowlingFrame(rolls: <String>['9', '/', 'X']),
        ];
        final turkeyFrames = <BowlingFrame>[
          const BowlingFrame(rolls: <String>['X']),
          const BowlingFrame(rolls: <String>['X']),
          const BowlingFrame(rolls: <String>['X']),
          for (var i = 3; i < 9; i++)
            const BowlingFrame(rolls: <String>['5', '2']),
          const BowlingFrame(rolls: <String>['4', '3']),
        ];

        final stats = BowlingUserStats(
          userId: 'u1',
          displayName: 'Test',
          summary: const BowlingUserSummary(
            rounds: 2,
            matches: 1,
            totalPins: 311,
            averageScore: 155.5,
            medianScore: 155.5,
            bestScore: 200,
            worstScore: 111,
            wins: 1,
            beyondWins: 1,
            frameRounds: 2,
            strikes: 9,
            spares: 5,
            fouls: 0,
            gutters: 0,
            splits: 1,
            distinctPlaces: 1,
          ),
          distribution: const <String, int>{},
          history: <BowlingHistoryItem>[
            BowlingHistoryItem(
              matchId: 'm1',
              roundId: 'r1',
              roundNumber: 1,
              playedDate: '2026-12-30',
              mode: BowlingMode.disco,
              entryMode: BowlingEntryMode.frames,
              totalScore: 111,
              strikes: 3,
              spares: 0,
              fouls: 0,
              gutters: 0,
              won: false,
              wonAgainstBeyond: false,
              playerCount: 2,
              frames: turkeyFrames,
            ),
            BowlingHistoryItem(
              matchId: 'm1',
              roundId: 'r2',
              roundNumber: 2,
              playedDate: '2026-12-30',
              mode: BowlingMode.disco,
              entryMode: BowlingEntryMode.frames,
              totalScore: 200,
              strikes: 6,
              spares: 5,
              fouls: 0,
              gutters: 0,
              splits: 1,
              won: true,
              wonAgainstBeyond: true,
              playerCount: 2,
              frames: dutchFrames,
            ),
          ],
        );

        final achievements = {
          for (final a in computeBowlingAchievements(stats)) a.id: a,
        };
        expect(achievements['streak_3']!.unlocked, isTrue);
        expect(achievements['score_200']!.unlocked, isTrue);
        expect(achievements['clean_game']!.unlocked, isTrue);
        expect(achievements['split_hunter']!.unlocked, isTrue);
        expect(achievements['dutch_200']!.unlocked, isTrue);
        expect(achievements['schnapszahl']!.unlocked, isTrue);
        expect(achievements['disco_win']!.unlocked, isTrue);
        expect(achievements['comeback']!.unlocked, isTrue);
      },
    );
  });
}
