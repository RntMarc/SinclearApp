import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/image/image_compressor.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_chip.dart';
import '../../../design/widgets/primitives/design_text_field.dart';
import '../../travel/models/trip_memory_models.dart';
import '../../travel/services/memory_downloader.dart';

/// Öffnet das Erstellungs-Sheet und liefert `true`, wenn eine Story angelegt
/// wurde (der Aufrufer aktualisiert dann den Feed).
Future<bool> showCreateStorySheet(BuildContext context) async {
  final created = await showDesignSheet<bool>(
    context: context,
    child: const _StoryCreateSheet(),
  );
  return created ?? false;
}

class _StoryCreateSheet extends StatefulWidget {
  const _StoryCreateSheet();

  @override
  State<_StoryCreateSheet> createState() => _StoryCreateSheetState();
}

class _StoryCreateSheetState extends State<_StoryCreateSheet> {
  final _captionController = TextEditingController();
  Uint8List? _imageBytes;
  Uint8List? _originalBytes;
  ImageSource? _source;
  bool _savingToDevice = false;
  bool _submitting = false;
  String? _error;

  bool _loadingTrips = false;
  bool _tripsLoaded = false;
  List<OngoingTripSummary> _ongoingTrips = const [];
  String? _selectedTripId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_tripsLoaded) {
      _tripsLoaded = true;
      unawaited(_loadOngoingTrips());
    }
  }

  Future<void> _loadOngoingTrips() async {
    setState(() => _loadingTrips = true);
    try {
      final trips = await AppScope.of(context).travel.getOngoingTrips();
      if (!mounted) return;
      setState(() {
        _ongoingTrips = trips;
        _loadingTrips = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingTrips = false);
    }
  }

  @override
  void dispose() {
    _captionController.dispose();
    super.dispose();
  }

  Future<void> _pick(ImageSource source) async {
    final picked = await ImagePicker().pickImage(
      source: source,
      maxWidth: 2000,
      maxHeight: 2000,
      imageQuality: 85,
    );
    if (picked == null || !mounted) return;
    final bytes = await picked.readAsBytes();
    if (!mounted) return;
    final compressed = compressImage(
      bytes,
      maxDimension: 2000,
      maxBytes: 1024 * 1024,
    );
    if (compressed == null) {
      setState(() {
        _originalBytes = source == ImageSource.camera ? bytes : null;
        _source = source;
        _error = 'Bild konnte nicht verarbeitet werden.';
      });
      return;
    }
    setState(() {
      _imageBytes = compressed;
      _originalBytes = source == ImageSource.camera ? bytes : null;
      _source = source;
      _error = null;
    });
  }

  Future<void> _saveToDevice() async {
    final bytes = _originalBytes;
    if (_savingToDevice || bytes == null || bytes.isEmpty) return;
    setState(() => _savingToDevice = true);
    try {
      final format = detectImageFormat(bytes);
      final now = DateTime.now();
      String two(int n) => n.toString().padLeft(2, '0');
      final stamp =
          '${now.year}-${two(now.month)}-${two(now.day)}'
          '_${two(now.hour)}${two(now.minute)}${two(now.second)}';
      final filename = 'story_$stamp.${format.extension}';
      await saveMemoryImageToDevice(
        bytes: bytes,
        filename: filename,
        mimeType: format.mimeType,
      );
      if (!mounted) return;
      showDesignToast(context, 'Bild auf Gerät gespeichert.');
    } catch (e) {
      if (!mounted) return;
      showDesignToast(context, 'Speichern fehlgeschlagen: $e');
    } finally {
      if (mounted) setState(() => _savingToDevice = false);
    }
  }

  Future<void> _publish() async {
    final image = _imageBytes;
    if (image == null) {
      setState(() => _error = 'Bitte wähle ein Bild.');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final caption = _captionController.text.trim();
      await AppScope.of(context).stories.create(
        image: base64Encode(image),
        caption: caption.isEmpty ? null : caption,
        tripId: _selectedTripId,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = _source == ImageSource.camera && _originalBytes != null
            ? 'Story konnte nicht veröffentlicht werden. Du kannst das Foto lokal speichern.'
            : 'Story konnte nicht veröffentlicht werden.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DesignText(
          'Story erstellen',
          style: DesignTextStyle.subtitle,
          color: tokens.textHigh,
        ),
        SizedBox(height: tokens.spaceLg),
        if (_imageBytes != null) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(tokens.radiusLg),
            child: Image.memory(
              _imageBytes!,
              height: 160,
              width: double.infinity,
              fit: BoxFit.cover,
            ),
          ),
          SizedBox(height: tokens.spaceMd),
        ],
        if (_source == ImageSource.camera && _originalBytes != null) ...[
          DesignButton(
            variant: DesignButtonVariant.outlined,
            icon: Icons.download_rounded,
            label: 'Auf Gerät speichern',
            fullWidth: true,
            loading: _savingToDevice,
            onPressed: _savingToDevice ? null : _saveToDevice,
          ),
          SizedBox(height: tokens.spaceMd),
        ],
        if (_error != null) ...[
          DesignText(
            _error!,
            style: DesignTextStyle.body,
            color: tokens.danger,
          ),
          SizedBox(height: tokens.spaceMd),
        ],
        Row(
          children: [
            Expanded(
              child: DesignButton(
                variant: DesignButtonVariant.outlined,
                icon: Icons.camera_alt_rounded,
                label: 'Kamera',
                onPressed: _submitting ? null : () => _pick(ImageSource.camera),
              ),
            ),
            SizedBox(width: tokens.spaceMd),
            Expanded(
              child: DesignButton(
                variant: DesignButtonVariant.outlined,
                icon: Icons.photo_library_rounded,
                label: 'Galerie',
                onPressed: _submitting
                    ? null
                    : () => _pick(ImageSource.gallery),
              ),
            ),
          ],
        ),
        SizedBox(height: tokens.spaceLg),
        DesignTextField(
          controller: _captionController,
          hint: 'Bildunterschrift (optional)',
          prefixIcon: Icons.title_rounded,
          maxLines: 2,
          maxLength: 1000,
        ),
        if (!_loadingTrips && _ongoingTrips.isNotEmpty) ...[
          SizedBox(height: tokens.spaceMd),
          DesignText(
            'Als Reise-Erinnerung speichern (optional)',
            style: DesignTextStyle.label,
            color: tokens.textLow,
          ),
          SizedBox(height: tokens.spaceXs),
          Wrap(
            spacing: tokens.spaceXs,
            runSpacing: tokens.spaceXs,
            children: [
              for (final trip in _ongoingTrips)
                DesignChip(
                  label: trip.name,
                  icon: '🧳',
                  selected: _selectedTripId == trip.id,
                  onTap: _submitting
                      ? null
                      : () => setState(() {
                          _selectedTripId = _selectedTripId == trip.id
                              ? null
                              : trip.id;
                        }),
                ),
            ],
          ),
        ],
        SizedBox(height: tokens.spaceLg),
        DesignButton(
          variant: DesignButtonVariant.filled,
          label: 'Veröffentlichen',
          icon: Icons.send_rounded,
          fullWidth: true,
          loading: _submitting,
          onPressed: _submitting ? null : _publish,
        ),
      ],
    );
  }
}
