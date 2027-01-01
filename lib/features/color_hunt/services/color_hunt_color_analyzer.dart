import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../models/color_hunt_models.dart';

/// Clientseitige HSV-Farbprüfung (spiegelt `ColorHuntColorAnalyzer` der API)
/// für sofortiges Soft-Check-Feedback direkt nach dem Fotografieren.
class ColorHuntColorAnalyzer {
  static const int lowMatchThreshold = 20;

  static const Map<String, _ColorSpec> _specs = <String, _ColorSpec>{
    'red': _ColorSpec(
      hueRanges: <(double, double)>[(0, 16), (342, 360)],
      minSat: 0.30,
      minVal: 0.22,
      maxVal: 1.0,
    ),
    'orange': _ColorSpec(
      hueRanges: <(double, double)>[(16, 42)],
      minSat: 0.35,
      minVal: 0.35,
      maxVal: 1.0,
    ),
    'yellow': _ColorSpec(
      hueRanges: <(double, double)>[(42, 72)],
      minSat: 0.30,
      minVal: 0.38,
      maxVal: 1.0,
    ),
    'green': _ColorSpec(
      hueRanges: <(double, double)>[(72, 160)],
      minSat: 0.22,
      minVal: 0.18,
      maxVal: 1.0,
    ),
    'cyan': _ColorSpec(
      hueRanges: <(double, double)>[(160, 202)],
      minSat: 0.24,
      minVal: 0.22,
      maxVal: 1.0,
    ),
    'blue': _ColorSpec(
      hueRanges: <(double, double)>[(202, 250)],
      minSat: 0.24,
      minVal: 0.18,
      maxVal: 1.0,
    ),
    'indigo': _ColorSpec(
      hueRanges: <(double, double)>[(232, 272)],
      minSat: 0.22,
      minVal: 0.18,
      maxVal: 1.0,
    ),
    'purple': _ColorSpec(
      hueRanges: <(double, double)>[(265, 305)],
      minSat: 0.22,
      minVal: 0.20,
      maxVal: 1.0,
    ),
    'pink': _ColorSpec(
      hueRanges: <(double, double)>[(305, 345)],
      minSat: 0.24,
      minVal: 0.25,
      maxVal: 1.0,
    ),
    'brown': _ColorSpec(
      hueRanges: <(double, double)>[(10, 45)],
      minSat: 0.24,
      minVal: 0.12,
      maxVal: 0.58,
    ),
  };

  /// Analysiert komprimierte Bild-Bytes auf die Zielfarbe [colorKey].
  static ColorHuntLocalAnalysis analyzeBytes(Uint8List bytes, String colorKey) {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) {
      return const ColorHuntLocalAnalysis(
        matchPercent: 0,
        estimatedPoints: 1,
        isLowMatch: true,
      );
    }

    final sample = decoded.width > 96 || decoded.height > 96
        ? img.copyResize(decoded, width: 96, height: 96)
        : decoded;

    final w = sample.width;
    final h = sample.height;
    var matchedWeight = 0.0;
    var totalWeight = 0.0;

    for (var y = 0; y < h; y += 2) {
      final ny = h > 1 ? (y / (h - 1)) * 2.0 - 1.0 : 0.0;
      for (var x = 0; x < w; x += 2) {
        final nx = w > 1 ? (x / (w - 1)) * 2.0 - 1.0 : 0.0;
        final weight = (nx * nx + ny * ny) <= 0.45 ? 1.5 : 1.0;

        final pixel = sample.getPixel(x, y);
        totalWeight += weight;
        if (rgbMatchesColor(
          pixel.r.toInt(),
          pixel.g.toInt(),
          pixel.b.toInt(),
          colorKey,
        )) {
          matchedWeight += weight;
        }
      }
    }

    final percent = totalWeight <= 0
        ? 0
        : ((matchedWeight / totalWeight) * 100.0).round().clamp(0, 100);
    return ColorHuntLocalAnalysis(
      matchPercent: percent,
      estimatedPoints: pointsForMatchPercent(percent),
      isLowMatch: percent < lowMatchThreshold,
    );
  }

  /// Prüft, ob ein RGB-Wert in den HSV-Zielbereich von [colorKey] fällt.
  static bool rgbMatchesColor(int r, int g, int b, String colorKey) {
    final spec = _specs[colorKey];
    if (spec == null) return false;

    final (h, s, v) = rgbToHsv(r, g, b);
    if (s < spec.minSat || v < spec.minVal || v > spec.maxVal) {
      return false;
    }
    for (final (minH, maxH) in spec.hueRanges) {
      if (h >= minH && h <= maxH) return true;
    }
    return false;
  }

  /// Wandelt RGB (`0..255`) in `(hue 0..360, sat 0..1, val 0..1)` um.
  static (double, double, double) rgbToHsv(int r, int g, int b) {
    final rf = r / 255.0;
    final gf = g / 255.0;
    final bf = b / 255.0;

    final maxC = rf > gf ? (rf > bf ? rf : bf) : (gf > bf ? gf : bf);
    final minC = rf < gf ? (rf < bf ? rf : bf) : (gf < bf ? gf : bf);
    final delta = maxC - minC;

    var hue = 0.0;
    if (delta > 0.00001) {
      if (maxC == rf) {
        hue = 60.0 * (((gf - bf) / delta) % 6.0);
      } else if (maxC == gf) {
        hue = 60.0 * (((bf - rf) / delta) + 2.0);
      } else {
        hue = 60.0 * (((rf - gf) / delta) + 4.0);
      }
      if (hue < 0.0) hue += 360.0;
    }

    final sat = maxC > 0.00001 ? delta / maxC : 0.0;
    return (hue, sat, maxC);
  }

  /// Spiegelt die serverseitige Punkte-Staffel (1–10 Punkte je Feld).
  static int pointsForMatchPercent(int matchPercent) {
    final clamped = matchPercent.clamp(0, 100);
    if (clamped >= 55) return 10;
    if (clamped >= 45) return 9;
    if (clamped >= 36) return 8;
    if (clamped >= 28) return 7;
    if (clamped >= 22) return 6;
    if (clamped >= 16) return 5;
    if (clamped >= 11) return 4;
    if (clamped >= 7) return 3;
    if (clamped >= 3) return 2;
    return 1;
  }
}

class _ColorSpec {
  const _ColorSpec({
    required this.hueRanges,
    required this.minSat,
    required this.minVal,
    required this.maxVal,
  });

  final List<(double, double)> hueRanges;
  final double minSat;
  final double minVal;
  final double maxVal;
}
