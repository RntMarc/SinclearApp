import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:image/image.dart' as img;

import '../models/stories_models.dart';
import '../models/story_editor_models.dart';
import 'story_image_filters.dart';

/// Gemessene Geometrie einer [StoryLayer] auf einer konkreten Bühnengröße.
class StoryLayerMeasurement {
  /// Mittelpunkt in Bühnen-Pixeln.
  final Offset center;

  /// Ungedrehte Ausdehnung in Bühnen-Pixeln.
  final Size size;

  /// Drehwinkel im Bogenmaß.
  final double rotation;

  const StoryLayerMeasurement({
    required this.center,
    required this.size,
    required this.rotation,
  });

  /// Normalisierte Hitbox (`0..1`) relativ zur Bühnengröße.
  StoryOverlayInput toOverlayInput({
    required StoryOverlayType type,
    required String targetId,
    required Size stageSize,
  }) {
    final safeW = stageSize.width <= 0 ? 1.0 : stageSize.width;
    final safeH = stageSize.height <= 0 ? 1.0 : stageSize.height;
    return StoryOverlayInput(
      type: type,
      targetId: targetId,
      x: (center.dx / safeW).clamp(0.0, 1.0),
      y: (center.dy / safeH).clamp(0.0, 1.0),
      width: (size.width / safeW).clamp(0.01, 1.0),
      height: (size.height / safeH).clamp(0.01, 1.0),
      rotation: rotation,
    );
  }
}

/// Vorab berechnete Offscreen-Kopien für flüssiges Verpixeln und Weichzeichnen.
class StoryCensorImages {
  final ui.Image pixelated;
  final ui.Image blurred;

  const StoryCensorImages({required this.pixelated, required this.blurred});

  void dispose() {
    pixelated.dispose();
    blurred.dispose();
  }

  /// Erzeugt Mosaik- und Blur-Puffer aus [baseImage] per GPU-`PictureRecorder`.
  static Future<StoryCensorImages> create(ui.Image baseImage) async {
    final srcRect = Rect.fromLTWH(
      0,
      0,
      baseImage.width.toDouble(),
      baseImage.height.toDouble(),
    );

    // 1. Mosaik-Puffer: stark herunterrechnen (ca. 32 Blöcke auf kürzerer Seite).
    final shortSide = math.min(baseImage.width, baseImage.height);
    final mosaicScale = (32.0 / math.max(1, shortSide)).clamp(0.015, 0.25);
    final mosaicW = math.max(12, (baseImage.width * mosaicScale).round());
    final mosaicH = math.max(12, (baseImage.height * mosaicScale).round());
    final pixelRecorder = ui.PictureRecorder();
    final pixelCanvas = Canvas(pixelRecorder);
    pixelCanvas.drawImageRect(
      baseImage,
      srcRect,
      Rect.fromLTWH(0, 0, mosaicW.toDouble(), mosaicH.toDouble()),
      Paint()..filterQuality = FilterQuality.low,
    );
    final pixelated = await pixelRecorder.endRecording().toImage(
      mosaicW,
      mosaicH,
    );

    // 2. Blur-Puffer: bei Viertel-Auflösung mit kräftigem Gaussian-Blur.
    final blurScale = (240.0 / math.max(1, shortSide)).clamp(0.12, 0.5);
    final blurW = math.max(24, (baseImage.width * blurScale).round());
    final blurH = math.max(24, (baseImage.height * blurScale).round());
    final blurDst = Rect.fromLTWH(0, 0, blurW.toDouble(), blurH.toDouble());
    final blurRecorder = ui.PictureRecorder();
    final blurCanvas = Canvas(blurRecorder);
    // Rand-Clamp simulieren: leicht vergrößert vorzeichnen, damit keine
    // transparenten Ränder in den Blur bluten.
    blurCanvas.saveLayer(
      blurDst,
      Paint()
        ..imageFilter = ui.ImageFilter.blur(
          sigmaX: 10.0,
          sigmaY: 10.0,
          tileMode: TileMode.clamp,
        ),
    );
    blurCanvas.drawImageRect(
      baseImage,
      srcRect,
      blurDst,
      Paint()..filterQuality = FilterQuality.medium,
    );
    blurCanvas.restore();
    final blurred = await blurRecorder.endRecording().toImage(blurW, blurH);

    return StoryCensorImages(pixelated: pixelated, blurred: blurred);
  }
}

/// Dreht ein Bild verlustarm um 90° im oder gegen den Uhrzeigersinn.
Uint8List? rotateImageBytes90(Uint8List bytes, {required bool clockwise}) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return null;
  final rotated = img.copyRotate(decoded, angle: clockwise ? 90 : 270);
  return Uint8List.fromList(img.encodeJpg(rotated, quality: 92));
}

/// Dekodiert rohe Bildbytes in ein [ui.Image].
Future<ui.Image> decodeUiImage(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  final frame = await codec.getNextFrame();
  return frame.image;
}

/// Berechnet die exakte Geometrie einer [StoryLayer] auf [stageSize].
///
/// Wird sowohl vom [StoryCanvasPainter] als auch vom Hit-Testing und Export
/// verwendet, damit Darstellung, Auswahlrahmen und API-Hitboxen pixelgenau
/// übereinstimmen.
StoryLayerMeasurement measureStoryLayer(StoryLayer layer, Size stageSize) {
  final shortSide = math.max(1.0, stageSize.shortestSide);
  final unit = shortSide / kStoryReferenceShortSide;
  final center = Offset(layer.x * stageSize.width, layer.y * stageSize.height);

  return switch (layer) {
    StoryTextLayer() => _measureTextLayer(layer, stageSize, unit, center),
    StoryImageStickerLayer() => _measureImageSticker(layer, unit, center),
    StoryEmojiLayer() => _measureEmojiLayer(layer, unit, center),
    StorySpecialStickerLayer() => _measureSpecialSticker(layer, unit, center),
    StoryInteractiveLayer() => _measureInteractiveLayer(layer, unit, center),
  };
}

/// Prüft von oben nach unten, welche [StoryLayer] bei [localPoint] auf
/// [stageSize] getroffen wurde (inkl. Drehwinkel und Mindest-Touchziel 44 px).
StoryLayer? hitTestStoryLayer({
  required List<StoryLayer> layers,
  required Size stageSize,
  required Offset localPoint,
  double minHitDimension = 44.0,
}) {
  for (var i = layers.length - 1; i >= 0; i--) {
    final layer = layers[i];
    final m = measureStoryLayer(layer, stageSize);
    final dx = localPoint.dx - m.center.dx;
    final dy = localPoint.dy - m.center.dy;
    final cosR = math.cos(-m.rotation);
    final sinR = math.sin(-m.rotation);
    final localX = dx * cosR - dy * sinR;
    final localY = dx * sinR + dy * cosR;
    final halfW = math.max(m.size.width, minHitDimension) / 2;
    final halfH = math.max(m.size.height, minHitDimension) / 2;
    if (localX.abs() <= halfW && localY.abs() <= halfH) {
      return layer;
    }
  }
  return null;
}

/// Prüft, ob [normalizedPoint] (`0..1`) innerhalb eines [StoryOverlay] auf
/// einer Bildfläche mit [stageSize] liegt (inkl. Rotation und Mindest-Tapziel).
bool hitTestStoryOverlay({
  required StoryOverlay overlay,
  required Size stageSize,
  required Offset localPoint,
  double minHitDimension = 44.0,
}) {
  final center = Offset(
    overlay.x * stageSize.width,
    overlay.y * stageSize.height,
  );
  final dx = localPoint.dx - center.dx;
  final dy = localPoint.dy - center.dy;
  final cosR = math.cos(-overlay.rotation);
  final sinR = math.sin(-overlay.rotation);
  final localX = dx * cosR - dy * sinR;
  final localY = dx * sinR + dy * cosR;
  final halfW = math.max(overlay.width * stageSize.width, minHitDimension) / 2;
  final halfH =
      math.max(overlay.height * stageSize.height, minHitDimension) / 2;
  return localX.abs() <= halfW && localY.abs() <= halfH;
}

/// Gemeinsamer Canvas-Renderer für Live-Vorschau im Editor und High-Res-Export.
class StoryCanvasPainter extends CustomPainter {
  final ui.Image baseImage;
  final StoryEditState state;
  final Map<String, ui.Image> stickerImages;
  final StoryCensorImages? censorImages;
  final StoryDrawStroke? activeStroke;
  final String? selectedLayerId;
  final bool showCenterGuidesX;
  final bool showCenterGuidesY;
  final Color accentColor;
  final Color selectionColor;

  const StoryCanvasPainter({
    required this.baseImage,
    required this.state,
    this.stickerImages = const {},
    this.censorImages,
    this.activeStroke,
    this.selectedLayerId,
    this.showCenterGuidesX = false,
    this.showCenterGuidesY = false,
    this.accentColor = const Color(0xFF7C3AED),
    this.selectionColor = const Color(0xFFFFFFFF),
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final fullRect = Offset.zero & size;
    final srcRect = Rect.fromLTWH(
      0,
      0,
      baseImage.width.toDouble(),
      baseImage.height.toDouble(),
    );
    final colorFilter = buildStoryColorFilter(
      state.filterId,
      state.filterIntensity,
    );

    canvas.save();
    canvas.clipRect(fullRect);

    // 1. Basisbild mit aktivem Farbfilter
    final basePaint = Paint()..filterQuality = FilterQuality.medium;
    if (colorFilter != null) basePaint.colorFilter = colorFilter;
    canvas.drawImageRect(baseImage, srcRect, fullRect, basePaint);

    // 2. Zeichnungen & Zensur-Striche in exakter Zeichenreihenfolge
    final allStrokes = <StoryDrawStroke>[...state.strokes, ?activeStroke];
    for (final stroke in allStrokes) {
      _paintStroke(canvas, size, fullRect, stroke, colorFilter);
    }

    // 3. Frei platzierte Ebenen (Text, Sticker, Spezial, Interaktiv)
    final unit = math.max(1.0, size.shortestSide) / kStoryReferenceShortSide;
    for (final layer in state.layers) {
      _paintLayer(canvas, size, unit, layer);
    }

    // 4. Optionale Editor-Hilfslinien & Selektionsrahmen (nicht beim Export)
    if (selectedLayerId != null) {
      for (final layer in state.layers) {
        if (layer.id == selectedLayerId) {
          _paintSelectionOutline(canvas, size, unit, layer);
          break;
        }
      }
    }
    if (showCenterGuidesX || showCenterGuidesY) {
      _paintGuides(canvas, size);
    }

    canvas.restore();
  }

  void _paintStroke(
    Canvas canvas,
    Size size,
    Rect fullRect,
    StoryDrawStroke stroke,
    ColorFilter? colorFilter,
  ) {
    if (stroke.points.isEmpty) return;
    final strokeWidth = math.max(
      2.0,
      stroke.strokeWidthNormalized * size.shortestSide,
    );

    if (stroke.mode.isCensor) {
      final censors = censorImages;
      if (censors == null) return;
      final isPixel = stroke.mode == StoryBrushMode.pixelate;
      final source = isPixel ? censors.pixelated : censors.blurred;
      final srcRect = Rect.fromLTWH(
        0,
        0,
        source.width.toDouble(),
        source.height.toDouble(),
      );

      canvas.saveLayer(fullRect, Paint());
      _drawSmoothPath(
        canvas,
        size,
        stroke.points,
        Paint()
          ..color = const Color(0xFFFFFFFF)
          ..strokeWidth = strokeWidth
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..style = PaintingStyle.stroke,
      );
      final compositePaint = Paint()
        ..blendMode = BlendMode.srcIn
        ..filterQuality = isPixel ? FilterQuality.none : FilterQuality.medium;
      if (colorFilter != null) compositePaint.colorFilter = colorFilter;
      canvas.drawImageRect(source, srcRect, fullRect, compositePaint);
      canvas.restore();
      return;
    }

    final isMarker = stroke.mode == StoryBrushMode.marker;
    final paintColor = isMarker
        ? stroke.color.withValues(alpha: 0.48)
        : stroke.color;

    if (isMarker) {
      // SaveLayer verhindert, dass sich ein einzelner Marker-Strich bei
      // Selbstüberschneidung doppelt abdunkelt.
      canvas.saveLayer(fullRect, Paint());
    }
    _drawSmoothPath(
      canvas,
      size,
      stroke.points,
      Paint()
        ..color = paintColor
        ..strokeWidth = strokeWidth
        ..strokeCap = isMarker ? StrokeCap.square : StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke,
    );
    if (isMarker) {
      canvas.restore();
    }
  }

  void _drawSmoothPath(
    Canvas canvas,
    Size size,
    List<Offset> normalizedPoints,
    Paint paint,
  ) {
    final pts = [
      for (final p in normalizedPoints)
        Offset(p.dx * size.width, p.dy * size.height),
    ];
    if (pts.length == 1) {
      canvas.drawCircle(
        pts.first,
        paint.strokeWidth / 2,
        Paint()
          ..color = paint.color
          ..style = PaintingStyle.fill,
      );
      return;
    }

    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 1; i < pts.length - 1; i++) {
      final mid = Offset(
        (pts[i].dx + pts[i + 1].dx) / 2,
        (pts[i].dy + pts[i + 1].dy) / 2,
      );
      path.quadraticBezierTo(pts[i].dx, pts[i].dy, mid.dx, mid.dy);
    }
    path.lineTo(pts.last.dx, pts.last.dy);
    canvas.drawPath(path, paint);
  }

  void _paintLayer(
    Canvas canvas,
    Size stageSize,
    double unit,
    StoryLayer layer,
  ) {
    switch (layer) {
      case StoryTextLayer():
        _paintTextLayer(canvas, stageSize, unit, layer);
      case StoryImageStickerLayer():
        _paintImageSticker(canvas, stageSize, unit, layer);
      case StoryEmojiLayer():
        _paintEmojiLayer(canvas, stageSize, unit, layer);
      case StorySpecialStickerLayer():
        _paintSpecialSticker(canvas, stageSize, unit, layer);
      case StoryInteractiveLayer():
        _paintInteractiveLayer(canvas, stageSize, unit, layer);
    }
  }

  void _paintTextLayer(
    Canvas canvas,
    Size stageSize,
    double unit,
    StoryTextLayer layer,
  ) {
    final layout = _buildTextLayout(layer, stageSize, unit);
    final center = Offset(
      layer.isFullWidthBar ? stageSize.width / 2 : layer.x * stageSize.width,
      layer.y * stageSize.height,
    );

    canvas.save();
    canvas.translate(center.dx, center.dy);
    if (!layer.isFullWidthBar && layer.rotation != 0) {
      canvas.rotate(layer.rotation);
    }

    final boxRect = Rect.fromCenter(
      center: Offset.zero,
      width: layout.boxSize.width,
      height: layout.boxSize.height,
    );

    switch (layer.styleMode) {
      case StoryTextStyleMode.shadow:
        break;
      case StoryTextStyleMode.translucent:
        final bg = _isLightColor(layer.color)
            ? const Color(0xAA101218)
            : const Color(0xCCFFFFFF);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            boxRect,
            Radius.circular(14.0 * unit * layer.scale),
          ),
          Paint()..color = bg,
        );
      case StoryTextStyleMode.solid:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            boxRect,
            Radius.circular(14.0 * unit * layer.scale),
          ),
          Paint()..color = layer.color,
        );
      case StoryTextStyleMode.snapchatBar:
        canvas.drawRect(boxRect, Paint()..color = const Color(0xA60B0D12));
    }

    final textOffset = Offset(
      _alignedTextDx(
        align: layer.align,
        boxWidth: layout.boxSize.width,
        textWidth: layout.painter.width,
        padX: layout.padX,
      ),
      -layout.painter.height / 2,
    );
    layout.painter.paint(canvas, textOffset);
    canvas.restore();
  }

  void _paintImageSticker(
    Canvas canvas,
    Size stageSize,
    double unit,
    StoryImageStickerLayer layer,
  ) {
    final m = measureStoryLayer(layer, stageSize);
    final image = stickerImages[layer.stickerId];
    canvas.save();
    canvas.translate(m.center.dx, m.center.dy);
    if (m.rotation != 0) canvas.rotate(m.rotation);
    final dst = Rect.fromCenter(
      center: Offset.zero,
      width: m.size.width,
      height: m.size.height,
    );
    if (image != null) {
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        dst,
        Paint()..filterQuality = FilterQuality.medium,
      );
    } else {
      canvas.drawRRect(
        RRect.fromRectAndRadius(dst, Radius.circular(12 * unit)),
        Paint()..color = const Color(0x44FFFFFF),
      );
    }
    canvas.restore();
  }

  void _paintEmojiLayer(
    Canvas canvas,
    Size stageSize,
    double unit,
    StoryEmojiLayer layer,
  ) {
    final tp = _buildEmojiPainter(layer, unit);
    final center = Offset(
      layer.x * stageSize.width,
      layer.y * stageSize.height,
    );
    canvas.save();
    canvas.translate(center.dx, center.dy);
    if (layer.rotation != 0) canvas.rotate(layer.rotation);
    tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
    canvas.restore();
  }

  void _paintSpecialSticker(
    Canvas canvas,
    Size stageSize,
    double unit,
    StorySpecialStickerLayer layer,
  ) {
    final layout = _buildCardLayout(
      iconText: layer.iconEmoji,
      title: layer.primaryText,
      subtitle: layer.secondaryText,
      badge: null,
      variant: layer.variant,
      scale: layer.scale,
      unit: unit,
      accentColor: accentColor,
      minimalThirdVariant: true,
    );
    _drawPillCard(
      canvas,
      center: Offset(layer.x * stageSize.width, layer.y * stageSize.height),
      rotation: layer.rotation,
      layout: layout,
    );
  }

  void _paintInteractiveLayer(
    Canvas canvas,
    Size stageSize,
    double unit,
    StoryInteractiveLayer layer,
  ) {
    final displayTitle = layer.isMention
        ? (layer.title.startsWith('@') ? layer.title : '@${layer.title}')
        : layer.title;
    final layout = _buildCardLayout(
      iconText: layer.isMention ? null : layer.iconEmoji,
      title: displayTitle,
      subtitle: layer.isMention ? null : layer.subtitle,
      badge: layer.isMention ? null : layer.badgeText,
      variant: layer.variant,
      scale: layer.scale,
      unit: unit,
      accentColor: accentColor,
      minimalThirdVariant: false,
    );
    _drawPillCard(
      canvas,
      center: Offset(layer.x * stageSize.width, layer.y * stageSize.height),
      rotation: layer.rotation,
      layout: layout,
    );
  }

  void _drawPillCard(
    Canvas canvas, {
    required Offset center,
    required double rotation,
    required _CardLayout layout,
  }) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    if (rotation != 0) canvas.rotate(rotation);

    final rect = Rect.fromCenter(
      center: Offset.zero,
      width: layout.size.width,
      height: layout.size.height,
    );
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(layout.radius));

    if (layout.drawBackdrop) {
      // Dezenter Schlagschatten für gute Lesbarkeit auf jedem Foto
      canvas.drawRRect(
        rrect.shift(Offset(0, layout.shadowOffsetY)),
        Paint()
          ..color = const Color(0x40000000)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, layout.shadowBlur),
      );
      canvas.drawRRect(rrect, Paint()..color = layout.backgroundColor);
      canvas.drawRRect(
        rrect,
        Paint()
          ..color = layout.borderColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = layout.borderWidth,
      );
    }

    var cursorX = -layout.size.width / 2 + layout.padX;
    if (layout.iconPainter != null) {
      final ip = layout.iconPainter!;
      ip.paint(canvas, Offset(cursorX, -ip.height / 2));
      cursorX += ip.width + layout.gap;
    }

    final textBlockHeight =
        layout.titlePainter.height +
        (layout.subtitlePainter != null
            ? layout.lineGap + layout.subtitlePainter!.height
            : 0.0);
    var textY = -textBlockHeight / 2;
    layout.titlePainter.paint(canvas, Offset(cursorX, textY));
    if (layout.subtitlePainter != null) {
      textY += layout.titlePainter.height + layout.lineGap;
      layout.subtitlePainter!.paint(canvas, Offset(cursorX, textY));
    }

    if (layout.badgePainter != null) {
      final bp = layout.badgePainter!;
      final badgeX = layout.size.width / 2 - layout.padX - bp.width;
      bp.paint(canvas, Offset(badgeX, -bp.height / 2));
    }

    canvas.restore();
  }

  void _paintSelectionOutline(
    Canvas canvas,
    Size stageSize,
    double unit,
    StoryLayer layer,
  ) {
    final m = measureStoryLayer(layer, stageSize);
    canvas.save();
    canvas.translate(m.center.dx, m.center.dy);
    if (m.rotation != 0) canvas.rotate(m.rotation);
    final pad = 4.0 * unit;
    final rect = Rect.fromCenter(
      center: Offset.zero,
      width: m.size.width + pad * 2,
      height: m.size.height + pad * 2,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(12.0 * unit)),
      Paint()
        ..color = selectionColor.withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.5, 1.5 * unit),
    );
    canvas.restore();
  }

  void _paintGuides(Canvas canvas, Size size) {
    final guidePaint = Paint()
      ..color = selectionColor.withValues(alpha: 0.55)
      ..strokeWidth = 1.0;
    if (showCenterGuidesX) {
      canvas.drawLine(
        Offset(size.width / 2, 0),
        Offset(size.width / 2, size.height),
        guidePaint,
      );
    }
    if (showCenterGuidesY) {
      canvas.drawLine(
        Offset(0, size.height / 2),
        Offset(size.width, size.height / 2),
        guidePaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant StoryCanvasPainter oldDelegate) {
    return oldDelegate.baseImage != baseImage ||
        oldDelegate.state != state ||
        oldDelegate.activeStroke != activeStroke ||
        oldDelegate.selectedLayerId != selectedLayerId ||
        oldDelegate.censorImages != censorImages ||
        oldDelegate.stickerImages != stickerImages ||
        oldDelegate.showCenterGuidesX != showCenterGuidesX ||
        oldDelegate.showCenterGuidesY != showCenterGuidesY;
  }
}

/// Exportiert ein [StoryEditDocument] in ein einzelnes hochauflösendes PNG-Bild
/// plus normalisierte [StoryOverlayInput]-Liste für `POST /stories`.
class StoryCanvasExporter {
  StoryCanvasExporter._();

  static Future<StoryExportResult> export({
    required Uint8List baseBytes,
    required StoryEditState state,
    int maxDimension = 2000,
    Color accentColor = const Color(0xFF7C3AED),
  }) async {
    final baseUi = await decodeUiImage(baseBytes);
    try {
      final srcW = baseUi.width;
      final srcH = baseUi.height;
      double outW = srcW.toDouble();
      double outH = srcH.toDouble();
      if (srcW > maxDimension || srcH > maxDimension) {
        if (srcW >= srcH) {
          outW = maxDimension.toDouble();
          outH = (srcH * maxDimension / srcW).roundToDouble();
        } else {
          outH = maxDimension.toDouble();
          outW = (srcW * maxDimension / srcH).roundToDouble();
        }
      }
      final targetW = math.max(1, outW.round());
      final targetH = math.max(1, outH.round());
      final exportSize = Size(targetW.toDouble(), targetH.toDouble());

      final stickerImages = <String, ui.Image>{};
      StoryCensorImages? censors;

      try {
        for (final layer in state.layers) {
          if (layer is StoryImageStickerLayer &&
              !stickerImages.containsKey(layer.stickerId)) {
            stickerImages[layer.stickerId] = await decodeUiImage(layer.bytes);
          }
        }

        if (state.hasCensorStrokes) {
          censors = await StoryCensorImages.create(baseUi);
        }

        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        final painter = StoryCanvasPainter(
          baseImage: baseUi,
          state: state,
          stickerImages: stickerImages,
          censorImages: censors,
          accentColor: accentColor,
        );
        painter.paint(canvas, exportSize);

        final rendered = await recorder.endRecording().toImage(
          targetW,
          targetH,
        );
        try {
          final byteData = await rendered.toByteData(
            format: ui.ImageByteFormat.png,
          );
          if (byteData == null) {
            throw StateError('Story export failed to encode PNG bytes.');
          }
          final pngBytes = byteData.buffer.asUint8List();

          final overlays = <StoryOverlayInput>[];
          for (final layer in state.layers) {
            if (layer is StoryInteractiveLayer) {
              final m = measureStoryLayer(layer, exportSize);
              overlays.add(
                m.toOverlayInput(
                  type: layer.overlayType,
                  targetId: layer.targetId,
                  stageSize: exportSize,
                ),
              );
            }
          }

          return StoryExportResult(imageBytes: pngBytes, overlays: overlays);
        } finally {
          rendered.dispose();
        }
      } finally {
        censors?.dispose();
        for (final img in stickerImages.values) {
          img.dispose();
        }
      }
    } finally {
      baseUi.dispose();
    }
  }
}

// =============================================================================
// Internal measurement & layout helpers
// =============================================================================

bool _isLightColor(Color c) => c.computeLuminance() > 0.45;

Color _contrastOn(Color bg) =>
    _isLightColor(bg) ? const Color(0xFF101218) : const Color(0xFFFFFFFF);

class _TextLayout {
  final TextPainter painter;
  final Size boxSize;
  final double padX;

  const _TextLayout({
    required this.painter,
    required this.boxSize,
    required this.padX,
  });
}

_TextLayout _buildTextLayout(
  StoryTextLayer layer,
  Size stageSize,
  double unit,
) {
  final s = unit * layer.scale;
  final isBar = layer.isFullWidthBar;
  final fontSize = (isBar ? 17.0 : 22.0) * s;
  final padX = (isBar ? 18.0 : 14.0) * s;
  final padY = (isBar ? 10.0 : 8.0) * s;
  final maxTextWidth = isBar
      ? math.max(40.0, stageSize.width - padX * 2)
      : math.max(40.0, stageSize.width * 0.84 - padX * 2);

  final fgColor = switch (layer.styleMode) {
    StoryTextStyleMode.solid => _contrastOn(layer.color),
    StoryTextStyleMode.snapchatBar => layer.color,
    StoryTextStyleMode.shadow || StoryTextStyleMode.translucent => layer.color,
  };

  final shadows = layer.styleMode == StoryTextStyleMode.shadow
      ? [
          Shadow(
            color: const Color(0xCC000000),
            offset: Offset(0, 1.8 * s),
            blurRadius: 6.0 * s,
          ),
        ]
      : null;

  final tp = TextPainter(
    text: TextSpan(
      text: layer.text.isEmpty ? ' ' : layer.text,
      style: TextStyle(
        fontFamily: 'Chivo',
        fontVariations: [FontVariation('wght', isBar ? 600 : 700)],
        fontWeight: isBar ? FontWeight.w600 : FontWeight.w700,
        fontSize: fontSize,
        height: 1.25,
        color: fgColor,
        shadows: shadows,
      ),
    ),
    textAlign: layer.align,
    textDirection: TextDirection.ltr,
  )..layout(maxWidth: maxTextWidth);

  final boxW = isBar ? stageSize.width : (tp.width + padX * 2);
  final boxH = tp.height + padY * 2;
  return _TextLayout(painter: tp, boxSize: Size(boxW, boxH), padX: padX);
}

double _alignedTextDx({
  required TextAlign align,
  required double boxWidth,
  required double textWidth,
  required double padX,
}) {
  return switch (align) {
    TextAlign.left || TextAlign.start => -boxWidth / 2 + padX,
    TextAlign.right || TextAlign.end => boxWidth / 2 - padX - textWidth,
    _ => -textWidth / 2,
  };
}

StoryLayerMeasurement _measureTextLayer(
  StoryTextLayer layer,
  Size stageSize,
  double unit,
  Offset center,
) {
  final layout = _buildTextLayout(layer, stageSize, unit);
  return StoryLayerMeasurement(
    center: layer.isFullWidthBar
        ? Offset(stageSize.width / 2, center.dy)
        : center,
    size: layout.boxSize,
    rotation: layer.isFullWidthBar ? 0.0 : layer.rotation,
  );
}

StoryLayerMeasurement _measureImageSticker(
  StoryImageStickerLayer layer,
  double unit,
  Offset center,
) {
  final baseSide = 112.0 * unit * layer.scale;
  final ar = layer.aspectRatio <= 0 ? 1.0 : layer.aspectRatio;
  final size = ar >= 1.0
      ? Size(baseSide, baseSide / ar)
      : Size(baseSide * ar, baseSide);
  return StoryLayerMeasurement(
    center: center,
    size: size,
    rotation: layer.rotation,
  );
}

TextPainter _buildEmojiPainter(StoryEmojiLayer layer, double unit) {
  final fontSize = 60.0 * unit * layer.scale;
  return TextPainter(
    text: TextSpan(
      text: layer.emoji,
      style: TextStyle(fontSize: fontSize, height: 1.05),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
}

StoryLayerMeasurement _measureEmojiLayer(
  StoryEmojiLayer layer,
  double unit,
  Offset center,
) {
  final tp = _buildEmojiPainter(layer, unit);
  return StoryLayerMeasurement(
    center: center,
    size: Size(tp.width, tp.height),
    rotation: layer.rotation,
  );
}

class _CardLayout {
  final Size size;
  final double radius;
  final double padX;
  final double gap;
  final double lineGap;
  final bool drawBackdrop;
  final Color backgroundColor;
  final Color borderColor;
  final double borderWidth;
  final double shadowBlur;
  final double shadowOffsetY;
  final TextPainter? iconPainter;
  final TextPainter titlePainter;
  final TextPainter? subtitlePainter;
  final TextPainter? badgePainter;

  const _CardLayout({
    required this.size,
    required this.radius,
    required this.padX,
    required this.gap,
    required this.lineGap,
    required this.drawBackdrop,
    required this.backgroundColor,
    required this.borderColor,
    required this.borderWidth,
    required this.shadowBlur,
    required this.shadowOffsetY,
    required this.iconPainter,
    required this.titlePainter,
    required this.subtitlePainter,
    required this.badgePainter,
  });
}

_CardLayout _buildCardLayout({
  required String? iconText,
  required String title,
  required String? subtitle,
  required String? badge,
  required int variant,
  required double scale,
  required double unit,
  required Color accentColor,
  required bool minimalThirdVariant,
}) {
  final s = unit * scale;
  final drawBackdrop = !(minimalThirdVariant && variant == 2);

  final (Color bg, Color fg, Color subFg, Color border) = switch (variant) {
    1 => (
      const Color(0xF2FFFFFF),
      const Color(0xFF101218),
      const Color(0xFF4A5060),
      const Color(0x33000000),
    ),
    2 when !minimalThirdVariant => (
      accentColor,
      _contrastOn(accentColor),
      _contrastOn(accentColor).withValues(alpha: 0.82),
      _contrastOn(accentColor).withValues(alpha: 0.25),
    ),
    _ => (
      const Color(0xD912141C),
      const Color(0xFFFFFFFF),
      const Color(0xCCFFFFFF),
      const Color(0x38FFFFFF),
    ),
  };

  final shadows = !drawBackdrop
      ? [
          Shadow(
            color: const Color(0xCC000000),
            offset: Offset(0, 1.8 * s),
            blurRadius: 6.0 * s,
          ),
        ]
      : null;

  TextPainter? iconTp;
  if (iconText != null && iconText.isNotEmpty) {
    iconTp = TextPainter(
      text: TextSpan(
        text: iconText,
        style: TextStyle(
          fontSize: (subtitle != null ? 20.0 : 17.0) * s,
          height: 1.1,
          shadows: shadows,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
  }

  final maxTextW = 190.0 * s;
  final titleTp = TextPainter(
    text: TextSpan(
      text: title,
      style: TextStyle(
        fontFamily: 'Chivo',
        fontVariations: const [FontVariation('wght', 700)],
        fontWeight: FontWeight.w700,
        fontSize: (minimalThirdVariant && variant == 2 ? 24.0 : 15.0) * s,
        height: 1.2,
        color: fg,
        shadows: shadows,
      ),
    ),
    maxLines: 2,
    ellipsis: '…',
    textDirection: TextDirection.ltr,
  )..layout(maxWidth: maxTextW);

  TextPainter? subTp;
  final cleanSub = subtitle?.trim();
  if (cleanSub != null && cleanSub.isNotEmpty) {
    subTp = TextPainter(
      text: TextSpan(
        text: cleanSub,
        style: TextStyle(
          fontFamily: 'Chivo',
          fontVariations: const [FontVariation('wght', 600)],
          fontWeight: FontWeight.w600,
          fontSize: 11.5 * s,
          height: 1.2,
          color: subFg,
          shadows: shadows,
        ),
      ),
      maxLines: 1,
      ellipsis: '…',
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: maxTextW);
  }

  TextPainter? badgeTp;
  if (badge != null && badge.isNotEmpty) {
    badgeTp = TextPainter(
      text: TextSpan(
        text: badge,
        style: TextStyle(
          fontFamily: 'Chivo',
          fontVariations: const [FontVariation('wght', 700)],
          fontWeight: FontWeight.w700,
          fontSize: 11.5 * s,
          height: 1.1,
          color: variant == 1 ? accentColor : subFg,
        ),
      ),
      maxLines: 1,
      textDirection: TextDirection.ltr,
    )..layout();
  }

  final padX = 13.0 * s;
  final padY = (subTp != null ? 9.5 : 8.0) * s;
  final gap = 8.0 * s;
  final lineGap = 2.0 * s;

  final textColW = math.max(titleTp.width, subTp?.width ?? 0.0);
  final textColH =
      titleTp.height + (subTp != null ? lineGap + subTp.height : 0.0);
  final contentH = math.max(
    textColH,
    math.max(iconTp?.height ?? 0.0, badgeTp?.height ?? 0.0),
  );
  var contentW = textColW;
  if (iconTp != null) contentW += iconTp.width + gap;
  if (badgeTp != null) contentW += gap + badgeTp.width;

  final totalSize = Size(contentW + padX * 2, contentH + padY * 2);
  final radius = subTp != null ? 16.0 * s : totalSize.height / 2;

  return _CardLayout(
    size: totalSize,
    radius: radius,
    padX: padX,
    gap: gap,
    lineGap: lineGap,
    drawBackdrop: drawBackdrop,
    backgroundColor: bg,
    borderColor: border,
    borderWidth: math.max(1.0, 1.0 * s),
    shadowBlur: 6.0 * s,
    shadowOffsetY: 2.5 * s,
    iconPainter: iconTp,
    titlePainter: titleTp,
    subtitlePainter: subTp,
    badgePainter: badgeTp,
  );
}

StoryLayerMeasurement _measureSpecialSticker(
  StorySpecialStickerLayer layer,
  double unit,
  Offset center,
) {
  final layout = _buildCardLayout(
    iconText: layer.iconEmoji,
    title: layer.primaryText,
    subtitle: layer.secondaryText,
    badge: null,
    variant: layer.variant,
    scale: layer.scale,
    unit: unit,
    accentColor: const Color(0xFF7C3AED),
    minimalThirdVariant: true,
  );
  return StoryLayerMeasurement(
    center: center,
    size: layout.size,
    rotation: layer.rotation,
  );
}

StoryLayerMeasurement _measureInteractiveLayer(
  StoryInteractiveLayer layer,
  double unit,
  Offset center,
) {
  final displayTitle = layer.isMention
      ? (layer.title.startsWith('@') ? layer.title : '@${layer.title}')
      : layer.title;
  final layout = _buildCardLayout(
    iconText: layer.isMention ? null : layer.iconEmoji,
    title: displayTitle,
    subtitle: layer.isMention ? null : layer.subtitle,
    badge: layer.isMention ? null : layer.badgeText,
    variant: layer.variant,
    scale: layer.scale,
    unit: unit,
    accentColor: const Color(0xFF7C3AED),
    minimalThirdVariant: false,
  );
  return StoryLayerMeasurement(
    center: center,
    size: layout.size,
    rotation: layer.rotation,
  );
}
