import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

/// Transient pinch-to-zoom for full-screen content.
///
/// [child] follows the pinch, [overlay] is painted unscaled above it and keeps
/// its own gestures. Zooming is never sticky: as soon as a finger leaves the
/// screen, [child] animates back to 1:1 (instantly if animations are
/// disabled).
///
/// Single-finger gestures stay untouched — the recognizer only claims the
/// gesture arena once a second finger lands, so taps and the surrounding
/// dismiss drag keep working exactly as before.
class PinchZoom extends StatefulWidget {
  const PinchZoom({
    required this.child,
    required this.overlay,
    this.maxScale = 4,
    super.key,
  });

  /// Content that zooms with the pinch.
  final Widget child;

  /// Content painted above [child] that must not zoom.
  final Widget overlay;

  /// Upper bound of the zoom factor.
  final double maxScale;

  @override
  State<PinchZoom> createState() => _PinchZoomState();
}

class _PinchZoomState extends State<PinchZoom>
    with SingleTickerProviderStateMixin {
  static const Duration _resetDuration = Duration(milliseconds: 180);

  /// Current zoom and the point it is anchored to, in local coordinates.
  final ValueNotifier<({double scale, Offset focal})> _zoom = ValueNotifier((
    scale: 1,
    focal: Offset.zero,
  ));

  late final AnimationController _reset = AnimationController(
    vsync: this,
    duration: _resetDuration,
    value: 1,
  )..addListener(_onResetTick);

  /// Zoom at the moment the current pinch (or the running reset) started.
  double _baseScale = 1;

  @override
  void dispose() {
    _reset.dispose();
    _zoom.dispose();
    super.dispose();
  }

  void _onResetTick() {
    final progress = Curves.easeOutCubic.transform(_reset.value);
    final scale = _baseScale + (1 - _baseScale) * progress;
    _zoom.value = (scale: scale <= 1.001 ? 1 : scale, focal: _zoom.value.focal);
  }

  void _onScaleStart(ScaleStartDetails details) {
    _reset.stop();
    _baseScale = _zoom.value.scale;
  }

  void _onScaleUpdate(ScaleUpdateDetails details) {
    _zoom.value = (
      scale: (_baseScale * details.scale).clamp(1.0, widget.maxScale),
      focal: details.localFocalPoint,
    );
  }

  void _onScaleEnd(ScaleEndDetails details) {
    // Adding a third finger ends the sequence too; only a real release resets.
    if (details.pointerCount >= 2) return;
    _startReset();
  }

  void _startReset() {
    final scale = _zoom.value.scale;
    if (scale <= 1) return;
    _baseScale = scale;
    if (MediaQuery.disableAnimationsOf(context)) {
      _zoom.value = (scale: 1, focal: _zoom.value.focal);
      return;
    }
    _reset.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    return RawGestureDetector(
      behavior: HitTestBehavior.opaque,
      gestures: <Type, GestureRecognizerFactory>{
        _TwoFingerScaleGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<
              _TwoFingerScaleGestureRecognizer
            >(
              () => _TwoFingerScaleGestureRecognizer(debugOwner: this),
              (recognizer) => recognizer
                ..onStart = _onScaleStart
                ..onUpdate = _onScaleUpdate
                ..onEnd = _onScaleEnd,
            ),
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRect(
            child: ValueListenableBuilder<({double scale, Offset focal})>(
              valueListenable: _zoom,
              child: widget.child,
              builder: (context, zoom, child) => Transform(
                transform: Matrix4.identity()
                  ..translateByDouble(zoom.focal.dx, zoom.focal.dy, 0, 1)
                  ..scaleByDouble(zoom.scale, zoom.scale, 1, 1)
                  ..translateByDouble(-zoom.focal.dx, -zoom.focal.dy, 0, 1),
                child: child,
              ),
            ),
          ),
          widget.overlay,
        ],
      ),
    );
  }
}

/// [ScaleGestureRecognizer] that only claims gestures made with at least two
/// touch fingers.
///
/// With a single finger it stays pending, so taps, horizontal swipes and the
/// vertical dismiss drag win the arena as usual. The second finger resolves the
/// arena immediately — before any drag slop is reached — so both fingers drive
/// the zoom exclusively.
///
/// Trackpads are ignored on purpose: their two-finger scroll also arrives as a
/// pan/zoom sequence and would drag the story around without a zoom.
class _TwoFingerScaleGestureRecognizer extends ScaleGestureRecognizer {
  _TwoFingerScaleGestureRecognizer({super.debugOwner})
    : super(supportedDevices: const {PointerDeviceKind.touch});

  @override
  void handleEvent(PointerEvent event) {
    super.handleEvent(event);
    if (pointerCount > 1) resolve(GestureDisposition.accepted);
  }

  @override
  bool isPointerPanZoomAllowed(PointerPanZoomStartEvent event) => false;

  @override
  void resolve(GestureDisposition disposition) {
    if (disposition == GestureDisposition.accepted && pointerCount < 2) return;
    super.resolve(disposition);
  }

  @override
  String get debugDescription => 'two-finger scale';
}
