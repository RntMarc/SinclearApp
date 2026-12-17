import 'package:flutter/widgets.dart';
import '../../theme/design_theme.dart';

/// Custom linear progress bar (determinate or indeterminate) built purely on
/// [DesignTokens] (no Material `LinearProgressIndicator`).
class DesignProgressBar extends StatefulWidget {
  const DesignProgressBar({
    this.value,
    this.height = 6,
    this.color,
    this.semanticLabel = 'Fortschritt',
    super.key,
  });

  /// Fraction in `0.0..1.0`, or `null` for an indeterminate sliding bar.
  final double? value;

  /// Bar thickness in logical pixels.
  final double height;

  /// Fill color. Defaults to `tokens.primary`.
  final Color? color;

  /// Accessibility label for screen readers.
  final String semanticLabel;

  @override
  State<DesignProgressBar> createState() => _DesignProgressBarState();
}

class _DesignProgressBarState extends State<DesignProgressBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant DesignProgressBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      _syncAnimation();
    }
  }

  void _syncAnimation() {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    if (widget.value != null || reducedMotion) {
      _controller.stop();
      _controller.value = 0.5;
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
    final tokens = DesignTheme.of(context);
    final fillColor = widget.color ?? tokens.primary;
    final radius = BorderRadius.circular(tokens.radiusPill);
    final clamped = widget.value?.clamp(0.0, 1.0);
    final percentText = clamped != null ? '${(clamped * 100).round()}%' : null;

    return Semantics(
      label: widget.semanticLabel,
      value: percentText,
      child: ClipRRect(
        borderRadius: radius,
        child: Container(
          height: widget.height,
          width: double.infinity,
          color: tokens.surfaceVariant,
          child: clamped != null
              ? FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: clamped,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: fillColor,
                      borderRadius: radius,
                    ),
                  ),
                )
              : AnimatedBuilder(
                  animation: _controller,
                  builder: (context, _) {
                    final alignmentX = -1.4 + _controller.value * 2.8;
                    return Align(
                      alignment: Alignment(alignmentX, 0),
                      child: FractionallySizedBox(
                        widthFactor: 0.35,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: fillColor,
                            borderRadius: radius,
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ),
    );
  }
}
