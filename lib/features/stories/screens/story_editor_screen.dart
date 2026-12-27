import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/image/cropper_loader.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_dialog.dart';
import '../../../design/widgets/composite/design_tab_bar.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_slider.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../../../design/widgets/primitives/press_scale.dart';
import '../models/story_editor_models.dart';
import '../services/story_canvas_exporter.dart';
import '../services/story_image_filters.dart';
import '../services/temp_crop_source.dart';
import '../widgets/story_sticker_sheet.dart';
import '../widgets/story_text_editor_sheet.dart';

bool get _cropSupported =>
    kIsWeb ||
    defaultTargetPlatform == TargetPlatform.android ||
    defaultTargetPlatform == TargetPlatform.iOS;

enum _EditorToolMode { idle, draw, filter, transform }

/// Vollbild-Story-Editor für optionale Bildbearbeitung vor dem Veröffentlichen:
/// Textboxen & Snapchat-Balken, Chat-/Emoji-/Snapshot-/Interaktive Sticker,
/// Freihand-Zeichnen & Unkenntlichmachung (Pixel/Blur), Farbfilter sowie
/// Zuschnitt & 90°-Drehen.
class StoryEditorScreen extends StatefulWidget {
  const StoryEditorScreen({required this.initialDocument, super.key});

  final StoryEditDocument initialDocument;

  @override
  State<StoryEditorScreen> createState() => _StoryEditorScreenState();
}

class _StoryEditorScreenState extends State<StoryEditorScreen> {
  late Uint8List _baseBytes;
  late String _baseSourcePath;
  late bool _baseModified;
  late final StoryEditHistory _history;

  ui.Image? _baseUiImage;
  StoryCensorImages? _censorImages;
  final Map<String, ui.Image> _stickerUiImages = {};

  _EditorToolMode _toolMode = _EditorToolMode.idle;
  String? _selectedLayerId;
  bool _dirtyInSession = false;
  bool _busyTransform = false;

  // Objekt-Gesten (Verschieben / Pinch-Scale / Drehen / Mülleimer)
  StoryLayer? _gestureStartLayer;
  Offset? _gestureStartFocal;
  bool _draggingLayer = false;
  bool _hoveringTrash = false;
  bool _guideSnapX = false;
  bool _guideSnapY = false;

  // Zeichen-Modus
  StoryBrushMode _brushMode = StoryBrushMode.pen;
  Color _brushColor = kStoryQuickColors[2];
  double _brushSizePx = 14.0;
  StoryDrawStroke? _activeStroke;

  // Filter-Modus
  bool _filterSliderCheckpointSaved = false;

  @override
  void initState() {
    super.initState();
    _baseBytes = widget.initialDocument.baseBytes;
    _baseSourcePath = widget.initialDocument.baseSourcePath;
    _baseModified = widget.initialDocument.baseModified;
    _history = StoryEditHistory(widget.initialDocument.state);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    unawaited(_decodeAllAssets(rebuildCensors: _state.hasCensorStrokes));
  }

  @override
  void dispose() {
    _baseUiImage?.dispose();
    _censorImages?.dispose();
    for (final img in _stickerUiImages.values) {
      img.dispose();
    }
    super.dispose();
  }

  StoryEditState get _state => _history.current;

  StoryLayer? get _selectedLayer {
    final id = _selectedLayerId;
    if (id == null) return null;
    for (final layer in _state.layers) {
      if (layer.id == id) return layer;
    }
    return null;
  }

  Future<void> _decodeAllAssets({bool rebuildCensors = false}) async {
    try {
      final decodedBase = await decodeUiImage(_baseBytes);
      StoryCensorImages? censors;
      if (rebuildCensors || _toolMode == _EditorToolMode.draw) {
        censors = await StoryCensorImages.create(decodedBase);
      }
      for (final layer in _state.layers) {
        if (layer is StoryImageStickerLayer &&
            !_stickerUiImages.containsKey(layer.stickerId)) {
          _stickerUiImages[layer.stickerId] = await decodeUiImage(layer.bytes);
        }
      }
      if (!mounted) {
        decodedBase.dispose();
        censors?.dispose();
        return;
      }
      final prevBase = _baseUiImage;
      final prevCensors = _censorImages;
      setState(() {
        _baseUiImage = decodedBase;
        if (censors != null) _censorImages = censors;
      });
      prevBase?.dispose();
      if (censors != null) prevCensors?.dispose();
    } catch (_) {
      if (mounted) {
        showDesignToast(
          context,
          'Bildvorschau konnte nicht initialisiert werden.',
          tone: DesignToastTone.danger,
        );
      }
    }
  }

  Future<void> _ensureCensorBuffers() async {
    if (_censorImages != null || _baseUiImage == null) return;
    final censors = await StoryCensorImages.create(_baseUiImage!);
    if (!mounted) {
      censors.dispose();
      return;
    }
    setState(() => _censorImages = censors);
  }

  void _commitState(StoryEditState next) {
    setState(() {
      _history.push(next);
      _dirtyInSession = true;
    });
  }

  void _handleUndo() {
    if (!_history.canUndo) return;
    setState(() {
      _history.undo();
      if (_selectedLayer == null) _selectedLayerId = null;
    });
  }

  void _handleRedo() {
    if (!_history.canRedo) return;
    setState(() {
      _history.redo();
      if (_selectedLayer == null) _selectedLayerId = null;
    });
  }

  Future<void> _handleCancel() async {
    if (_toolMode != _EditorToolMode.idle) {
      setState(() => _toolMode = _EditorToolMode.idle);
      return;
    }
    if (_dirtyInSession) {
      final discard = await showDesignDialog<bool>(
        context: context,
        title: 'Änderungen verwerfen?',
        message:
            'Deine neuen Bearbeitungen in dieser Sitzung werden nicht übernommen.',
        cancelLabel: 'Weiter bearbeiten',
        confirmLabel: 'Verwerfen',
      );
      if (discard != true || !mounted) return;
    }
    Navigator.of(context).pop();
  }

  void _handleDone() {
    Navigator.of(context).pop(
      StoryEditDocument(
        baseBytes: _baseBytes,
        baseSourcePath: _baseSourcePath,
        baseModified: _baseModified,
        state: _state,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Adding & editing layers
  // ---------------------------------------------------------------------------

  Future<void> _addOrEditText([StoryTextLayer? existing]) async {
    final result = await showStoryTextEditorOverlay(
      context,
      existing: existing,
    );
    if (result == null || !mounted) return;

    if (existing != null) {
      final nextLayers = [
        for (final l in _state.layers)
          if (l.id == existing.id) result else l,
      ];
      _commitState(_state.copyWith(layers: nextLayers));
    } else {
      _commitState(_state.copyWith(layers: [..._state.layers, result]));
    }
    setState(() => _selectedLayerId = result.id);
  }

  Future<void> _openStickerPicker() async {
    final added = await showStoryStickerSheet(context);
    if (added == null || !mounted) return;

    if (added is StoryInteractiveLayer) {
      final interactiveCount = _state.layers
          .whereType<StoryInteractiveLayer>()
          .length;
      if (interactiveCount >= 10) {
        showDesignToast(
          context,
          'Maximal 10 interaktive Sticker pro Story möglich.',
          tone: DesignToastTone.warning,
        );
        return;
      }
    }

    if (added is StoryImageStickerLayer &&
        !_stickerUiImages.containsKey(added.stickerId)) {
      _stickerUiImages[added.stickerId] = await decodeUiImage(added.bytes);
      if (!mounted) return;
    }

    _commitState(_state.copyWith(layers: [..._state.layers, added]));
    setState(() => _selectedLayerId = added.id);
  }

  void _removeLayer(String layerId) {
    final next = _state.layers.where((l) => l.id != layerId).toList();
    _commitState(_state.copyWith(layers: next));
    if (_selectedLayerId == layerId) {
      setState(() => _selectedLayerId = null);
    }
  }

  void _updateSelectedLayerTransform({
    double scaleDeltaFactor = 1.0,
    double rotationDelta = 0.0,
  }) {
    final selected = _selectedLayer;
    if (selected == null) return;
    final updated = selected.copyWithTransform(
      scale: selected.scale * scaleDeltaFactor,
      rotation: selected.canRotate
          ? selected.rotation + rotationDelta
          : selected.rotation,
    );
    final nextLayers = [
      for (final l in _state.layers)
        if (l.id == selected.id) updated else l,
    ];
    _commitState(_state.copyWith(layers: nextLayers));
  }

  void _cycleSelectedStyle(StoryLayer layer) {
    StoryLayer? updated;
    if (layer is StorySpecialStickerLayer) {
      updated = layer.cycleVariant();
    } else if (layer is StoryInteractiveLayer) {
      updated = layer.cycleVariant();
    }
    if (updated == null) return;
    final nextLayers = [
      for (final l in _state.layers)
        if (l.id == layer.id) updated else l,
    ];
    _commitState(_state.copyWith(layers: nextLayers));
  }

  // ---------------------------------------------------------------------------
  // Canvas gestures (idle vs draw)
  // ---------------------------------------------------------------------------

  void _onStageTapUp(TapUpDetails details, Size stageSize) {
    if (_toolMode == _EditorToolMode.draw) return;
    if (_toolMode != _EditorToolMode.idle) {
      setState(() => _toolMode = _EditorToolMode.idle);
    }
    final hit = hitTestStoryLayer(
      layers: _state.layers,
      stageSize: stageSize,
      localPoint: details.localPosition,
    );
    if (hit == null) {
      setState(() => _selectedLayerId = null);
      return;
    }

    if (_selectedLayerId == hit.id) {
      if (hit is StoryTextLayer) {
        unawaited(_addOrEditText(hit));
      } else if (hit is StorySpecialStickerLayer ||
          hit is StoryInteractiveLayer) {
        _cycleSelectedStyle(hit);
      }
      return;
    }

    // Selektieren und nach vorne holen
    final reordered = [
      for (final l in _state.layers)
        if (l.id != hit.id) l,
      hit,
    ];
    setState(() {
      _history.replaceCurrent(_state.copyWith(layers: reordered));
      _selectedLayerId = hit.id;
    });
  }

  void _onStageScaleStart(ScaleStartDetails details, Size stageSize) {
    if (_toolMode == _EditorToolMode.draw) {
      final normPt = Offset(
        (details.localFocalPoint.dx / stageSize.width).clamp(0.0, 1.0),
        (details.localFocalPoint.dy / stageSize.height).clamp(0.0, 1.0),
      );
      setState(() {
        _activeStroke = StoryDrawStroke(
          mode: _brushMode,
          color: _brushColor,
          strokeWidthNormalized: (_brushSizePx / kStoryReferenceShortSide)
              .clamp(0.008, 0.14),
          points: [normPt],
        );
      });
      return;
    }

    if (_toolMode != _EditorToolMode.idle) return;
    var target = hitTestStoryLayer(
      layers: _state.layers,
      stageSize: stageSize,
      localPoint: details.localFocalPoint,
    );
    if (target == null && details.pointerCount >= 2) {
      target = _selectedLayer;
    }
    if (target == null) return;
    final selectedTarget = target;

    _history.checkpoint();
    final reordered = [
      for (final l in _state.layers)
        if (l.id != selectedTarget.id) l,
      selectedTarget,
    ];
    setState(() {
      _history.replaceCurrent(_state.copyWith(layers: reordered));
      _selectedLayerId = selectedTarget.id;
      _gestureStartLayer = selectedTarget;
      _gestureStartFocal = details.localFocalPoint;
      _draggingLayer = true;
      _hoveringTrash = false;
      _dirtyInSession = true;
    });
  }

  void _onStageScaleUpdate(ScaleUpdateDetails details, Size stageSize) {
    if (_toolMode == _EditorToolMode.draw) {
      final stroke = _activeStroke;
      if (stroke == null) return;
      final normPt = Offset(
        (details.localFocalPoint.dx / stageSize.width).clamp(0.0, 1.0),
        (details.localFocalPoint.dy / stageSize.height).clamp(0.0, 1.0),
      );
      setState(() {
        _activeStroke = stroke.copyWith(points: [...stroke.points, normPt]);
      });
      return;
    }

    final startLayer = _gestureStartLayer;
    final startFocal = _gestureStartFocal;
    if (!_draggingLayer || startLayer == null || startFocal == null) return;

    final dxNorm =
        (details.localFocalPoint.dx - startFocal.dx) / stageSize.width;
    final dyNorm =
        (details.localFocalPoint.dy - startFocal.dy) / stageSize.height;
    var nextX = startLayer.isFullWidthBar ? 0.5 : (startLayer.x + dxNorm);
    var nextY = startLayer.y + dyNorm;

    // Sanftes Einrasten in der Bildmitte
    var snapX = false;
    var snapY = false;
    if (!startLayer.isFullWidthBar && (nextX - 0.5).abs() < 0.018) {
      nextX = 0.5;
      snapX = true;
    }
    if ((nextY - 0.5).abs() < 0.018) {
      nextY = 0.5;
      snapY = true;
    }

    var nextRot = startLayer.canRotate
        ? startLayer.rotation + details.rotation
        : 0.0;
    if (startLayer.canRotate &&
        details.pointerCount >= 2 &&
        nextRot.abs() < 0.05) {
      nextRot = 0.0;
    }

    final updated = startLayer.copyWithTransform(
      x: nextX,
      y: nextY,
      scale: startLayer.scale * details.scale,
      rotation: nextRot,
    );

    final inTrashZone =
        details.pointerCount == 1 &&
        details.localFocalPoint.dy >= stageSize.height - 54 &&
        (details.localFocalPoint.dx - stageSize.width / 2).abs() <= 48;

    if (inTrashZone != _hoveringTrash && inTrashZone) {
      unawaited(HapticFeedback.selectionClick());
    }

    final nextLayers = [
      for (final l in _state.layers)
        if (l.id == startLayer.id) updated else l,
    ];
    setState(() {
      _history.replaceCurrent(_state.copyWith(layers: nextLayers));
      _hoveringTrash = inTrashZone;
      _guideSnapX = snapX;
      _guideSnapY = snapY;
    });
  }

  void _onStageScaleEnd(ScaleEndDetails details) {
    if (_toolMode == _EditorToolMode.draw) {
      final stroke = _activeStroke;
      if (stroke == null) return;
      setState(() {
        _activeStroke = null;
        _history.push(_state.copyWith(strokes: [..._state.strokes, stroke]));
        _dirtyInSession = true;
      });
      return;
    }

    if (!_draggingLayer) return;
    final draggedId = _gestureStartLayer?.id;
    if (_hoveringTrash && draggedId != null) {
      final remaining = _state.layers.where((l) => l.id != draggedId).toList();
      _history.replaceCurrent(_state.copyWith(layers: remaining));
      _selectedLayerId = null;
    }
    setState(() {
      _draggingLayer = false;
      _hoveringTrash = false;
      _guideSnapX = false;
      _guideSnapY = false;
      _gestureStartLayer = null;
      _gestureStartFocal = null;
    });
  }

  // ---------------------------------------------------------------------------
  // Transform: Rotate 90° & Crop (with position warning when layers exist)
  // ---------------------------------------------------------------------------

  Future<void> _rotateBase90({required bool clockwise}) async {
    if (_busyTransform) return;
    setState(() => _busyTransform = true);
    try {
      final rotated = rotateImageBytes90(_baseBytes, clockwise: clockwise);
      if (rotated == null || !mounted) {
        if (mounted) {
          showDesignToast(
            context,
            'Bild konnte nicht gedreht werden.',
            tone: DesignToastTone.danger,
          );
        }
        return;
      }
      final newPath = await materializeCropSourcePath(rotated, _baseSourcePath);
      if (!mounted) return;
      _censorImages?.dispose();
      _censorImages = null;
      setState(() {
        _baseBytes = rotated;
        _baseSourcePath = newPath;
        _baseModified = true;
        _dirtyInSession = true;
      });
      await _decodeAllAssets(rebuildCensors: _state.hasCensorStrokes);
    } finally {
      if (mounted) setState(() => _busyTransform = false);
    }
  }

  Future<void> _cropBaseImage() async {
    if (_busyTransform || !_cropSupported) return;

    if (_state.hasVisualOverlays) {
      final proceed = await showDesignDialog<bool>(
        context: context,
        title: 'Mit vorhandenen Ebenen zuschneiden?',
        message:
            'Deine Textboxen, Sticker und Zeichnungen bleiben erhalten. '
            'Durch ein verändertes Seitenverhältnis können sich Positionen '
            'verschieben – bitte prüfe sie danach kurz.',
        cancelLabel: 'Abbrechen',
        confirmLabel: 'Zuschneiden',
      );
      if (proceed != true || !mounted) return;
    }

    setState(() => _busyTransform = true);
    try {
      if (kIsWeb) {
        await ensureCropperLoaded();
      }
      final sourcePath = _baseModified
          ? await materializeCropSourcePath(_baseBytes, _baseSourcePath)
          : _baseSourcePath;
      if (!mounted) return;

      final cropped = await ImageCropper().cropImage(
        sourcePath: sourcePath,
        maxWidth: 2000,
        maxHeight: 2000,
        compressFormat: ImageCompressFormat.jpg,
        compressQuality: 90,
        uiSettings: [
          if (kIsWeb) WebUiSettings(context: context),
          if (defaultTargetPlatform == TargetPlatform.android)
            AndroidUiSettings(
              toolbarTitle: 'Story zuschneiden',
              lockAspectRatio: false,
            ),
          if (defaultTargetPlatform == TargetPlatform.iOS)
            IOSUiSettings(
              title: 'Story zuschneiden',
              aspectRatioLockEnabled: false,
            ),
        ],
      );
      if (cropped == null || !mounted) return;
      final bytes = await cropped.readAsBytes();
      if (!mounted) return;

      _censorImages?.dispose();
      _censorImages = null;
      final hadOverlays = _state.hasVisualOverlays;
      setState(() {
        _baseBytes = bytes;
        _baseSourcePath = cropped.path;
        _baseModified = true;
        _dirtyInSession = true;
        if (hadOverlays) {
          _history.push(_state.clampLayersIntoSafeBounds());
        }
      });
      await _decodeAllAssets(rebuildCensors: _state.hasCensorStrokes);
      if (mounted && hadOverlays) {
        showDesignToast(
          context,
          'Zuschnitt übernommen – bitte Position deiner Ebenen kurz prüfen.',
        );
      }
    } catch (_) {
      if (mounted) {
        showDesignToast(
          context,
          'Bild konnte nicht zugeschnitten werden.',
          tone: DesignToastTone.danger,
        );
      }
    } finally {
      if (mounted) setState(() => _busyTransform = false);
    }
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final baseImage = _baseUiImage;
    final aspectRatio = baseImage != null && baseImage.height > 0
        ? baseImage.width / baseImage.height
        : 9 / 16;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        unawaited(_handleCancel());
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: const SystemUiOverlayStyle(
          statusBarColor: Color(0x00000000),
          systemNavigationBarColor: Color(0x00000000),
          systemNavigationBarContrastEnforced: false,
          statusBarIconBrightness: Brightness.light,
          statusBarBrightness: Brightness.dark,
          systemNavigationBarIconBrightness: Brightness.light,
        ),
        child: Scaffold(
          resizeToAvoidBottomInset: false,
          backgroundColor: tokens.mediaBackdrop,
          body: SafeArea(
            child: Column(
              children: [
                _buildTopBar(tokens),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: tokens.spaceMd,
                      vertical: tokens.spaceXs,
                    ),
                    child: Center(
                      child: baseImage == null
                          ? const DesignSpinner()
                          : AspectRatio(
                              aspectRatio: aspectRatio,
                              child: LayoutBuilder(
                                builder: (context, constraints) {
                                  final stageSize = Size(
                                    constraints.maxWidth,
                                    constraints.maxHeight,
                                  );
                                  return GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTapUp: (d) => _onStageTapUp(d, stageSize),
                                    onScaleStart: (d) =>
                                        _onStageScaleStart(d, stageSize),
                                    onScaleUpdate: (d) =>
                                        _onStageScaleUpdate(d, stageSize),
                                    onScaleEnd: _onStageScaleEnd,
                                    child: Stack(
                                      fit: StackFit.expand,
                                      children: [
                                        CustomPaint(
                                          painter: StoryCanvasPainter(
                                            baseImage: baseImage,
                                            state: _state,
                                            stickerImages: _stickerUiImages,
                                            censorImages: _censorImages,
                                            activeStroke: _activeStroke,
                                            selectedLayerId:
                                                _toolMode ==
                                                    _EditorToolMode.idle
                                                ? _selectedLayerId
                                                : null,
                                            showCenterGuidesX: _guideSnapX,
                                            showCenterGuidesY: _guideSnapY,
                                            accentColor: tokens.primary,
                                            selectionColor:
                                                tokens.mediaForeground,
                                          ),
                                        ),
                                        if (_draggingLayer)
                                          Positioned(
                                            bottom: tokens.spaceMd,
                                            left: 0,
                                            right: 0,
                                            child: Center(
                                              child: _TrashDropTarget(
                                                active: _hoveringTrash,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                            ),
                    ),
                  ),
                ),
                if (_toolMode == _EditorToolMode.idle && _selectedLayer != null)
                  _buildSelectedObjectBar(tokens, _selectedLayer!),
                _buildBottomControls(tokens),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar(dynamic tokens) {
    final inSubTool = _toolMode != _EditorToolMode.idle;
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: tokens.spaceLg,
        vertical: tokens.spaceSm,
      ),
      child: Row(
        children: [
          _EditorCircleButton(
            icon: inSubTool ? Icons.arrow_back_rounded : Icons.close_rounded,
            semanticLabel: inSubTool
                ? 'Werkzeug schließen'
                : 'Bearbeitung abbrechen',
            onTap: _busyTransform ? null : _handleCancel,
          ),
          SizedBox(width: tokens.spaceSm),
          _EditorCircleButton(
            icon: Icons.undo_rounded,
            semanticLabel: 'Rückgängig',
            onTap: _history.canUndo ? _handleUndo : null,
          ),
          SizedBox(width: tokens.spaceXs),
          _EditorCircleButton(
            icon: Icons.redo_rounded,
            semanticLabel: 'Wiederholen',
            onTap: _history.canRedo ? _handleRedo : null,
          ),
          const Spacer(),
          if (inSubTool)
            DesignButton(
              variant: DesignButtonVariant.filled,
              label: 'OK',
              icon: Icons.check_rounded,
              onPressed: () => setState(() => _toolMode = _EditorToolMode.idle),
            )
          else
            DesignButton(
              variant: DesignButtonVariant.filled,
              label: 'Fertig',
              icon: Icons.check_rounded,
              onPressed: _busyTransform ? null : _handleDone,
            ),
        ],
      ),
    );
  }

  /// Kompakte Objekt-Steuerung bei selektierter Ebene (besonders praktisch für
  /// Maus-Bedienung im Web/Desktop ohne Pinch-Geste).
  Widget _buildSelectedObjectBar(dynamic tokens, StoryLayer selected) {
    final canEditText = selected is StoryTextLayer;
    final canCycleVariant =
        selected is StorySpecialStickerLayer ||
        selected is StoryInteractiveLayer;

    return Padding(
      padding: EdgeInsets.only(bottom: tokens.spaceXs),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: tokens.spaceSm,
            vertical: tokens.spaceXs,
          ),
          decoration: BoxDecoration(
            color: tokens.mediaScrim,
            borderRadius: BorderRadius.circular(tokens.radiusPill),
            border: Border.all(color: tokens.mediaForegroundSubtle),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _EditorCircleButton(
                icon: Icons.remove_rounded,
                semanticLabel: 'Verkleinern',
                size: 38,
                onTap: () =>
                    _updateSelectedLayerTransform(scaleDeltaFactor: 0.88),
              ),
              SizedBox(width: tokens.spaceXs),
              _EditorCircleButton(
                icon: Icons.add_rounded,
                semanticLabel: 'Vergrößern',
                size: 38,
                onTap: () =>
                    _updateSelectedLayerTransform(scaleDeltaFactor: 1.14),
              ),
              if (selected.canRotate) ...[
                SizedBox(width: tokens.spaceXs),
                _EditorCircleButton(
                  icon: Icons.rotate_right_rounded,
                  semanticLabel: 'Um 15 Grad drehen',
                  size: 38,
                  onTap: () => _updateSelectedLayerTransform(
                    rotationDelta: math.pi / 12,
                  ),
                ),
              ],
              if (canEditText) ...[
                SizedBox(width: tokens.spaceXs),
                _EditorCircleButton(
                  icon: Icons.edit_rounded,
                  semanticLabel: 'Text bearbeiten',
                  size: 38,
                  onTap: () => _addOrEditText(selected),
                ),
              ],
              if (canCycleVariant) ...[
                SizedBox(width: tokens.spaceXs),
                _EditorCircleButton(
                  icon: Icons.palette_rounded,
                  semanticLabel: 'Stil wechseln',
                  size: 38,
                  onTap: () => _cycleSelectedStyle(selected),
                ),
              ],
              SizedBox(width: tokens.spaceXs),
              _EditorCircleButton(
                icon: Icons.delete_outline_rounded,
                semanticLabel: 'Element entfernen',
                size: 38,
                danger: true,
                onTap: () => _removeLayer(selected.id),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBottomControls(dynamic tokens) {
    return switch (_toolMode) {
      _EditorToolMode.idle => _buildMainToolbar(tokens),
      _EditorToolMode.draw => _buildDrawToolbar(tokens),
      _EditorToolMode.filter => _buildFilterToolbar(tokens),
      _EditorToolMode.transform => _buildTransformToolbar(tokens),
    };
  }

  Widget _buildMainToolbar(dynamic tokens) {
    return Padding(
      padding: EdgeInsets.fromLTRB(0, tokens.spaceXs, 0, tokens.spaceMd),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _ToolTileButton(
              icon: Icons.text_fields_rounded,
              label: 'Text',
              onTap: _addOrEditText,
            ),
            SizedBox(width: tokens.spaceSm),
            _ToolTileButton(
              icon: Icons.emoji_emotions_rounded,
              label: 'Sticker',
              onTap: _openStickerPicker,
            ),
            SizedBox(width: tokens.spaceSm),
            _ToolTileButton(
              icon: Icons.brush_rounded,
              label: 'Zeichnen',
              badgeActive: _state.strokes.isNotEmpty,
              onTap: () {
                setState(() {
                  _selectedLayerId = null;
                  _toolMode = _EditorToolMode.draw;
                });
                unawaited(_ensureCensorBuffers());
              },
            ),
            SizedBox(width: tokens.spaceSm),
            _ToolTileButton(
              icon: Icons.auto_fix_high_rounded,
              label: 'Filter',
              badgeActive: _state.hasFilter,
              onTap: () => setState(() {
                _selectedLayerId = null;
                _toolMode = _EditorToolMode.filter;
              }),
            ),
            SizedBox(width: tokens.spaceSm),
            _ToolTileButton(
              icon: Icons.crop_rotate_rounded,
              label: 'Zuschnitt',
              badgeActive: _baseModified,
              onTap: () => setState(() {
                _selectedLayerId = null;
                _toolMode = _EditorToolMode.transform;
              }),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDrawToolbar(dynamic tokens) {
    final modes = StoryBrushMode.values;
    final activeIdx = modes.indexOf(_brushMode).clamp(0, modes.length - 1);

    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(0, tokens.spaceSm, 0, tokens.spaceMd),
      decoration: BoxDecoration(
        color: tokens.mediaScrim,
        border: Border(top: BorderSide(color: tokens.mediaForegroundSubtle)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
            child: Row(
              children: [
                Expanded(
                  child: DesignTabBar(
                    size: DesignTabBarSize.compact,
                    scrollable: true,
                    index: activeIdx,
                    onChanged: (idx) => setState(() => _brushMode = modes[idx]),
                    items: const [
                      DesignTabBarItem(
                        icon: Icons.edit_rounded,
                        label: 'Stift',
                      ),
                      DesignTabBarItem(
                        icon: Icons.border_color_rounded,
                        label: 'Marker',
                      ),
                      DesignTabBarItem(
                        icon: Icons.grid_on_rounded,
                        label: 'Pixel',
                      ),
                      DesignTabBarItem(
                        icon: Icons.blur_on_rounded,
                        label: 'Blur',
                      ),
                    ],
                  ),
                ),
                if (_state.strokes.isNotEmpty) ...[
                  SizedBox(width: tokens.spaceSm),
                  DesignButton(
                    variant: DesignButtonVariant.ghost,
                    label: 'Leeren',
                    onPressed: () =>
                        _commitState(_state.copyWith(strokes: const [])),
                  ),
                ],
              ],
            ),
          ),
          SizedBox(height: tokens.spaceSm),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
            child: DesignSlider(
              label: 'Pinselstärke',
              value: _brushSizePx,
              min: 4,
              max: 44,
              valueText: '${_brushSizePx.round()} px',
              onChanged: (v) => setState(() => _brushSizePx = v),
            ),
          ),
          if (!_brushMode.isCensor) ...[
            SizedBox(height: tokens.spaceXs),
            StoryColorPaletteBar(
              selectedColor: _brushColor,
              onColorSelected: (c) => setState(() => _brushColor = c),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildFilterToolbar(dynamic tokens) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(0, tokens.spaceSm, 0, tokens.spaceMd),
      decoration: BoxDecoration(
        color: tokens.mediaScrim,
        border: Border(top: BorderSide(color: tokens.mediaForegroundSubtle)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_state.filterId != 'original')
            Padding(
              padding: EdgeInsets.fromLTRB(
                tokens.spaceLg,
                0,
                tokens.spaceLg,
                tokens.spaceSm,
              ),
              child: DesignSlider(
                label: 'Filterstärke',
                value: _state.filterIntensity,
                min: 0.0,
                max: 1.0,
                valueText: '${(_state.filterIntensity * 100).round()}%',
                onChanged: (v) {
                  if (!_filterSliderCheckpointSaved) {
                    _history.checkpoint();
                    _filterSliderCheckpointSaved = true;
                  }
                  setState(() {
                    _history.replaceCurrent(
                      _state.copyWith(filterIntensity: v),
                    );
                    _dirtyInSession = true;
                  });
                },
              ),
            ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
            child: Row(
              children: [
                for (var i = 0; i < kStoryFilterPresets.length; i++) ...[
                  if (i > 0) SizedBox(width: tokens.spaceSm),
                  _FilterPresetCard(
                    preset: kStoryFilterPresets[i],
                    imageBytes: _baseBytes,
                    selected: _state.filterId == kStoryFilterPresets[i].id,
                    onTap: () {
                      _filterSliderCheckpointSaved = false;
                      _commitState(
                        _state.copyWith(
                          filterId: kStoryFilterPresets[i].id,
                          filterIntensity: _state.filterId == 'original'
                              ? 1.0
                              : _state.filterIntensity,
                        ),
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTransformToolbar(dynamic tokens) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
        tokens.spaceLg,
        tokens.spaceMd,
        tokens.spaceLg,
        tokens.spaceMd,
      ),
      decoration: BoxDecoration(
        color: tokens.mediaScrim,
        border: Border(top: BorderSide(color: tokens.mediaForegroundSubtle)),
      ),
      child: Wrap(
        spacing: tokens.spaceSm,
        runSpacing: tokens.spaceSm,
        alignment: WrapAlignment.center,
        children: [
          DesignButton(
            variant: DesignButtonVariant.outlined,
            label: '90° links',
            icon: Icons.rotate_left_rounded,
            loading: _busyTransform,
            onPressed: _busyTransform
                ? null
                : () => _rotateBase90(clockwise: false),
          ),
          DesignButton(
            variant: DesignButtonVariant.outlined,
            label: '90° rechts',
            icon: Icons.rotate_right_rounded,
            loading: _busyTransform,
            onPressed: _busyTransform
                ? null
                : () => _rotateBase90(clockwise: true),
          ),
          if (_cropSupported)
            DesignButton(
              variant: DesignButtonVariant.filled,
              label: 'Zuschneiden',
              icon: Icons.crop_rounded,
              loading: _busyTransform,
              onPressed: _busyTransform ? null : _cropBaseImage,
            ),
        ],
      ),
    );
  }
}

class _EditorCircleButton extends StatelessWidget {
  const _EditorCircleButton({
    required this.icon,
    required this.semanticLabel,
    required this.onTap,
    this.size = 44,
    this.danger = false,
  });

  final IconData icon;
  final String semanticLabel;
  final VoidCallback? onTap;
  final double size;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final enabled = onTap != null;
    final fg = !enabled
        ? tokens.mediaForegroundSubtle
        : danger
        ? tokens.danger
        : tokens.mediaForeground;

    return PressScale(
      onTap: onTap,
      borderRadius: BorderRadius.circular(tokens.radiusPill),
      semanticLabel: semanticLabel,
      child: SizedBox(
        width: math.max(44, size),
        height: math.max(44, size),
        child: Center(
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: tokens.mediaScrim,
              shape: BoxShape.circle,
              border: Border.all(color: tokens.mediaForegroundSubtle),
            ),
            alignment: Alignment.center,
            child: Icon(icon, color: fg, size: 20),
          ),
        ),
      ),
    );
  }
}

class _ToolTileButton extends StatelessWidget {
  const _ToolTileButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.badgeActive = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool badgeActive;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return PressScale(
      onTap: onTap,
      borderRadius: BorderRadius.circular(tokens.radiusSm),
      semanticLabel: label,
      child: Container(
        constraints: const BoxConstraints(minWidth: 64, minHeight: 56),
        padding: EdgeInsets.symmetric(
          horizontal: tokens.spaceMd,
          vertical: tokens.spaceSm,
        ),
        decoration: BoxDecoration(
          color: tokens.mediaScrim,
          borderRadius: BorderRadius.circular(tokens.radiusSm),
          border: Border.all(
            color: badgeActive ? tokens.primary : tokens.mediaForegroundSubtle,
            width: badgeActive ? 1.5 : 1.0,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: tokens.mediaForeground, size: 22),
            SizedBox(height: tokens.spaceXs),
            DesignText(
              label,
              style: DesignTextStyle.label,
              color: tokens.mediaForeground,
              linkify: false,
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterPresetCard extends StatelessWidget {
  const _FilterPresetCard({
    required this.preset,
    required this.imageBytes,
    required this.selected,
    required this.onTap,
  });

  final StoryFilterPreset preset;
  final Uint8List imageBytes;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final filter = preset.id == 'original'
        ? null
        : ColorFilter.matrix(preset.matrix);

    Widget thumb = Image.memory(
      imageBytes,
      width: 58,
      height: 58,
      fit: BoxFit.cover,
      gaplessPlayback: true,
    );
    if (filter != null) {
      thumb = ColorFiltered(colorFilter: filter, child: thumb);
    }

    return PressScale(
      onTap: onTap,
      borderRadius: BorderRadius.circular(tokens.radiusSm),
      semanticLabel: 'Filter ${preset.name}',
      semanticSelected: selected,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(tokens.radiusSm),
              border: Border.all(
                color: selected ? tokens.primary : tokens.mediaForegroundSubtle,
                width: selected ? 2.5 : 1.0,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(tokens.radiusSm - 2),
              child: thumb,
            ),
          ),
          SizedBox(height: tokens.spaceXs),
          DesignText(
            preset.name,
            style: DesignTextStyle.label,
            color: selected
                ? tokens.mediaForeground
                : tokens.mediaForegroundMuted,
            linkify: false,
          ),
        ],
      ),
    );
  }
}

class _TrashDropTarget extends StatelessWidget {
  const _TrashDropTarget({required this.active});

  final bool active;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final size = active ? 56.0 : 46.0;
    return AnimatedContainer(
      duration: disableAnimations ? Duration.zero : tokens.durationFast,
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: active ? tokens.danger : tokens.mediaScrim,
        shape: BoxShape.circle,
        border: Border.all(
          color: active ? tokens.mediaForeground : tokens.mediaForegroundSubtle,
          width: active ? 2.0 : 1.0,
        ),
      ),
      alignment: Alignment.center,
      child: Icon(
        Icons.delete_rounded,
        color: tokens.mediaForeground,
        size: active ? 26 : 22,
      ),
    );
  }
}
