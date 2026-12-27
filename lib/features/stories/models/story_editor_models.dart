import 'dart:typed_data';
import 'dart:ui';

import 'stories_models.dart';

/// Referenzbreite (kürzere Bildseite) für die auflösungsunabhängige
/// Layout-Skalierung von Textboxen, Stickern und Vorschaukarten.
const double kStoryReferenceShortSide = 360.0;

/// Maximale Anzahl von Undo-Schritten im Story-Editor.
const int kMaxStoryUndoSteps = 40;

/// Kuratierte Schnellfarben für Textboxen und Zeichenwerkzeuge im Story-Editor.
const List<Color> kStoryQuickColors = [
  Color(0xFFFFFFFF),
  Color(0xFF111318),
  Color(0xFFFF3B5C),
  Color(0xFFFF9F1C),
  Color(0xFFFFE66D),
  Color(0xFF2EC4B6),
  Color(0xFF3A86FF),
  Color(0xFF9B5DE5),
  Color(0xFFFF70A6),
];

/// Kuratierte Auswahl beliebter Emoji-Sticker für schnelle Platzierung.
const List<String> kStoryStickerEmojis = [
  '😂',
  '❤️',
  '🔥',
  '🎉',
  '🥳',
  '😍',
  '✨',
  '👍',
  '😎',
  '🤩',
  '🙌',
  '💯',
  '☀️',
  '🌈',
  '🍕',
  '🍻',
  '☕',
  '✈️',
  '🏖️',
  '🏔️',
  '🎵',
  '🎮',
  '📸',
  '💤',
];

/// Hintergrund-/Darstellungsstil einer Textbox im Story-Editor.
enum StoryTextStyleMode {
  /// Freier Text mit Kontrast-Schlagschatten.
  shadow,

  /// Halbtransparenter abgerundeter Kasten.
  translucent,

  /// Voll deckender abgerundeter Kasten mit automatischer Kontrast-Textfarbe.
  solid,

  /// Klassischer Snapchat-Balken über die gesamte Bildbreite.
  snapchatBar;

  String get label => switch (this) {
    StoryTextStyleMode.shadow => 'Schatten',
    StoryTextStyleMode.translucent => 'Transparent',
    StoryTextStyleMode.solid => 'Gefüllt',
    StoryTextStyleMode.snapchatBar => 'Balken',
  };

  StoryTextStyleMode get next => switch (this) {
    StoryTextStyleMode.shadow => StoryTextStyleMode.translucent,
    StoryTextStyleMode.translucent => StoryTextStyleMode.solid,
    StoryTextStyleMode.solid => StoryTextStyleMode.snapchatBar,
    StoryTextStyleMode.snapchatBar => StoryTextStyleMode.shadow,
  };
}

/// Pinsel-Modus beim Freihand-Zeichnen / Unkenntlichmachen.
enum StoryBrushMode {
  /// Deckender Farbstift.
  pen,

  /// Halbtransparenter Textmarker.
  marker,

  /// Mosaik-Verpixelung zur Unkenntlichmachung.
  pixelate,

  /// Weichzeichner-Pinsel zur Unkenntlichmachung.
  blur;

  bool get isCensor =>
      this == StoryBrushMode.pixelate || this == StoryBrushMode.blur;

  String get label => switch (this) {
    StoryBrushMode.pen => 'Stift',
    StoryBrushMode.marker => 'Marker',
    StoryBrushMode.pixelate => 'Pixel',
    StoryBrushMode.blur => 'Blur',
  };
}

/// Art eines eingefrorenen Spezial-Stickers (Snapshot zum Post-Zeitpunkt).
enum StorySpecialStickerKind { clock, location, weather }

/// Ein einzelner gezeichneter Pinsel- oder Zensur-Strich in normalisierten
/// Bildkoordinaten (`0..1`).
class StoryDrawStroke {
  final StoryBrushMode mode;
  final Color color;

  /// Strichstärke relativ zur kürzeren Bildseite (z. B. `0.035`).
  final double strokeWidthNormalized;

  /// Stützpunkte in normalisierten Bildkoordinaten (`0..1`).
  final List<Offset> points;

  const StoryDrawStroke({
    required this.mode,
    required this.color,
    required this.strokeWidthNormalized,
    required this.points,
  });

  StoryDrawStroke copyWith({List<Offset>? points}) => StoryDrawStroke(
    mode: mode,
    color: color,
    strokeWidthNormalized: strokeWidthNormalized,
    points: points ?? this.points,
  );
}

/// Gemeinsame Basisklasse aller frei platzierbaren Ebenen auf der Story-Bühne.
///
/// [x] und [y] beschreiben den Mittelpunkt in normalisierten Bildkoordinaten
/// (`0.0 .. 1.0`), [scale] den Größenfaktor (`0.35 .. 3.5`) und [rotation] den
/// Drehwinkel im Bogenmaß.
sealed class StoryLayer {
  final String id;
  final double x;
  final double y;
  final double scale;
  final double rotation;

  const StoryLayer({
    required this.id,
    required this.x,
    required this.y,
    this.scale = 1.0,
    this.rotation = 0.0,
  });

  /// Ob die Ebene über die volle Bildbreite gespannt ist (Snapchat-Balken).
  bool get isFullWidthBar => false;

  /// Ob die Ebene frei gedreht werden kann.
  bool get canRotate => !isFullWidthBar;

  /// Kopie mit aktualisierter Transformation (Werte werden sicher begrenzt).
  StoryLayer copyWithTransform({
    double? x,
    double? y,
    double? scale,
    double? rotation,
  });
}

/// Frei platzierbare Textbox (oder Snapchat-Balken).
final class StoryTextLayer extends StoryLayer {
  final String text;
  final Color color;
  final StoryTextStyleMode styleMode;
  final TextAlign align;

  const StoryTextLayer({
    required super.id,
    required super.x,
    required super.y,
    super.scale,
    super.rotation,
    required this.text,
    required this.color,
    this.styleMode = StoryTextStyleMode.translucent,
    this.align = TextAlign.center,
  });

  @override
  bool get isFullWidthBar => styleMode == StoryTextStyleMode.snapchatBar;

  StoryTextLayer copyWith({
    double? x,
    double? y,
    double? scale,
    double? rotation,
    String? text,
    Color? color,
    StoryTextStyleMode? styleMode,
    TextAlign? align,
  }) {
    final nextMode = styleMode ?? this.styleMode;
    final isBar = nextMode == StoryTextStyleMode.snapchatBar;
    return StoryTextLayer(
      id: id,
      x: isBar ? 0.5 : (x ?? this.x).clamp(0.04, 0.96),
      y: (y ?? this.y).clamp(0.04, 0.96),
      scale: (scale ?? this.scale).clamp(0.45, 3.2),
      rotation: isBar ? 0.0 : (rotation ?? this.rotation),
      text: text ?? this.text,
      color: color ?? this.color,
      styleMode: nextMode,
      align: align ?? this.align,
    );
  }

  @override
  StoryTextLayer copyWithTransform({
    double? x,
    double? y,
    double? scale,
    double? rotation,
  }) => copyWith(x: x, y: y, scale: scale, rotation: rotation);
}

/// Bild-Sticker aus dem lokalen Chat-Sticker-Cache oder der Galerie.
final class StoryImageStickerLayer extends StoryLayer {
  final String stickerId;
  final Uint8List bytes;
  final double aspectRatio;

  const StoryImageStickerLayer({
    required super.id,
    required super.x,
    required super.y,
    super.scale,
    super.rotation,
    required this.stickerId,
    required this.bytes,
    this.aspectRatio = 1.0,
  });

  @override
  StoryImageStickerLayer copyWithTransform({
    double? x,
    double? y,
    double? scale,
    double? rotation,
  }) => StoryImageStickerLayer(
    id: id,
    x: (x ?? this.x).clamp(0.04, 0.96),
    y: (y ?? this.y).clamp(0.04, 0.96),
    scale: (scale ?? this.scale).clamp(0.35, 3.5),
    rotation: rotation ?? this.rotation,
    stickerId: stickerId,
    bytes: bytes,
    aspectRatio: aspectRatio,
  );
}

/// Frei platzierbarer großer Emoji-Sticker.
final class StoryEmojiLayer extends StoryLayer {
  final String emoji;

  const StoryEmojiLayer({
    required super.id,
    required super.x,
    required super.y,
    super.scale,
    super.rotation,
    required this.emoji,
  });

  @override
  StoryEmojiLayer copyWithTransform({
    double? x,
    double? y,
    double? scale,
    double? rotation,
  }) => StoryEmojiLayer(
    id: id,
    x: (x ?? this.x).clamp(0.04, 0.96),
    y: (y ?? this.y).clamp(0.04, 0.96),
    scale: (scale ?? this.scale).clamp(0.35, 3.8),
    rotation: rotation ?? this.rotation,
    emoji: emoji,
  );
}

/// Eingefrorener Spezial-Sticker (Uhrzeit, Standort oder Wetter zum Zeitpunkt
/// des Posts).
final class StorySpecialStickerLayer extends StoryLayer {
  final StorySpecialStickerKind kind;
  final String iconEmoji;
  final String primaryText;
  final String? secondaryText;

  /// Stilvariante (`0` = Dunkel, `1` = Hell, `2` = Minimal/Transparent).
  final int variant;

  const StorySpecialStickerLayer({
    required super.id,
    required super.x,
    required super.y,
    super.scale,
    super.rotation,
    required this.kind,
    required this.iconEmoji,
    required this.primaryText,
    this.secondaryText,
    this.variant = 0,
  });

  StorySpecialStickerLayer cycleVariant() => StorySpecialStickerLayer(
    id: id,
    x: x,
    y: y,
    scale: scale,
    rotation: rotation,
    kind: kind,
    iconEmoji: iconEmoji,
    primaryText: primaryText,
    secondaryText: secondaryText,
    variant: (variant + 1) % 3,
  );

  @override
  StorySpecialStickerLayer copyWithTransform({
    double? x,
    double? y,
    double? scale,
    double? rotation,
  }) => StorySpecialStickerLayer(
    id: id,
    x: (x ?? this.x).clamp(0.04, 0.96),
    y: (y ?? this.y).clamp(0.04, 0.96),
    scale: (scale ?? this.scale).clamp(0.45, 2.8),
    rotation: rotation ?? this.rotation,
    kind: kind,
    iconEmoji: iconEmoji,
    primaryText: primaryText,
    secondaryText: secondaryText,
    variant: variant,
  );
}

/// Interaktiver Sticker (`@Mention` oder App-interne Verlinkung mit Vorschau).
///
/// Wird beim Export visuell ins Bild gerendert und gleichzeitig als
/// normalisierte Hitbox ([StoryOverlayInput]) an die API übergeben.
final class StoryInteractiveLayer extends StoryLayer {
  final StoryOverlayType overlayType;
  final String targetId;
  final String? parentId;
  final String title;
  final String? subtitle;

  /// Stilvariante (`0` = Dunkel, `1` = Hell, `2` = Akzent).
  final int variant;

  const StoryInteractiveLayer({
    required super.id,
    required super.x,
    required super.y,
    super.scale,
    super.rotation,
    required this.overlayType,
    required this.targetId,
    this.parentId,
    required this.title,
    this.subtitle,
    this.variant = 0,
  });

  bool get isMention => overlayType == StoryOverlayType.mention;

  String get iconEmoji => switch (overlayType) {
    StoryOverlayType.mention => '@',
    StoryOverlayType.forumPost => '💬',
    StoryOverlayType.explorePlace => '🧭',
    StoryOverlayType.recipe => '🍳',
  };

  String get badgeText => switch (overlayType) {
    StoryOverlayType.mention => 'Profil',
    StoryOverlayType.forumPost => 'Beitrag ›',
    StoryOverlayType.explorePlace => 'Ort ›',
    StoryOverlayType.recipe => 'Rezept ›',
  };

  StoryInteractiveLayer cycleVariant() => StoryInteractiveLayer(
    id: id,
    x: x,
    y: y,
    scale: scale,
    rotation: rotation,
    overlayType: overlayType,
    targetId: targetId,
    parentId: parentId,
    title: title,
    subtitle: subtitle,
    variant: (variant + 1) % 3,
  );

  @override
  StoryInteractiveLayer copyWithTransform({
    double? x,
    double? y,
    double? scale,
    double? rotation,
  }) => StoryInteractiveLayer(
    id: id,
    x: (x ?? this.x).clamp(0.05, 0.95),
    y: (y ?? this.y).clamp(0.05, 0.95),
    scale: (scale ?? this.scale).clamp(0.5, 2.6),
    rotation: rotation ?? this.rotation,
    overlayType: overlayType,
    targetId: targetId,
    parentId: parentId,
    title: title,
    subtitle: subtitle,
    variant: variant,
  );
}

/// Unveränderlicher Snapshot aller Ebenen, Zeichnungen und Filter-Einstellungen
/// einer Story-Bearbeitungssitzung.
class StoryEditState {
  final String filterId;
  final double filterIntensity;
  final List<StoryDrawStroke> strokes;
  final List<StoryLayer> layers;

  const StoryEditState({
    this.filterId = 'original',
    this.filterIntensity = 1.0,
    this.strokes = const [],
    this.layers = const [],
  });

  bool get hasFilter => filterId != 'original' && filterIntensity > 0.001;

  bool get hasCensorStrokes => strokes.any((s) => s.mode.isCensor);

  bool get hasVisualOverlays => strokes.isNotEmpty || layers.isNotEmpty;

  bool get hasEdits => hasFilter || hasVisualOverlays;

  StoryEditState copyWith({
    String? filterId,
    double? filterIntensity,
    List<StoryDrawStroke>? strokes,
    List<StoryLayer>? layers,
  }) => StoryEditState(
    filterId: filterId ?? this.filterId,
    filterIntensity: (filterIntensity ?? this.filterIntensity).clamp(0.0, 1.0),
    strokes: strokes ?? this.strokes,
    layers: layers ?? this.layers,
  );

  /// Stellt nach einem Zuschnitt sicher, dass alle Ebenen gut sichtbar im
  /// gültigen Bildbereich liegen.
  StoryEditState clampLayersIntoSafeBounds() {
    if (layers.isEmpty) return this;
    return copyWith(
      layers: [
        for (final layer in layers)
          layer.copyWithTransform(
            x: layer.isFullWidthBar ? 0.5 : layer.x.clamp(0.1, 0.9),
            y: layer.y.clamp(0.1, 0.9),
          ),
      ],
    );
  }
}

/// Vollständiges, nicht-destruktives Bearbeitungsdokument inklusive Basisbild
/// (ggf. zugeschnitten oder gedreht) und Ebenen-Zustand.
class StoryEditDocument {
  final Uint8List baseBytes;
  final String baseSourcePath;
  final bool baseModified;
  final StoryEditState state;

  const StoryEditDocument({
    required this.baseBytes,
    required this.baseSourcePath,
    this.baseModified = false,
    this.state = const StoryEditState(),
  });

  bool get hasAnyEdits => baseModified || state.hasEdits;

  StoryEditDocument copyWith({
    Uint8List? baseBytes,
    String? baseSourcePath,
    bool? baseModified,
    StoryEditState? state,
  }) => StoryEditDocument(
    baseBytes: baseBytes ?? this.baseBytes,
    baseSourcePath: baseSourcePath ?? this.baseSourcePath,
    baseModified: baseModified ?? this.baseModified,
    state: state ?? this.state,
  );
}

/// Undo-/Redo-Verwaltung für [StoryEditState]-Snapshots innerhalb des Editors.
class StoryEditHistory {
  final List<StoryEditState> _undoStack = [];
  final List<StoryEditState> _redoStack = [];
  StoryEditState _current;

  StoryEditHistory([StoryEditState initial = const StoryEditState()])
    : _current = initial;

  StoryEditState get current => _current;

  bool get canUndo => _undoStack.isNotEmpty;

  bool get canRedo => _redoStack.isNotEmpty;

  /// Zeichnet einen neuen abgeschlossenen Bearbeitungsschritt auf.
  void push(StoryEditState next) {
    _undoStack.add(_current);
    if (_undoStack.length > kMaxStoryUndoSteps) {
      _undoStack.removeAt(0);
    }
    _redoStack.clear();
    _current = next;
  }

  /// Aktualisiert den aktuellen Zustand während einer laufenden Geste (z. B.
  /// Drag oder Slider), ohne für jeden Frame einen Undo-Schritt anzulegen.
  void replaceCurrent(StoryEditState next) {
    _current = next;
  }

  /// Sichert vor Beginn einer kontinuierlichen Geste den Ausgangszustand auf
  /// dem Undo-Stack.
  void checkpoint() {
    _undoStack.add(_current);
    if (_undoStack.length > kMaxStoryUndoSteps) {
      _undoStack.removeAt(0);
    }
    _redoStack.clear();
  }

  StoryEditState undo() {
    if (_undoStack.isEmpty) return _current;
    _redoStack.add(_current);
    _current = _undoStack.removeLast();
    return _current;
  }

  StoryEditState redo() {
    if (_redoStack.isEmpty) return _current;
    _undoStack.add(_current);
    _current = _redoStack.removeLast();
    return _current;
  }
}

/// Ergebnis eines hochauflösenden Story-Exports.
class StoryExportResult {
  final Uint8List imageBytes;
  final List<StoryOverlayInput> overlays;

  const StoryExportResult({required this.imageBytes, required this.overlays});
}
