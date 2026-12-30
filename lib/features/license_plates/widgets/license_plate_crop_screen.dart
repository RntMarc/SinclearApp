import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_tab_bar.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/primitives/design_spinner.dart';

/// Wählbare Rahmen-Seitenverhältnisse für den Kennzeichen-Cropper.
enum PlateCropAspect {
  narrow('3:1', 3.0),
  standard('2:1', 2.0),
  square('1:1', 1.0);

  const PlateCropAspect(this.label, this.ratio);

  final String label;
  final double ratio;
}

/// Öffnet den plattformübergreifenden, auf Kennzeichen optimierten Cropper.
///
/// Liefert das zugeschnittene JPEG als [Uint8List] oder `null` bei Abbruch.
Future<Uint8List?> showLicensePlateCropScreen(
  BuildContext context, {
  required Uint8List imageBytes,
}) {
  return Navigator.of(context, rootNavigator: true).push<Uint8List>(
    PageRouteBuilder<Uint8List>(
      pageBuilder: (_, _, _) => _LicensePlateCropScreen(imageBytes: imageBytes),
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
    ),
  );
}

class _LicensePlateCropScreen extends StatefulWidget {
  const _LicensePlateCropScreen({required this.imageBytes});

  final Uint8List imageBytes;

  @override
  State<_LicensePlateCropScreen> createState() =>
      _LicensePlateCropScreenState();
}

class _LicensePlateCropScreenState extends State<_LicensePlateCropScreen> {
  final TransformationController _transform = TransformationController();

  img.Image? _decoded;
  Uint8List? _displayBytes;
  PlateCropAspect _aspect = PlateCropAspect.standard;
  bool _busy = true;
  bool _cropping = false;
  Size _viewportSize = Size.zero;
  Rect _cropRect = Rect.zero;
  bool _initializedTransform = false;

  @override
  void initState() {
    super.initState();
    _prepareImage();
  }

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  Future<void> _prepareImage() async {
    try {
      var decoded = img.decodeImage(widget.imageBytes);
      if (decoded != null) {
        decoded = img.bakeOrientation(decoded);
        // Vorschau vernünftig begrenzen, damit Pan/Zoom flüssig bleibt (Web/Android).
        if (decoded.width > 1600 || decoded.height > 1600) {
          decoded = decoded.width >= decoded.height
              ? img.copyResize(decoded, width: 1600)
              : img.copyResize(decoded, height: 1600);
        }
        final encoded = Uint8List.fromList(img.encodeJpg(decoded, quality: 88));
        if (!mounted) return;
        setState(() {
          _decoded = decoded;
          _displayBytes = encoded;
          _busy = false;
          _initializedTransform = false;
        });
        return;
      }
    } catch (_) {}
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  void _rotate90() {
    final current = _decoded;
    if (current == null || _busy || _cropping) return;
    setState(() => _busy = true);
    final rotated = img.copyRotate(current, angle: 90);
    final encoded = Uint8List.fromList(img.encodeJpg(rotated, quality: 88));
    setState(() {
      _decoded = rotated;
      _displayBytes = encoded;
      _busy = false;
      _initializedTransform = false;
    });
  }

  Rect _computeCropRect(Size viewport, PlateCropAspect aspect) {
    final maxW = math.max(120.0, viewport.width - 40);
    final maxH = math.max(80.0, viewport.height - 48);
    var w = maxW;
    var h = w / aspect.ratio;
    if (h > maxH) {
      h = maxH;
      w = h * aspect.ratio;
    }
    return Rect.fromCenter(
      center: Offset(viewport.width / 2, viewport.height / 2),
      width: w,
      height: h,
    );
  }

  /// Berechnet das initiale Rechteck des Bildes im `viewport` bei `BoxFit.contain`.
  Rect _containedImageRect(Size viewport, img.Image image) {
    final scale = math.min(
      viewport.width / image.width,
      viewport.height / image.height,
    );
    final drawW = image.width * scale;
    final drawH = image.height * scale;
    return Rect.fromLTWH(
      (viewport.width - drawW) / 2,
      (viewport.height - drawH) / 2,
      drawW,
      drawH,
    );
  }

  void _resetZoom({double zoomFactor = 1.45}) {
    final image = _decoded;
    if (image == null || _viewportSize.isEmpty || _cropRect.isEmpty) return;

    final base = _containedImageRect(_viewportSize, image);
    // Mindestens so weit zoomen, dass die Rahmenbox vollständig ausgefüllt ist.
    final minCover = math.max(
      _cropRect.width / base.width,
      _cropRect.height / base.height,
    );
    final targetScale = math.max(minCover, zoomFactor).clamp(1.0, 5.0);
    final cx = _viewportSize.width / 2;
    final cy = _viewportSize.height / 2;

    final matrix = Matrix4.identity()
      ..translateByDouble(cx, cy, 0, 1)
      ..scaleByDouble(targetScale, targetScale, 1, 1)
      ..translateByDouble(-cx, -cy, 0, 1);
    _transform.value = matrix;
  }

  void _nudgeZoom(double factor) {
    if (_viewportSize.isEmpty) return;
    final current = _transform.value.clone();
    final currentScale = current.getMaxScaleOnAxis();
    final nextScale = (currentScale * factor).clamp(1.0, 6.0);
    final ratio = nextScale / currentScale;
    final cx = _viewportSize.width / 2;
    final cy = _viewportSize.height / 2;

    final aroundCenter = Matrix4.identity()
      ..translateByDouble(cx, cy, 0, 1)
      ..scaleByDouble(ratio, ratio, 1, 1)
      ..translateByDouble(-cx, -cy, 0, 1);
    _transform.value = aroundCenter.multiplied(current);
  }

  Future<void> _confirmCrop() async {
    final image = _decoded;
    if (image == null || _cropping || _viewportSize.isEmpty) return;
    setState(() => _cropping = true);

    try {
      final base = _containedImageRect(_viewportSize, image);
      final inverted = Matrix4.inverted(_transform.value);
      final topLeft = MatrixUtils.transformPoint(inverted, _cropRect.topLeft);
      final bottomRight = MatrixUtils.transformPoint(
        inverted,
        _cropRect.bottomRight,
      );

      final pxPerLogicalX = image.width / base.width;
      final pxPerLogicalY = image.height / base.height;

      var x = ((topLeft.dx - base.left) * pxPerLogicalX).round();
      var y = ((topLeft.dy - base.top) * pxPerLogicalY).round();
      var w = ((bottomRight.dx - topLeft.dx) * pxPerLogicalX).round();
      var h = ((bottomRight.dy - topLeft.dy) * pxPerLogicalY).round();

      x = x.clamp(0, image.width - 1);
      y = y.clamp(0, image.height - 1);
      w = w.clamp(1, image.width - x);
      h = h.clamp(1, image.height - y);

      final cropped = img.copyCrop(image, x: x, y: y, width: w, height: h);
      final outBytes = Uint8List.fromList(img.encodeJpg(cropped, quality: 90));
      if (!mounted) return;
      Navigator.of(context).pop(outBytes);
    } catch (_) {
      if (mounted) {
        setState(() => _cropping = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final bg = tokens.mediaBackdrop;
    final fg = tokens.mediaForeground;
    final muted = tokens.mediaForegroundMuted;

    return ColoredBox(
      color: bg,
      child: SafeArea(
        child: Column(
          children: <Widget>[
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: tokens.spaceSm,
                vertical: tokens.spaceSm,
              ),
              child: Row(
                children: <Widget>[
                  DesignIconButton(
                    icon: Icons.close_rounded,
                    tooltip: 'Abbrechen',
                    semanticLabel: 'Abbrechen',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  SizedBox(width: tokens.spaceXs),
                  Expanded(
                    child: DesignText(
                      'Kennzeichen einpassen',
                      style: DesignTextStyle.subtitle,
                      color: fg,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  DesignIconButton(
                    icon: Icons.rotate_right_rounded,
                    tooltip: '90° drehen',
                    semanticLabel: 'Bild um 90 Grad drehen',
                    onPressed: _busy || _cropping ? null : _rotate90,
                  ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
              child: DesignText(
                'Schiebe und zoome das Bild so, dass das Ortskürzel klar im '
                'Rahmen sitzt.',
                style: DesignTextStyle.label,
                color: muted,
                textAlign: TextAlign.center,
              ),
            ),
            SizedBox(height: tokens.spaceSm),
            Expanded(
              child: _busy || _displayBytes == null || _decoded == null
                  ? Center(child: DesignSpinner(color: fg))
                  : LayoutBuilder(
                      builder: (ctx, constraints) {
                        final size = Size(
                          constraints.maxWidth,
                          constraints.maxHeight,
                        );
                        _viewportSize = size;
                        _cropRect = _computeCropRect(size, _aspect);
                        if (!_initializedTransform) {
                          _initializedTransform = true;
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (mounted) _resetZoom();
                          });
                        }

                        return Stack(
                          fit: StackFit.expand,
                          children: <Widget>[
                            ClipRect(
                              child: InteractiveViewer(
                                transformationController: _transform,
                                minScale: 1.0,
                                maxScale: 6.0,
                                boundaryMargin: EdgeInsets.symmetric(
                                  horizontal: size.width * 0.65,
                                  vertical: size.height * 0.65,
                                ),
                                child: SizedBox(
                                  width: size.width,
                                  height: size.height,
                                  child: Image.memory(
                                    _displayBytes!,
                                    fit: BoxFit.contain,
                                    gaplessPlayback: true,
                                  ),
                                ),
                              ),
                            ),
                            IgnorePointer(
                              child: CustomPaint(
                                size: size,
                                painter: _CropFrameOverlayPainter(
                                  cropRect: _cropRect,
                                  scrimColor: tokens.mediaScrim,
                                  borderColor: fg,
                                  accentColor: tokens.primary,
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                tokens.spaceLg,
                tokens.spaceMd,
                tokens.spaceLg,
                tokens.spaceLg,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: DesignTabBar(
                          size: DesignTabBarSize.compact,
                          index: PlateCropAspect.values.indexOf(_aspect),
                          onChanged: (idx) {
                            setState(() {
                              _aspect = PlateCropAspect.values[idx];
                              _cropRect = _computeCropRect(
                                _viewportSize,
                                _aspect,
                              );
                            });
                            _resetZoom();
                          },
                          items: <DesignTabBarItem>[
                            for (final a in PlateCropAspect.values)
                              DesignTabBarItem(label: a.label),
                          ],
                        ),
                      ),
                      SizedBox(width: tokens.spaceSm),
                      DesignIconButton(
                        icon: Icons.remove_rounded,
                        tinted: true,
                        tooltip: 'Herauszoomen',
                        semanticLabel: 'Herauszoomen',
                        onPressed: _busy ? null : () => _nudgeZoom(0.8),
                      ),
                      SizedBox(width: tokens.spaceXs),
                      DesignIconButton(
                        icon: Icons.add_rounded,
                        tinted: true,
                        tooltip: 'Hineinzoomen',
                        semanticLabel: 'Hineinzoomen',
                        onPressed: _busy ? null : () => _nudgeZoom(1.25),
                      ),
                    ],
                  ),
                  SizedBox(height: tokens.spaceMd),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: DesignButton(
                          label: 'Abbrechen',
                          variant: DesignButtonVariant.outlined,
                          fullWidth: true,
                          onPressed: _cropping
                              ? null
                              : () => Navigator.of(context).pop(),
                        ),
                      ),
                      SizedBox(width: tokens.spaceSm),
                      Expanded(
                        flex: 2,
                        child: DesignButton(
                          label: 'Übernehmen',
                          icon: Icons.check_rounded,
                          loading: _cropping,
                          fullWidth: true,
                          onPressed: _busy || _cropping ? null : _confirmCrop,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CropFrameOverlayPainter extends CustomPainter {
  const _CropFrameOverlayPainter({
    required this.cropRect,
    required this.scrimColor,
    required this.borderColor,
    required this.accentColor,
  });

  final Rect cropRect;
  final Color scrimColor;
  final Color borderColor;
  final Color accentColor;

  @override
  void paint(Canvas canvas, Size size) {
    final full = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(cropRect, const Radius.circular(12));
    final scrimPath = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(full)
      ..addRRect(rrect);

    canvas.drawPath(
      scrimPath,
      Paint()..color = scrimColor.withValues(alpha: 0.72),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = borderColor.withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );

    // Dezente Eck-Markierungen für klares Einpassen ohne Zieh-Griffe.
    const len = 20.0;
    final accent = Paint()
      ..color = accentColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round;

    final l = cropRect.left;
    final r = cropRect.right;
    final t = cropRect.top;
    final b = cropRect.bottom;

    canvas.drawLine(Offset(l, t + len), Offset(l, t + 4), accent);
    canvas.drawLine(Offset(l + 4, t), Offset(l + len, t), accent);
    canvas.drawLine(Offset(r, t + len), Offset(r, t + 4), accent);
    canvas.drawLine(Offset(r - 4, t), Offset(r - len, t), accent);
    canvas.drawLine(Offset(l, b - len), Offset(l, b - 4), accent);
    canvas.drawLine(Offset(l + 4, b), Offset(l + len, b), accent);
    canvas.drawLine(Offset(r, b - len), Offset(r, b - 4), accent);
    canvas.drawLine(Offset(r - 4, b), Offset(r - len, b), accent);
  }

  @override
  bool shouldRepaint(covariant _CropFrameOverlayPainter oldDelegate) =>
      oldDelegate.cropRect != cropRect ||
      oldDelegate.scrimColor != scrimColor ||
      oldDelegate.borderColor != borderColor ||
      oldDelegate.accentColor != accentColor;
}
