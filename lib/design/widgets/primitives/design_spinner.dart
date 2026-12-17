import 'dart:math' as math;
import 'package:flutter/widgets.dart';
import '../../theme/design_theme.dart';

/// Custom loading indicator rendered purely with [CustomPaint] (no Material
/// `CircularProgressIndicator`).
///
/// Respects `MediaQuery.disableAnimationsOf(context)` by pausing rotation in
/// reduced-motion mode, and announces itself to screen readers via [Semantics].
class DesignSpinner extends StatefulWidget {
  const DesignSpinner({
    this.size = 24,
    this.strokeWidth = 2.5,
    this.color,
    this.semanticLabel = 'Wird geladen',
    super.key,
  });

  /// Outer diameter in logical pixels.
  final double size;

  /// Arc stroke thickness.
  final double strokeWidth;

  /// Arc color. Defaults to `tokens.primary`.
  final Color? color;

  /// Screen-reader label announced while loading.
  final String semanticLabel;

  @override
  State<DesignSpinner> createState() => _DesignSpinnerState();
}

class _DesignSpinnerState extends State<DesignSpinner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    if (reducedMotion) {
      _controller.stop();
      _controller.value = 0.25;
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.maybeOf(context);
    final effectiveColor =
        widget.color ?? tokens?.primary ?? DesignTokens.defaultCustomAccent;
    final trackColor = effectiveColor.withValues(alpha: 0.22);

    return Semantics(
      label: widget.semanticLabel,
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) => CustomPaint(
            painter: _SpinnerPainter(
              progress: _controller.value,
              color: effectiveColor,
              trackColor: trackColor,
              strokeWidth: widget.strokeWidth,
            ),
          ),
        ),
      ),
    );
  }
}

class _SpinnerPainter extends CustomPainter {
  const _SpinnerPainter({
    required this.progress,
    required this.color,
    required this.trackColor,
    required this.strokeWidth,
  });

  final double progress;
  final Color color;
  final Color trackColor;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final inset = rect.deflate(strokeWidth / 2);
    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawOval(inset, trackPaint);

    final arcPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    final startAngle = progress * 2 * math.pi - math.pi / 2;
    canvas.drawArc(inset, startAngle, math.pi * 1.35, false, arcPaint);
  }

  @override
  bool shouldRepaint(covariant _SpinnerPainter old) =>
      old.progress != progress ||
      old.color != color ||
      old.trackColor != trackColor ||
      old.strokeWidth != strokeWidth;
}
