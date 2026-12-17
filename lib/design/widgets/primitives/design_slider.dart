import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import '../../theme/design_theme.dart';
import '../foundation/design_text.dart';

/// A design-token based slider with a labeled gradient track, 44 px touch
/// target, disabled state, keyboard support (Left/Right arrows), and
/// [Semantics].
///
/// Renders [label] together with a live [valueText] readout above a rounded
/// track. Tapping or dragging horizontally invokes [onChanged] with a value
/// clamped to `[min]..[max]`. Passing `null` for [onChanged] disables input.
class DesignSlider extends StatefulWidget {
  const DesignSlider({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    required this.valueText,
    this.gradient,
    this.divisions,
    super.key,
  });

  /// Caption shown above the track (e.g. "Helligkeit").
  final String label;

  /// Current value within `[min]..[max]`.
  final double value;

  final double min;
  final double max;

  /// Value callback. Passing `null` renders a disabled slider.
  final ValueChanged<double>? onChanged;

  /// Formatted current value opposite [label] (e.g. "46%").
  final String valueText;

  /// Paints the track. Defaults to a primary-tinted ramp.
  final Gradient? gradient;

  /// Optional discrete step count for snapping and keyboard stepping.
  final int? divisions;

  @override
  State<DesignSlider> createState() => _DesignSliderState();
}

class _DesignSliderState extends State<DesignSlider> {
  bool _focused = false;

  bool get _enabled => widget.onChanged != null && widget.max > widget.min;

  double _snap(double raw) {
    final clamped = raw.clamp(widget.min, widget.max);
    final divs = widget.divisions;
    if (divs == null || divs <= 0) return clamped;
    final range = widget.max - widget.min;
    final step = ((clamped - widget.min) / range * divs).round();
    return (widget.min + step * (range / divs)).clamp(widget.min, widget.max);
  }

  double _steppedValue(int delta) {
    final range = widget.max - widget.min;
    final step = widget.divisions != null && widget.divisions! > 0
        ? range / widget.divisions!
        : range * 0.05;
    return _snap(widget.value + delta * step);
  }

  void _stepBy(int delta) {
    if (!_enabled) return;
    widget.onChanged!(_steppedValue(delta));
  }

  String _stepPercent(int delta) {
    final range = widget.max - widget.min;
    if (range <= 0) return widget.valueText;
    final pct = ((_steppedValue(delta) - widget.min) / range * 100).round();
    return '$pct%';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    const trackHeight = 18.0;
    const touchHeight = 44.0;
    const thumbSize = 14.0;
    const thumbInset = 8.0;
    final range = widget.max - widget.min;
    final t = range > 0 ? ((widget.value - widget.min) / range).clamp(0.0, 1.0) : 0.0;

    return Semantics(
      slider: true,
      enabled: _enabled,
      label: widget.label,
      value: widget.valueText,
      increasedValue: _enabled ? _stepPercent(1) : null,
      decreasedValue: _enabled ? _stepPercent(-1) : null,
      onIncrease: _enabled ? () => _stepBy(1) : null,
      onDecrease: _enabled ? () => _stepBy(-1) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: DesignText(
                  widget.label,
                  style: DesignTextStyle.label,
                  color: _enabled ? tokens.textHigh : tokens.disabledForeground,
                ),
              ),
              DesignText(
                widget.valueText,
                style: DesignTextStyle.label,
                color: tokens.textLow,
              ),
            ],
          ),
          LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth.isFinite
                  ? constraints.maxWidth
                  : 200.0;
              final span = width - 2 * thumbInset;
              final x = span > 0 ? thumbInset + t * span : thumbInset;

              void pick(double dx) {
                if (!_enabled || span <= 0) return;
                final fraction = ((dx - thumbInset) / span).clamp(0.0, 1.0);
                widget.onChanged!(_snap(widget.min + fraction * range));
              }

              final trackDecoration = BoxDecoration(
                borderRadius: BorderRadius.circular(trackHeight / 2),
                gradient: _enabled
                    ? (widget.gradient ??
                          LinearGradient(
                            colors: <Color>[
                              tokens.surfaceVariant,
                              tokens.primary,
                            ],
                          ))
                    : null,
                color: _enabled ? null : tokens.disabledBackground,
                border: Border.all(
                  color: _focused
                      ? tokens.focusRing
                      : tokens.border.withValues(alpha: 0.6),
                  width: _focused ? 2 : 1,
                ),
                boxShadow: _enabled ? tokens.surfaceShadow : null,
              );

              return FocusableActionDetector(
                enabled: _enabled,
                mouseCursor: _enabled
                    ? SystemMouseCursors.click
                    : MouseCursor.defer,
                onShowFocusHighlight: (v) {
                  if (_focused != v) setState(() => _focused = v);
                },
                shortcuts: const <ShortcutActivator, Intent>{
                  SingleActivator(LogicalKeyboardKey.arrowRight):
                      _SliderStepIntent(1),
                  SingleActivator(LogicalKeyboardKey.arrowUp):
                      _SliderStepIntent(1),
                  SingleActivator(LogicalKeyboardKey.arrowLeft):
                      _SliderStepIntent(-1),
                  SingleActivator(LogicalKeyboardKey.arrowDown):
                      _SliderStepIntent(-1),
                },
                actions: <Type, Action<Intent>>{
                  _SliderStepIntent: CallbackAction<_SliderStepIntent>(
                    onInvoke: (intent) {
                      _stepBy(intent.delta);
                      return null;
                    },
                  ),
                },
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: _enabled
                      ? (d) => pick(d.localPosition.dx)
                      : null,
                  onHorizontalDragStart: _enabled
                      ? (d) => pick(d.localPosition.dx)
                      : null,
                  onHorizontalDragUpdate: _enabled
                      ? (d) => pick(d.localPosition.dx)
                      : null,
                  child: SizedBox(
                    width: width,
                    height: touchHeight,
                    child: Center(
                      child: Container(
                        width: width,
                        height: trackHeight,
                        decoration: trackDecoration,
                        child: Stack(
                          alignment: Alignment.centerLeft,
                          children: <Widget>[
                            Positioned(
                              left: x - thumbSize / 2,
                              child: _SliderThumb(
                                size: thumbSize,
                                enabled: _enabled,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _SliderStepIntent extends Intent {
  const _SliderStepIntent(this.delta);
  final int delta;
}

class _SliderThumb extends StatelessWidget {
  const _SliderThumb({required this.size, required this.enabled});

  final double size;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: enabled ? tokens.mediaForeground : tokens.disabledForeground,
        shape: BoxShape.circle,
        border: Border.all(
          color: enabled ? tokens.mediaForeground : tokens.border,
          width: 2,
        ),
        boxShadow: tokens.surfaceShadow,
      ),
    );
  }
}
