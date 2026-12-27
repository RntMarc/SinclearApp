import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/image/image_compressor.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/composite/design_dialog.dart';
import '../../../design/widgets/composite/design_list_tile.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_chip.dart';
import '../../../design/widgets/primitives/design_divider.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../../../design/widgets/primitives/design_text_field.dart';
import '../../../design/widgets/primitives/press_scale.dart';
import '../../travel/models/trip_memory_models.dart';
import '../../travel/services/memory_downloader.dart';
import '../models/stories_models.dart';
import '../models/story_editor_models.dart';
import '../services/story_canvas_exporter.dart';
import 'story_editor_screen.dart';

/// Startet den Story-Erstellungs-Flow: Bildquelle wählen (auf Mobilgeräten per
/// Sheet, im Web direkt über die Galerie) und anschließend den Vollbild-Composer
/// öffnen. Gibt `true` zurück, wenn eine Story veröffentlicht wurde.
Future<bool> startStoryCreation(BuildContext context) async {
  ImageSource? source;
  if (kIsWeb) {
    source = ImageSource.gallery;
  } else {
    source = await showDesignSheet<ImageSource>(
      context: context,
      child: const _StorySourcePicker(),
    );
  }
  if (source == null || !context.mounted) return false;

  final picked = await ImagePicker().pickImage(
    source: source,
    maxWidth: 2000,
    maxHeight: 2000,
    imageQuality: 85,
  );
  if (picked == null || !context.mounted) return false;

  final bytes = await picked.readAsBytes();
  if (!context.mounted) return false;

  final created = await Navigator.of(context, rootNavigator: true).push<bool>(
    MaterialPageRoute(
      builder: (_) => StoryComposerScreen(
        initialBytes: bytes,
        sourcePath: picked.path,
        fromCamera: source == ImageSource.camera,
      ),
    ),
  );
  return created == true;
}

class _StorySourcePicker extends StatelessWidget {
  const _StorySourcePicker();

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const DesignText('Neue Story', style: DesignTextStyle.subtitle),
        SizedBox(height: tokens.spaceLg),
        DesignListTile(
          padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
          leading: Icon(Icons.camera_alt_rounded, color: tokens.primary),
          title: 'Kamera',
          subtitle: 'Foto direkt aufnehmen',
          onTap: () => Navigator.of(context).pop(ImageSource.camera),
        ),
        SizedBox(height: tokens.spaceXs),
        DesignListTile(
          padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
          leading: Icon(Icons.photo_library_rounded, color: tokens.primary),
          title: 'Galerie',
          subtitle: 'Vorhandenes Bild auswählen',
          onTap: () => Navigator.of(context).pop(ImageSource.gallery),
        ),
      ],
    );
  }
}

/// Vollbild-Story-Composer im dunklen Medien-Overlay-Design.
///
/// Zeigt das gewählte Bild in voller Größe wie im späteren Viewer, erlaubt
/// optionalen Zuschnitt, lokales Speichern, Bildunterschrift (bis 1.000
/// Zeichen) sowie die Zuordnung zu einer laufenden Reise als Erinnerung.
class StoryComposerScreen extends StatefulWidget {
  const StoryComposerScreen({
    required this.initialBytes,
    required this.sourcePath,
    this.fromCamera = false,
    super.key,
  });

  final Uint8List initialBytes;
  final String sourcePath;
  final bool fromCamera;

  @override
  State<StoryComposerScreen> createState() => _StoryComposerScreenState();
}

enum _SaveVariantChoice { both, editedOnly, originalOnly }

class _StoryComposerScreenState extends State<StoryComposerScreen> {
  final _captionController = TextEditingController();
  late StoryEditDocument _document;
  late Uint8List _imageBytes;
  List<StoryOverlayInput> _overlays = const [];
  bool _renderingEdits = false;
  bool _savingToDevice = false;
  bool _submitting = false;
  String? _error;

  bool _tripsLoaded = false;
  List<OngoingTripSummary> _ongoingTrips = const [];
  String? _selectedTripId;

  @override
  void initState() {
    super.initState();
    _imageBytes = widget.initialBytes;
    _document = StoryEditDocument(
      baseBytes: widget.initialBytes,
      baseSourcePath: widget.sourcePath,
    );
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_tripsLoaded) {
      _tripsLoaded = true;
      unawaited(_loadOngoingTrips());
    }
  }

  @override
  void dispose() {
    _captionController.dispose();
    super.dispose();
  }

  Future<void> _loadOngoingTrips() async {
    final scope = AppScope.maybeOf(context);
    if (scope == null) return;
    try {
      final trips = await scope.travel.getOngoingTrips();
      if (!mounted) return;
      setState(() => _ongoingTrips = trips);
    } catch (_) {
      // Optionale Reise-Erinnerung; Fehler blockieren das Veröffentlichen nicht.
    }
  }

  Future<void> _openEditor() async {
    if (_renderingEdits || _submitting) return;
    final accentColor = DesignTheme.of(context).primary;
    final updated = await Navigator.of(context, rootNavigator: true)
        .push<StoryEditDocument>(
          MaterialPageRoute(
            builder: (_) => StoryEditorScreen(initialDocument: _document),
          ),
        );
    if (updated == null || !mounted) return;

    if (!updated.hasAnyEdits) {
      setState(() {
        _document = StoryEditDocument(
          baseBytes: widget.initialBytes,
          baseSourcePath: widget.sourcePath,
        );
        _imageBytes = widget.initialBytes;
        _overlays = const [];
        _error = null;
      });
      return;
    }

    if (!updated.state.hasEdits) {
      // Nur Zuschnitt / 90°-Drehung ohne zusätzliche Ebenen oder Filter.
      setState(() {
        _document = updated;
        _imageBytes = updated.baseBytes;
        _overlays = const [];
        _error = null;
      });
      return;
    }

    setState(() {
      _renderingEdits = true;
      _error = null;
    });
    try {
      final exported = await StoryCanvasExporter.export(
        baseBytes: updated.baseBytes,
        state: updated.state,
        accentColor: accentColor,
      );
      if (!mounted) return;
      setState(() {
        _document = updated;
        _imageBytes = exported.imageBytes;
        _overlays = exported.overlays;
      });
    } catch (_) {
      if (!mounted) return;
      showDesignToast(
        context,
        'Bearbeitungen konnten nicht gerendert werden.',
        tone: DesignToastTone.danger,
      );
    } finally {
      if (mounted) setState(() => _renderingEdits = false);
    }
  }

  Future<void> _saveSingleFile(Uint8List bytes, String stem) async {
    final format = detectImageFormat(bytes);
    await saveMemoryImageToDevice(
      bytes: bytes,
      filename: '$stem.${format.extension}',
      mimeType: format.mimeType,
    );
  }

  Future<void> _saveToDevice() async {
    if (_savingToDevice || _renderingEdits || _imageBytes.isEmpty) return;

    var choice = _SaveVariantChoice.originalOnly;
    if (_document.hasAnyEdits) {
      final picked = await showDesignSheet<_SaveVariantChoice>(
        context: context,
        child: const _SaveImageVariantSheet(),
      );
      if (picked == null || !mounted) return;
      choice = picked;
    }

    setState(() => _savingToDevice = true);
    try {
      final now = DateTime.now();
      String two(int n) => n.toString().padLeft(2, '0');
      final stamp =
          '${now.year}-${two(now.month)}-${two(now.day)}'
          '_${two(now.hour)}${two(now.minute)}${two(now.second)}';

      switch (choice) {
        case _SaveVariantChoice.both:
          await _saveSingleFile(widget.initialBytes, 'story_${stamp}_original');
          await _saveSingleFile(_imageBytes, 'story_${stamp}_bearbeitet');
        case _SaveVariantChoice.editedOnly:
          await _saveSingleFile(_imageBytes, 'story_${stamp}_bearbeitet');
        case _SaveVariantChoice.originalOnly:
          await _saveSingleFile(
            _document.hasAnyEdits ? widget.initialBytes : _imageBytes,
            'story_$stamp',
          );
      }

      if (!mounted) return;
      showDesignToast(
        context,
        choice == _SaveVariantChoice.both
            ? 'Original und bearbeitetes Bild gespeichert.'
            : 'Bild auf Gerät gespeichert.',
        tone: DesignToastTone.success,
      );
    } catch (_) {
      if (!mounted) return;
      showDesignToast(
        context,
        'Speichern fehlgeschlagen.',
        tone: DesignToastTone.danger,
      );
    } finally {
      if (mounted) setState(() => _savingToDevice = false);
    }
  }

  Future<void> _handleClose() async {
    if (_submitting || _renderingEdits) return;
    final hasWork =
        _document.hasAnyEdits ||
        _captionController.text.trim().isNotEmpty ||
        _selectedTripId != null;
    if (hasWork) {
      final discard = await showDesignDialog<bool>(
        context: context,
        title: 'Entwurf verwerfen?',
        message: 'Deine Änderungen an dieser Story gehen dabei verloren.',
        cancelLabel: 'Weiter bearbeiten',
        confirmLabel: 'Verwerfen',
      );
      if (discard != true || !mounted) return;
    }
    Navigator.of(context).pop(false);
  }

  Future<void> _publish() async {
    if (_submitting || _renderingEdits) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    final compressed = compressImage(
      _imageBytes,
      maxDimension: 2000,
      maxBytes: 1024 * 1024,
    );
    if (compressed == null) {
      setState(() {
        _submitting = false;
        _error = 'Bild konnte nicht verarbeitet werden.';
      });
      return;
    }
    try {
      final caption = _captionController.text.trim();
      await AppScope.of(context).stories.create(
        image: base64Encode(compressed),
        caption: caption.isEmpty ? null : caption,
        tripId: _selectedTripId,
        overlays: _overlays,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = widget.fromCamera
            ? 'Veröffentlichen fehlgeschlagen. Du kannst das Foto oben lokal sichern.'
            : 'Story konnte nicht veröffentlicht werden.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        unawaited(_handleClose());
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
                // Kopfzeile oberhalb des Bildes (keine Überlagerung)
                Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: tokens.spaceLg,
                    vertical: tokens.spaceSm,
                  ),
                  child: Row(
                    children: [
                      _ComposerIconButton(
                        icon: Icons.close_rounded,
                        semanticLabel: 'Verwerfen',
                        onTap: _submitting ? null : _handleClose,
                      ),
                      SizedBox(width: tokens.spaceMd),
                      Expanded(
                        child: Row(
                          children: [
                            Flexible(
                              child: DesignText(
                                'Neue Story',
                                style: DesignTextStyle.subtitle,
                                color: tokens.mediaForeground,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (_document.hasAnyEdits) ...[
                              SizedBox(width: tokens.spaceSm),
                              DesignBadge(
                                label: 'Bearbeitet',
                                color: tokens.primary,
                              ),
                            ],
                          ],
                        ),
                      ),
                      SizedBox(width: tokens.spaceSm),
                      _ComposerEditPillButton(
                        busy: _renderingEdits,
                        active: _document.hasAnyEdits,
                        onTap: (_renderingEdits || _submitting)
                            ? null
                            : _openEditor,
                      ),
                      SizedBox(width: tokens.spaceSm),
                      _ComposerIconButton(
                        icon: Icons.download_rounded,
                        semanticLabel: 'Foto auf Gerät speichern',
                        busy: _savingToDevice,
                        onTap: (_savingToDevice || _renderingEdits)
                            ? null
                            : _saveToDevice,
                      ),
                    ],
                  ),
                ),

                // Vollständiges Bild ohne UI-Überlagerung
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: tokens.spaceMd,
                      vertical: tokens.spaceXs,
                    ),
                    child: Center(
                      child: Image.memory(
                        _imageBytes,
                        fit: BoxFit.contain,
                        gaplessPlayback: true,
                      ),
                    ),
                  ),
                ),

                // Fußbereich unterhalb des Bildes (keine Überlagerung)
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    tokens.spaceLg,
                    tokens.spaceSm,
                    tokens.spaceLg,
                    tokens.spaceLg + bottomInset,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_error != null) ...[
                        Container(
                          width: double.infinity,
                          padding: EdgeInsets.symmetric(
                            horizontal: tokens.spaceMd,
                            vertical: tokens.spaceSm,
                          ),
                          decoration: BoxDecoration(
                            color: tokens.mediaScrim,
                            borderRadius: BorderRadius.circular(
                              tokens.radiusSm,
                            ),
                            border: Border.all(color: tokens.danger),
                          ),
                          child: DesignText(
                            _error!,
                            style: DesignTextStyle.label,
                            color: tokens.mediaForeground,
                          ),
                        ),
                        SizedBox(height: tokens.spaceSm),
                      ],
                      if (_ongoingTrips.isNotEmpty) ...[
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          clipBehavior: Clip.none,
                          child: Row(
                            children: [
                              for (final (i, trip)
                                  in _ongoingTrips.indexed) ...[
                                if (i > 0) SizedBox(width: tokens.spaceSm),
                                DesignChip(
                                  label: trip.name,
                                  icon: '🧳',
                                  selected: _selectedTripId == trip.id,
                                  onTap: _submitting
                                      ? null
                                      : () => setState(() {
                                          _selectedTripId =
                                              _selectedTripId == trip.id
                                              ? null
                                              : trip.id;
                                        }),
                                ),
                              ],
                            ],
                          ),
                        ),
                        SizedBox(height: tokens.spaceSm),
                      ],
                      DesignTextField(
                        controller: _captionController,
                        hint: 'Bildunterschrift (optional)',
                        prefixIcon: Icons.short_text_rounded,
                        minLines: 1,
                        maxLines: 3,
                        maxLength: 1000,
                        enabled: !_submitting,
                      ),
                      SizedBox(height: tokens.spaceSm),
                      DesignButton(
                        variant: DesignButtonVariant.filled,
                        label: 'Veröffentlichen',
                        icon: Icons.send_rounded,
                        fullWidth: true,
                        loading: _submitting,
                        onPressed: (_submitting || _renderingEdits)
                            ? null
                            : _publish,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerEditPillButton extends StatelessWidget {
  const _ComposerEditPillButton({
    required this.onTap,
    this.busy = false,
    this.active = false,
  });

  final VoidCallback? onTap;
  final bool busy;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return PressScale(
      onTap: onTap,
      borderRadius: BorderRadius.circular(tokens.radiusPill),
      semanticLabel: 'Story bearbeiten',
      child: Container(
        height: 44,
        padding: EdgeInsets.symmetric(horizontal: tokens.spaceMd),
        decoration: BoxDecoration(
          color: tokens.mediaScrim,
          borderRadius: BorderRadius.circular(tokens.radiusPill),
          border: Border.all(
            color: active ? tokens.primary : tokens.mediaForegroundSubtle,
            width: active ? 1.5 : 1.0,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (busy)
              DesignSpinner(
                size: 16,
                strokeWidth: 2,
                color: tokens.mediaForeground,
              )
            else
              Icon(
                Icons.auto_fix_high_rounded,
                color: tokens.mediaForeground,
                size: 19,
              ),
            SizedBox(width: tokens.spaceXs),
            DesignText(
              'Bearbeiten',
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

class _SaveImageVariantSheet extends StatelessWidget {
  const _SaveImageVariantSheet();

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const DesignText(
          'Auf Gerät speichern',
          style: DesignTextStyle.subtitle,
        ),
        SizedBox(height: tokens.spaceLg),
        DesignListTile(
          padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
          leading: Icon(Icons.collections_rounded, color: tokens.primary),
          title: 'Beide Bilder speichern',
          subtitle: 'Unbearbeitetes Original und bearbeitete Story',
          onTap: () => Navigator.of(context).pop(_SaveVariantChoice.both),
        ),
        const DesignDivider(),
        DesignListTile(
          padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
          leading: Icon(Icons.auto_fix_high_rounded, color: tokens.primary),
          title: 'Nur bearbeitetes Bild speichern',
          subtitle: 'Inklusive aller Texte, Sticker, Filter und Zeichnungen',
          onTap: () => Navigator.of(context).pop(_SaveVariantChoice.editedOnly),
        ),
        const DesignDivider(),
        DesignListTile(
          padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
          leading: Icon(Icons.image_outlined, color: tokens.textLow),
          title: 'Nur Originalbild speichern',
          subtitle: 'Unverändertes Ausgangsfoto',
          onTap: () =>
              Navigator.of(context).pop(_SaveVariantChoice.originalOnly),
        ),
      ],
    );
  }
}

class _ComposerIconButton extends StatelessWidget {
  const _ComposerIconButton({
    required this.icon,
    required this.semanticLabel,
    required this.onTap,
    this.busy = false,
  });

  final IconData icon;
  final String semanticLabel;
  final VoidCallback? onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return PressScale(
      onTap: onTap,
      borderRadius: BorderRadius.circular(tokens.radiusPill),
      semanticLabel: semanticLabel,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: tokens.mediaScrim,
          shape: BoxShape.circle,
          border: Border.all(color: tokens.mediaForegroundSubtle),
        ),
        alignment: Alignment.center,
        child: busy
            ? DesignSpinner(
                size: 18,
                strokeWidth: 2,
                color: tokens.mediaForeground,
              )
            : Icon(icon, color: tokens.mediaForeground, size: 22),
      ),
    );
  }
}
