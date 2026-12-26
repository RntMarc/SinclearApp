import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/theme/design_theme.dart';

/// Transientes Zwei-Finger-Pinch-to-Zoom für Vollbild-Stories.
///
/// [child] folgt der Zoom-Geste, [overlay] bleibt unskaliert darüber liegen
/// und behält seine eigenen Gesten. Sobald ein Finger losgelassen wird,
/// animiert [child] über `tokens.durationNormal` auf 1:1 zurück (sofort bei
/// aktivierter Option *Reduzierte Bewegung*).
///
/// Einfingrige Gesten (Taps, horizontales Wischen zwischen Personen,
/// vertikales Schließen) werden nicht abgefangen, weil der Recognizer erst ab
/// dem zweiten Finger die Gesture-Arena beansprucht.
class StoryPinchZoom extends StatefulWidget {
  const StoryPinchZoom({
    required this.child,
    required this.overlay,
    this.maxScale = 4,
    super.key,
  });

  /// Inhalt, der beim Pinch-Zoom skaliert wird.
  final Widget child;

  /// Unskaliertes Chrome-Overlay über [child].
  final Widget overlay;

  /// Maximaler Zoomfaktor.
  final double maxScale;

  @override
  State<StoryPinchZoom> createState() => _StoryPinchZoomState();
}

class _StoryPinchZoomState extends State<StoryPinchZoom>
    with SingleTickerProviderStateMixin {
  final ValueNotifier<({double scale, Offset focal})> _zoom = ValueNotifier((
    scale: 1,
    focal: Offset.zero,
  ));

  late final AnimationController _reset = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
    value: 1,
  )..addListener(_onResetTick);

  double _baseScale = 1;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final tokens = DesignTheme.maybeOf(context);
    if (tokens != null) {
      _reset.duration = tokens.durationNormal;
    }
  }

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

/// [ScaleGestureRecognizer], der erst ab mindestens zwei Touch-Fingern aktiv
/// wird und Trackpad-Scroll-Events bewusst ignoriert.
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
  String get debugDescription => 'story two-finger scale';
}
