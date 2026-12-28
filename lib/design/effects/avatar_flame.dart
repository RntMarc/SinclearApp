import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../theme/design_theme.dart';

/// Shared ticker driving all visible avatar flames from a single vsync loop.
/// Avoids spinning up one [AnimationController] per list item.
class AvatarFlameClock extends ChangeNotifier {
  AvatarFlameClock._();

  static final AvatarFlameClock instance = AvatarFlameClock._();

  Ticker? _ticker;
  int _listenerCount = 0;
  double _elapsedSeconds = 0.0;

  double get elapsedSeconds => _elapsedSeconds;

  void _ensureTicker() {
    _ticker ??= Ticker((elapsed) {
      _elapsedSeconds = elapsed.inMicroseconds / 1000000.0;
      notifyListeners();
    });
    if (!_ticker!.isActive) {
      _ticker!.start();
    }
  }

  void _maybeStopTicker() {
    if (_listenerCount <= 0 && _ticker != null && _ticker!.isActive) {
      _ticker!.stop();
    }
  }

  @override
  void addListener(VoidCallback listener) {
    final wasEmpty = _listenerCount == 0;
    _listenerCount++;
    super.addListener(listener);
    if (wasEmpty) {
      _ensureTicker();
    }
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    _listenerCount = math.max(0, _listenerCount - 1);
    _maybeStopTicker();
  }
}

/// Visual parameters derived for flame level `1..10`.
class AvatarFlameSpec {
  const AvatarFlameSpec({
    required this.level,
    required this.tongueCount,
    required this.topHeightFactor,
    required this.sideSpreadFactor,
    required this.bottomRimFactor,
    required this.speed,
    required this.sparkCount,
    required this.coreMix,
  });

  final int level;
  final int tongueCount;
  final double topHeightFactor;
  final double sideSpreadFactor;
  final double bottomRimFactor;
  final double speed;
  final int sparkCount;
  final double coreMix;

  static AvatarFlameSpec forLevel(int level) {
    final l = level.clamp(1, 10);
    final t = (l - 1) / 9.0; // 0.0 at level 1 -> 1.0 at level 10
    return AvatarFlameSpec(
      level: l,
      tongueCount: (4 + (t * 9)).round(),
      topHeightFactor: 0.20 + t * 0.40,
      sideSpreadFactor: 0.07 + t * 0.14,
      bottomRimFactor: 0.04 + t * 0.06,
      speed: 0.65 + t * 0.90,
      sparkCount: l < 6 ? 0 : (l - 4).clamp(2, 6),
      coreMix: 0.58 + t * 0.26,
    );
  }
}

/// Computes the extra padding needed around an avatar of [avatarSize] so the
/// flames never clip inside their own canvas.
double avatarFlamePadding(double avatarSize, int level) {
  final spec = AvatarFlameSpec.forLevel(level);
  final radius = avatarSize / 2.0;
  return radius * (spec.topHeightFactor + 0.22);
}

/// Renders an animated, theme-adapted, shadow-free flame ring around a
/// circular avatar of diameter [avatarSize].
///
/// The inner circle is punched out via `PathOperation.difference` so the flame
/// can safely live inside an [OverlayPortal] above clipping containers without
/// ever painting over the avatar photo itself.
class AvatarFlamePainter extends CustomPainter {
  AvatarFlamePainter({
    required this.avatarSize,
    required this.level,
    required this.accentColor,
    required this.secondaryAccent,
    required this.phaseSeed,
    required this.elapsedSeconds,
    required this.animate,
  });

  final double avatarSize;
  final int level;
  final Color accentColor;
  final Color secondaryAccent;
  final double phaseSeed;
  final double elapsedSeconds;
  final bool animate;

  @override
  void paint(Canvas canvas, Size size) {
    if (level <= 0) return;

    final spec = AvatarFlameSpec.forLevel(level);
    final center = Offset(size.width / 2.0, size.height / 2.0);
    final radius = avatarSize / 2.0;
    final compactScale = avatarSize < 28 ? 0.72 : 1.0;
    final t = animate ? elapsedSeconds * spec.speed + phaseSeed : phaseSeed;

    final innerCircle = Path()
      ..addOval(
        Rect.fromCircle(center: center, radius: math.max(1, radius - 0.8)),
      );

    // Derive crisp 3-stop palette from the active theme's accentA — no shadow.
    final outerColor = Color.lerp(
      accentColor,
      const Color(0xFF000000),
      0.24,
    )!.withValues(alpha: 0.78);
    final midColor = level >= 7
        ? Color.lerp(
            accentColor,
            secondaryAccent,
            0.16,
          )!.withValues(alpha: 0.90)
        : accentColor.withValues(alpha: 0.90);
    final coreColor = Color.lerp(
      accentColor,
      const Color(0xFFFFFFFF),
      spec.coreMix,
    )!.withValues(alpha: 0.92);

    // Outer layer (broad tongues)
    final outerPath = _buildFlameRingPath(
      center: center,
      radius: radius,
      spec: spec,
      time: t,
      heightScale: 1.0 * compactScale,
      spreadScale: 1.0 * compactScale,
      wobbleAmp: 0.16,
      phaseShift: 0.0,
    );
    final outerClipped = Path.combine(
      PathOperation.difference,
      outerPath,
      innerCircle,
    );
    canvas.drawPath(outerClipped, Paint()..color = outerColor);

    // Middle layer (primary accent body)
    final midPath = _buildFlameRingPath(
      center: center,
      radius: radius,
      spec: spec,
      time: t * 1.18,
      heightScale: 0.76 * compactScale,
      spreadScale: 0.78 * compactScale,
      wobbleAmp: 0.20,
      phaseShift: 1.7,
    );
    final midClipped = Path.combine(
      PathOperation.difference,
      midPath,
      innerCircle,
    );
    canvas.drawPath(midClipped, Paint()..color = midColor);

    // Bright inner core (concentrated toward top & upper sides)
    final corePath = _buildFlameRingPath(
      center: center,
      radius: radius,
      spec: spec,
      time: t * 1.35,
      heightScale: 0.44 * compactScale,
      spreadScale: 0.50 * compactScale,
      wobbleAmp: 0.15,
      phaseShift: 3.1,
    );
    final coreClipped = Path.combine(
      PathOperation.difference,
      corePath,
      innerCircle,
    );
    canvas.drawPath(coreClipped, Paint()..color = coreColor);

    // Subtle rising sparks for high levels (6..10).
    if (spec.sparkCount > 0 && avatarSize >= 28) {
      final sparkPaint = Paint()..color = coreColor;
      for (var i = 0; i < spec.sparkCount; i++) {
        final cycle = ((t * 0.55 + i * 0.37) % 1.0);
        final angle =
            -math.pi / 2 +
            math.sin(t * 0.9 + i * 2.1) * 0.72 +
            ((i - (spec.sparkCount - 1) / 2.0) * 0.22);
        final dist =
            radius *
            (1.06 +
                spec.topHeightFactor * compactScale * (0.45 + cycle * 0.85));
        final sparkCenter = Offset(
          center.dx + math.cos(angle) * dist,
          center.dy + math.sin(angle) * dist,
        );
        final sparkRadius = math.max(
          1.0,
          radius * 0.065 * (1.0 - cycle * 0.65),
        );
        sparkPaint.color = coreColor.withValues(alpha: (1.0 - cycle) * 0.85);
        canvas.drawCircle(sparkCenter, sparkRadius, sparkPaint);
      }
    }
  }

  Path _buildFlameRingPath({
    required Offset center,
    required double radius,
    required AvatarFlameSpec spec,
    required double time,
    required double heightScale,
    required double spreadScale,
    required double wobbleAmp,
    required double phaseShift,
  }) {
    const steps = 64;
    final path = Path();
    final tongueFreq = spec.tongueCount.toDouble();

    for (var i = 0; i <= steps; i++) {
      final angle = (i / steps) * math.pi * 2.0;
      // Weight: 1.0 at top (-pi/2), ~0.45 at sides, ~0.08 at bottom (+pi/2).
      final upFactor = ((-math.sin(angle)) + 1.0) * 0.5;
      final sideFactor = math.cos(angle).abs();

      final wave1 = math.sin(angle * tongueFreq - time * 2.6 + phaseShift);
      final wave2 = math.sin(
        angle * (tongueFreq * 0.5 + 1.5) + time * 1.9 - phaseShift * 0.7,
      );
      final lick = (0.5 + 0.5 * (wave1 * 0.65 + wave2 * 0.35));

      final topContribution =
          math.pow(upFactor, 2.0).toDouble() *
          spec.topHeightFactor *
          heightScale *
          (0.55 + lick * (0.55 + wobbleAmp));
      final sideContribution =
          sideFactor *
          spec.sideSpreadFactor *
          spreadScale *
          (0.60 + lick * 0.50);
      final baseRim = spec.bottomRimFactor * spreadScale;

      final r = radius * (1.0 + baseRim + topContribution + sideContribution);
      final x = center.dx + math.cos(angle) * r;
      final y = center.dy + math.sin(angle) * r;

      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }

    path.close();
    return path;
  }

  @override
  bool shouldRepaint(covariant AvatarFlamePainter oldDelegate) {
    return oldDelegate.avatarSize != avatarSize ||
        oldDelegate.level != level ||
        oldDelegate.accentColor != accentColor ||
        oldDelegate.secondaryAccent != secondaryAccent ||
        oldDelegate.elapsedSeconds != elapsedSeconds ||
        oldDelegate.animate != animate;
  }
}

/// Renders the flame centered around an avatar of [avatarSize], listening to
/// the shared [AvatarFlameClock] unless `MediaQuery.disableAnimations` is set.
class AvatarFlameCanvas extends StatefulWidget {
  const AvatarFlameCanvas({
    required this.avatarSize,
    required this.level,
    required this.phaseSeed,
    super.key,
  });

  final double avatarSize;
  final int level;
  final double phaseSeed;

  @override
  State<AvatarFlameCanvas> createState() => _AvatarFlameCanvasState();
}

class _AvatarFlameCanvasState extends State<AvatarFlameCanvas> {
  bool _subscribed = false;

  void _syncClock(bool shouldAnimate) {
    if (shouldAnimate && !_subscribed) {
      AvatarFlameClock.instance.addListener(_onTick);
      _subscribed = true;
    } else if (!shouldAnimate && _subscribed) {
      AvatarFlameClock.instance.removeListener(_onTick);
      _subscribed = false;
    }
  }

  void _onTick() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncClock(!MediaQuery.disableAnimationsOf(context));
  }

  @override
  void dispose() {
    _syncClock(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final animate = !MediaQuery.disableAnimationsOf(context);
    final pad = avatarFlamePadding(widget.avatarSize, widget.level);
    final total = widget.avatarSize + pad * 2.0;

    return RepaintBoundary(
      child: CustomPaint(
        size: Size(total, total),
        painter: AvatarFlamePainter(
          avatarSize: widget.avatarSize,
          level: widget.level,
          accentColor: tokens.accentA,
          secondaryAccent: tokens.accentB,
          phaseSeed: widget.phaseSeed,
          elapsedSeconds: AvatarFlameClock.instance.elapsedSeconds,
          animate: animate,
        ),
      ),
    );
  }
}
