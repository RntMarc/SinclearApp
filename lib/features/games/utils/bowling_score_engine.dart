import '../models/bowling_models.dart';

/// Ergebnis einer Live- oder Final-Berechnung für 10 Bowling-Frames.
class BowlingScoreCalculation {
  const BowlingScoreCalculation({
    required this.frames,
    required this.totalScore,
    required this.maxPossibleScore,
    required this.isComplete,
    required this.strikes,
    required this.spares,
    required this.fouls,
    required this.gutters,
    required this.splits,
  });

  final List<BowlingFrame> frames;
  final int totalScore;
  final int maxPossibleScore;
  final bool isComplete;
  final int strikes;
  final int spares;
  final int fouls;
  final int gutters;
  final int splits;
}

/// Client-seitige Bowling-Scoring-Engine (spiegelt `BowlingScoreCalculator.php`).
///
/// Unterstützt auch **unvollständige** Live-Spiele auf der Bahn: solange
/// Bonuswürfe fehlen, bleibt `frame.score` `null`, und `maxPossibleScore`
/// zeigt das aktuell noch erreichbare Maximum.
abstract final class BowlingScoreEngine {
  static const int frameCount = 10;

  static List<BowlingFrame> emptyFrames() => List<BowlingFrame>.generate(
    frameCount,
    (_) => const BowlingFrame(rolls: <String>[]),
  );

  /// Normalisiert ein Wurf-Symbol (`0` → `-`, Großschreibung).
  static String normalizeSymbol(String raw) {
    final s = raw.trim().toUpperCase();
    if (s == '0') return '-';
    return s;
  }

  /// Prüft, ob ein Frame abgeschlossen ist.
  static bool isFrameComplete(int frameIndex, List<String> rolls) {
    if (rolls.isEmpty) return false;
    if (frameIndex < 9) {
      if (rolls.first == 'X') return true;
      return rolls.length >= 2;
    }
    // 10. Frame
    if (rolls.length < 2) return false;
    if (rolls.first == 'X' || rolls[1] == '/') {
      return rolls.length >= 3;
    }
    return true;
  }

  /// Prüft, ob am Wurf-Index `rollIndex` im Frame `frameIndex` ein frisches
  /// volles Pin-Rack steht (Strike / Split erlaubt).
  static bool isFreshRack(int frameIndex, List<String> rolls, int rollIndex) {
    if (rollIndex == 0) return true;
    if (frameIndex < 9) return false;
    if (rollIndex == 1 && rolls.isNotEmpty && rolls[0] == 'X') return true;
    if (rollIndex == 2 && rolls.length >= 2) {
      return (rolls[0] == 'X' && rolls[1] == 'X') || rolls[1] == '/';
    }
    return false;
  }

  /// Liefert die für den nächsten Wurf gültigen Tasten-Symbole.
  static Set<String> allowedNextSymbols(int frameIndex, List<String> rolls) {
    if (isFrameComplete(frameIndex, rolls)) return const <String>{};
    final idx = rolls.length;
    if (isFreshRack(frameIndex, rolls, idx)) {
      return const <String>{
        '-',
        '1',
        '2',
        '3',
        '4',
        '5',
        '6',
        '7',
        '8',
        '9',
        'X',
        'F',
      };
    }
    final prev = _pinsOf(rolls[idx - 1]);
    final remaining = 9 - prev;
    return <String>{'-', 'F', for (var p = 1; p <= remaining; p++) '$p', '/'};
  }

  /// Prüft, ob ein Split am letzten eingegebenen Wurf markierbar ist.
  static bool canToggleSplitOnLastRoll(int frameIndex, List<String> rolls) {
    if (rolls.isEmpty) return false;
    final idx = rolls.length - 1;
    if (!isFreshRack(frameIndex, rolls, idx)) return false;
    final sym = rolls[idx];
    if (sym == 'X' || sym == '/' || sym == '-' || sym == 'F') return false;
    final pins = int.tryParse(sym) ?? 0;
    return pins >= 1 && pins <= 8;
  }

  /// Berechnet kumulierte Frame-Scores, Statistiken und Max-Score.
  static BowlingScoreCalculation calculate(List<BowlingFrame> rawFrames) {
    final frames = List<BowlingFrame>.generate(
      frameCount,
      (i) => i < rawFrames.length
          ? rawFrames[i]
          : const BowlingFrame(rolls: <String>[]),
    );

    final allPins = <int>[];
    final startOffsets = <int>[];
    var strikes = 0;
    var spares = 0;
    var fouls = 0;
    var gutters = 0;
    var splits = 0;
    var allComplete = true;

    for (var i = 0; i < frameCount; i++) {
      startOffsets.add(allPins.length);
      final f = frames[i];
      if (!isFrameComplete(i, f.rolls)) allComplete = false;
      splits += f.splits.length;

      for (var r = 0; r < f.rolls.length; r++) {
        final sym = normalizeSymbol(f.rolls[r]);
        if (sym == 'X') {
          strikes++;
          allPins.add(10);
        } else if (sym == '/') {
          spares++;
          final prev = r > 0 ? _pinsOf(f.rolls[r - 1]) : 0;
          allPins.add(10 - prev);
        } else if (sym == 'F') {
          fouls++;
          allPins.add(0);
        } else if (sym == '-') {
          gutters++;
          allPins.add(0);
        } else {
          allPins.add(_pinsOf(sym));
        }
      }
    }

    final resultFrames = <BowlingFrame>[];
    var running = 0;
    var lastResolvedTotal = 0;

    for (var i = 0; i < frameCount; i++) {
      final f = frames[i];
      final offset = startOffsets[i];
      final complete = isFrameComplete(i, f.rolls);
      int? frameScore;

      if (complete) {
        if (i < 9) {
          if (f.isStrike) {
            if (offset + 2 < allPins.length) {
              frameScore = 10 + allPins[offset + 1] + allPins[offset + 2];
            }
          } else if (f.isSpare) {
            if (offset + 2 < allPins.length) {
              frameScore = 10 + allPins[offset + 2];
            }
          } else {
            frameScore = allPins[offset] + allPins[offset + 1];
          }
        } else {
          var sum = 0;
          for (var r = 0; r < f.rolls.length; r++) {
            sum += allPins[offset + r];
          }
          frameScore = sum;
        }
      }

      if (frameScore != null) {
        running += frameScore;
        lastResolvedTotal = running;
        resultFrames.add(f.copyWith(score: running));
      } else {
        resultFrames.add(f.copyWith(clearScore: true));
      }
    }

    final maxPossible = _computeMaxPossible(frames);

    return BowlingScoreCalculation(
      frames: resultFrames,
      totalScore: lastResolvedTotal,
      maxPossibleScore: maxPossible,
      isComplete: allComplete,
      strikes: strikes,
      spares: spares,
      fouls: fouls,
      gutters: gutters,
      splits: splits,
    );
  }

  /// Berechnet den maximal noch erreichbaren Endscore, indem alle offenen
  /// Würfe optimal aufgefüllt werden (Strikes bzw. Spare bei begonnener Runde).
  static int _computeMaxPossible(List<BowlingFrame> frames) {
    final completedPins = <int>[];
    final startOffsets = <int>[];
    final filledRolls = <List<String>>[];

    for (var i = 0; i < frameCount; i++) {
      final rolls = List<String>.from(frames[i].rolls);
      while (!isFrameComplete(i, rolls)) {
        final allowed = allowedNextSymbols(i, rolls);
        if (allowed.contains('X')) {
          rolls.add('X');
        } else if (allowed.contains('/')) {
          rolls.add('/');
        } else {
          rolls.add('9');
        }
      }
      filledRolls.add(rolls);
      startOffsets.add(completedPins.length);
      for (var r = 0; r < rolls.length; r++) {
        final sym = normalizeSymbol(rolls[r]);
        if (sym == 'X') {
          completedPins.add(10);
        } else if (sym == '/') {
          completedPins.add(10 - (r > 0 ? _pinsOf(rolls[r - 1]) : 0));
        } else {
          completedPins.add(_pinsOf(sym));
        }
      }
    }

    var total = 0;
    for (var i = 0; i < frameCount; i++) {
      final rolls = filledRolls[i];
      final offset = startOffsets[i];
      if (i < 9) {
        if (rolls.first == 'X') {
          total += 10 + completedPins[offset + 1] + completedPins[offset + 2];
        } else if (rolls.length >= 2 && rolls[1] == '/') {
          total += 10 + completedPins[offset + 2];
        } else {
          total += completedPins[offset] + completedPins[offset + 1];
        }
      } else {
        for (var r = 0; r < rolls.length; r++) {
          total += completedPins[offset + r];
        }
      }
    }
    return total.clamp(0, 300);
  }

  static int _pinsOf(String sym) {
    final s = normalizeSymbol(sym);
    if (s == 'X') return 10;
    if (s == '-' || s == 'F') return 0;
    return int.tryParse(s) ?? 0;
  }
}
