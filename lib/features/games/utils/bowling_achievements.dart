import 'package:material_ui/material_ui.dart';

import '../models/bowling_models.dart';

enum BowlingAchievementTier {
  bronze('Bronze'),
  silver('Silber'),
  gold('Gold'),
  legend('Legende');

  const BowlingAchievementTier(this.label);

  final String label;
}

class BowlingAchievement {
  const BowlingAchievement({
    required this.id,
    required this.title,
    required this.description,
    required this.category,
    required this.tier,
    required this.icon,
    required this.unlocked,
    required this.progress,
    required this.progressLabel,
    this.unlockedDate,
  });

  final String id;
  final String title;
  final String description;
  final String category;
  final BowlingAchievementTier tier;
  final IconData icon;
  final bool unlocked;
  final double progress;
  final String progressLabel;
  final String? unlockedDate;
}

/// Berechnet alle 22 lokalen Bowling-Achievements aus den geladenen
/// Spieler-Statistiken (keine extra API-Endpoints nötig).
List<BowlingAchievement> computeBowlingAchievements(BowlingUserStats stats) {
  final history = stats.history;
  final s = stats.summary;

  // Maximale Strike-Serie + Datum pro Runde
  var maxStrikeStreak = 0;
  final streakDates = <int, String>{};
  String? cleanGameDate;
  String? noGutterNoFoulDate;
  String? splitConvertedDate;
  String? spareKingDate;
  String? dutch200Date;
  String? schnapsDate;
  String? discoWinDate;

  final scoreDates = <int, String>{};
  final roundsPerMatch = <String, List<BowlingHistoryItem>>{};

  for (final item in history) {
    roundsPerMatch
        .putIfAbsent(item.matchId, () => <BowlingHistoryItem>[])
        .add(item);

    for (final target in const <int>[100, 150, 200, 250, 300]) {
      if (item.totalScore >= target && !scoreDates.containsKey(target)) {
        scoreDates[target] = item.playedDate;
      }
    }
    if ((item.totalScore == 111 || item.totalScore == 222) &&
        schnapsDate == null) {
      schnapsDate = item.playedDate;
    }
    if (item.mode == BowlingMode.disco && item.won && discoWinDate == null) {
      discoWinDate = item.playedDate;
    }

    final frames = item.frames;
    if (item.entryMode != BowlingEntryMode.frames ||
        frames == null ||
        frames.length != 10) {
      continue;
    }

    // Strike-Streak innerhalb der Runde
    var currentStreak = 0;
    var localMaxStreak = 0;
    for (final f in frames) {
      for (final roll in f.rolls) {
        if (roll == 'X') {
          currentStreak++;
          if (currentStreak > localMaxStreak) localMaxStreak = currentStreak;
          for (final target in const <int>[2, 3, 4, 6, 9]) {
            if (currentStreak >= target && !streakDates.containsKey(target)) {
              streakDates[target] = item.playedDate;
            }
          }
        } else {
          currentStreak = 0;
        }
      }
    }
    if (localMaxStreak > maxStrikeStreak) maxStrikeStreak = localMaxStreak;

    // Clean Game: jeder Frame 1–9 Strike oder Spare; Frame 10 mind. Strike oder Spare
    final isClean = _isCleanGame(frames);
    if (isClean && cleanGameDate == null) cleanGameDate = item.playedDate;

    // Ohne Rinne & ohne Foul
    if ((item.gutters ?? 0) == 0 &&
        (item.fouls ?? 0) == 0 &&
        noGutterNoFoulDate == null) {
      noGutterNoFoulDate = item.playedDate;
    }

    // Split geräumt
    if (splitConvertedDate == null && _hasConvertedSplit(frames)) {
      splitConvertedDate = item.playedDate;
    }

    // >= 6 Spares
    if ((item.spares ?? 0) >= 6 && spareKingDate == null) {
      spareKingDate = item.playedDate;
    }

    // Dutch 200: exakt 200 & abwechselnd Strike und Spare
    if (item.totalScore == 200 && _isDutch200(frames) && dutch200Date == null) {
      dutch200Date = item.playedDate;
    }
  }

  var maxRoundsInEvening = 0;
  String? marathonDate;
  String? comebackDate;
  var maxComeback = 0;

  for (final entry in roundsPerMatch.entries) {
    final rounds = [...entry.value]
      ..sort((a, b) => a.roundNumber.compareTo(b.roundNumber));
    if (rounds.length > maxRoundsInEvening) {
      maxRoundsInEvening = rounds.length;
    }
    if (rounds.length >= 4 && marathonDate == null) {
      marathonDate = rounds.first.playedDate;
    }
    if (rounds.length >= 2) {
      final delta = rounds.last.totalScore - rounds.first.totalScore;
      if (delta > maxComeback) maxComeback = delta;
      if (delta >= 40 && comebackDate == null) {
        comebackDate = rounds.first.playedDate;
      }
    }
  }

  double ratio(int current, int target) =>
      target <= 0 ? 1.0 : (current / target).clamp(0.0, 1.0);

  return <BowlingAchievement>[
    // Strikes in Folge
    BowlingAchievement(
      id: 'streak_2',
      title: 'Double!',
      description: '2 Strikes direkt hintereinander werfen.',
      category: 'Strike-Serien',
      tier: BowlingAchievementTier.bronze,
      icon: Icons.bolt_rounded,
      unlocked: maxStrikeStreak >= 2,
      progress: ratio(maxStrikeStreak, 2),
      progressLabel: '${maxStrikeStreak.clamp(0, 2)} / 2 Strikes',
      unlockedDate: streakDates[2],
    ),
    BowlingAchievement(
      id: 'streak_3',
      title: 'Turkey!',
      description: '3 Strikes direkt hintereinander werfen.',
      category: 'Strike-Serien',
      tier: BowlingAchievementTier.bronze,
      icon: Icons.local_fire_department_rounded,
      unlocked: maxStrikeStreak >= 3,
      progress: ratio(maxStrikeStreak, 3),
      progressLabel: '${maxStrikeStreak.clamp(0, 3)} / 3 Strikes',
      unlockedDate: streakDates[3],
    ),
    BowlingAchievement(
      id: 'streak_4',
      title: 'Hambone!',
      description: '4 Strikes direkt hintereinander werfen.',
      category: 'Strike-Serien',
      tier: BowlingAchievementTier.silver,
      icon: Icons.whatshot_rounded,
      unlocked: maxStrikeStreak >= 4,
      progress: ratio(maxStrikeStreak, 4),
      progressLabel: '${maxStrikeStreak.clamp(0, 4)} / 4 Strikes',
      unlockedDate: streakDates[4],
    ),
    BowlingAchievement(
      id: 'streak_6',
      title: 'Six-Pack',
      description: '6 Strikes direkt hintereinander werfen.',
      category: 'Strike-Serien',
      tier: BowlingAchievementTier.gold,
      icon: Icons.auto_awesome_rounded,
      unlocked: maxStrikeStreak >= 6,
      progress: ratio(maxStrikeStreak, 6),
      progressLabel: '${maxStrikeStreak.clamp(0, 6)} / 6 Strikes',
      unlockedDate: streakDates[6],
    ),
    BowlingAchievement(
      id: 'streak_9',
      title: 'Lucky Nine',
      description: '9 Strikes in Folge — fast schon unheimlich.',
      category: 'Strike-Serien',
      tier: BowlingAchievementTier.legend,
      icon: Icons.workspace_premium_rounded,
      unlocked: maxStrikeStreak >= 9,
      progress: ratio(maxStrikeStreak, 9),
      progressLabel: '${maxStrikeStreak.clamp(0, 9)} / 9 Strikes',
      unlockedDate: streakDates[9],
    ),

    // Score-Meilensteine
    BowlingAchievement(
      id: 'score_100',
      title: 'Dreistellig',
      description: 'Zum ersten Mal 100 Punkte knacken.',
      category: 'Score-Meilensteine',
      tier: BowlingAchievementTier.bronze,
      icon: Icons.looks_one_rounded,
      unlocked: s.bestScore >= 100,
      progress: ratio(s.bestScore, 100),
      progressLabel: '${s.bestScore.clamp(0, 100)} / 100',
      unlockedDate: scoreDates[100],
    ),
    BowlingAchievement(
      id: 'score_150',
      title: 'Halber Weg',
      description: 'Eine Runde mit mindestens 150 Punkten beenden.',
      category: 'Score-Meilensteine',
      tier: BowlingAchievementTier.silver,
      icon: Icons.trending_up_rounded,
      unlocked: s.bestScore >= 150,
      progress: ratio(s.bestScore, 150),
      progressLabel: '${s.bestScore.clamp(0, 150)} / 150',
      unlockedDate: scoreDates[150],
    ),
    BowlingAchievement(
      id: 'score_200',
      title: '200er-Club',
      description: 'Mindestens 200 Punkte in einer einzigen Runde.',
      category: 'Score-Meilensteine',
      tier: BowlingAchievementTier.gold,
      icon: Icons.military_tech_rounded,
      unlocked: s.bestScore >= 200,
      progress: ratio(s.bestScore, 200),
      progressLabel: '${s.bestScore.clamp(0, 200)} / 200',
      unlockedDate: scoreDates[200],
    ),
    BowlingAchievement(
      id: 'score_250',
      title: 'High Roller',
      description: 'Mindestens 250 Punkte in einer Runde.',
      category: 'Score-Meilensteine',
      tier: BowlingAchievementTier.gold,
      icon: Icons.diamond_rounded,
      unlocked: s.bestScore >= 250,
      progress: ratio(s.bestScore, 250),
      progressLabel: '${s.bestScore.clamp(0, 250)} / 250',
      unlockedDate: scoreDates[250],
    ),
    BowlingAchievement(
      id: 'score_300',
      title: 'Perfektes Spiel',
      description: 'Die legendären 300 Punkte — 12 Strikes in einer Runde.',
      category: 'Score-Meilensteine',
      tier: BowlingAchievementTier.legend,
      icon: Icons.emoji_events_rounded,
      unlocked: s.bestScore >= 300,
      progress: ratio(s.bestScore, 300),
      progressLabel: '${s.bestScore.clamp(0, 300)} / 300',
      unlockedDate: scoreDates[300],
    ),

    // Sauberes Spiel & Specials
    BowlingAchievement(
      id: 'clean_game',
      title: 'Clean Game',
      description: 'Komplette 10-Frame-Runde ohne offenen Frame.',
      category: 'Technik & Specials',
      tier: BowlingAchievementTier.gold,
      icon: Icons.verified_rounded,
      unlocked: cleanGameDate != null,
      progress: cleanGameDate != null ? 1.0 : 0.0,
      progressLabel: cleanGameDate != null ? 'Geschafft' : '0 / 1 Runde',
      unlockedDate: cleanGameDate,
    ),
    BowlingAchievement(
      id: 'split_hunter',
      title: 'Split-Jäger',
      description: 'Einen markierten Split erfolgreich abräumen.',
      category: 'Technik & Specials',
      tier: BowlingAchievementTier.silver,
      icon: Icons.call_split_rounded,
      unlocked: splitConvertedDate != null,
      progress: splitConvertedDate != null ? 1.0 : 0.0,
      progressLabel: splitConvertedDate != null ? 'Geräumt' : '0 / 1 Split',
      unlockedDate: splitConvertedDate,
    ),
    BowlingAchievement(
      id: 'no_gutter_foul',
      title: 'Ohne Rinne',
      description: 'Ganze 10-Frame-Runde ohne Gutter (-) und ohne Foul (F).',
      category: 'Technik & Specials',
      tier: BowlingAchievementTier.silver,
      icon: Icons.shield_rounded,
      unlocked: noGutterNoFoulDate != null,
      progress: noGutterNoFoulDate != null ? 1.0 : 0.0,
      progressLabel: noGutterNoFoulDate != null ? 'Geschafft' : '0 / 1 Runde',
      unlockedDate: noGutterNoFoulDate,
    ),
    BowlingAchievement(
      id: 'spare_king',
      title: 'Spare-König',
      description: 'Mindestens 6 Spares in einer einzigen Runde abräumen.',
      category: 'Technik & Specials',
      tier: BowlingAchievementTier.silver,
      icon: Icons.cleaning_services_rounded,
      unlocked: spareKingDate != null,
      progress: spareKingDate != null ? 1.0 : 0.0,
      progressLabel: spareKingDate != null ? 'Geschafft' : '0 / 1 Runde',
      unlockedDate: spareKingDate,
    ),
    BowlingAchievement(
      id: 'dutch_200',
      title: 'Dutch 200',
      description: 'Exakt 200 Punkte mit abwechselnden Strikes und Spares.',
      category: 'Technik & Specials',
      tier: BowlingAchievementTier.legend,
      icon: Icons.swap_horiz_rounded,
      unlocked: dutch200Date != null,
      progress: dutch200Date != null ? 1.0 : 0.0,
      progressLabel: dutch200Date != null ? 'Geschafft' : '0 / 1 Runde',
      unlockedDate: dutch200Date,
    ),

    // Kuriose & Community
    BowlingAchievement(
      id: 'schnapszahl',
      title: 'Doppelte Schnapszahl',
      description: 'Exakt 111 oder 222 Punkte in einer Runde treffen.',
      category: 'Community & Abende',
      tier: BowlingAchievementTier.bronze,
      icon: Icons.celebration_rounded,
      unlocked: schnapsDate != null,
      progress: schnapsDate != null ? 1.0 : 0.0,
      progressLabel: schnapsDate != null ? 'Prost!' : 'Noch offen',
      unlockedDate: schnapsDate,
    ),
    BowlingAchievement(
      id: 'marathon',
      title: 'Runden-Marathon',
      description: 'Mindestens 4 Runden an einem einzelnen Abend spielen.',
      category: 'Community & Abende',
      tier: BowlingAchievementTier.silver,
      icon: Icons.repeat_rounded,
      unlocked: maxRoundsInEvening >= 4,
      progress: ratio(maxRoundsInEvening, 4),
      progressLabel: '${maxRoundsInEvening.clamp(0, 4)} / 4 Runden',
      unlockedDate: marathonDate,
    ),
    BowlingAchievement(
      id: 'disco_win',
      title: 'Disco-Legende',
      description: 'Eine Runde im Modus Disco/Schwarzlicht gewinnen.',
      category: 'Community & Abende',
      tier: BowlingAchievementTier.bronze,
      icon: Icons.nightlife_rounded,
      unlocked: discoWinDate != null,
      progress: discoWinDate != null ? 1.0 : 0.0,
      progressLabel: discoWinDate != null ? 'Geschafft' : '0 / 1 Sieg',
      unlockedDate: discoWinDate,
    ),
    BowlingAchievement(
      id: 'places_3',
      title: 'Stammgast',
      description: 'Auf 3 verschiedenen Bowlingbahnen gespielt haben.',
      category: 'Community & Abende',
      tier: BowlingAchievementTier.silver,
      icon: Icons.location_on_rounded,
      unlocked: s.distinctPlaces >= 3,
      progress: ratio(s.distinctPlaces, 3),
      progressLabel: '${s.distinctPlaces.clamp(0, 3)} / 3 Bahnen',
    ),
    BowlingAchievement(
      id: 'rounds_25',
      title: 'Dauerbrenner',
      description: 'Insgesamt 25 Bowling-Runden absolvieren.',
      category: 'Community & Abende',
      tier: BowlingAchievementTier.gold,
      icon: Icons.sports_score_rounded,
      unlocked: s.rounds >= 25,
      progress: ratio(s.rounds, 25),
      progressLabel: '${s.rounds.clamp(0, 25)} / 25 Runden',
    ),
    BowlingAchievement(
      id: 'wins_5',
      title: 'Heimsieg',
      description: '5 Runden gegen andere Beyond-Spieler gewinnen.',
      category: 'Community & Abende',
      tier: BowlingAchievementTier.silver,
      icon: Icons.emoji_people_rounded,
      unlocked: s.beyondWins >= 5,
      progress: ratio(s.beyondWins, 5),
      progressLabel: '${s.beyondWins.clamp(0, 5)} / 5 Siege',
    ),
    BowlingAchievement(
      id: 'comeback',
      title: 'Comeback-Kid',
      description:
          'Letzte Runde eines Abends ≥ 40 Punkte besser als die erste.',
      category: 'Community & Abende',
      tier: BowlingAchievementTier.silver,
      icon: Icons.north_east_rounded,
      unlocked: comebackDate != null,
      progress: ratio(maxComeback, 40),
      progressLabel: '+${maxComeback.clamp(0, 40)} / +40 Pkt.',
      unlockedDate: comebackDate,
    ),
  ];
}

bool _isCleanGame(List<BowlingFrame> frames) {
  for (var i = 0; i < 9; i++) {
    if (!frames[i].isStrike && !frames[i].isSpare) return false;
  }
  final tenth = frames[9];
  return tenth.isStrike || tenth.isSpare;
}

bool _hasConvertedSplit(List<BowlingFrame> frames) {
  for (var i = 0; i < frames.length; i++) {
    final f = frames[i];
    if (f.splits.isEmpty) continue;
    for (final idx in f.splits) {
      if (idx + 1 < f.rolls.length && f.rolls[idx + 1] == '/') {
        return true;
      }
    }
  }
  return false;
}

bool _isDutch200(List<BowlingFrame> frames) {
  bool? lastWasStrike;
  for (var i = 0; i < 10; i++) {
    final f = frames[i];
    final currentStrike = f.isStrike;
    final currentSpare = f.isSpare;
    if (!currentStrike && !currentSpare) return false;
    if (lastWasStrike != null && currentStrike == lastWasStrike) return false;
    lastWasStrike = currentStrike;
  }
  return true;
}
