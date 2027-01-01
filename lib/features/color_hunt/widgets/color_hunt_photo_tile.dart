import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../models/color_hunt_models.dart';

/// Einzelne Raster-Kachel im Color-Hunt-Board (entweder leere Kamera-Kachel
/// oder on-demand geladenes Thumbnail eines gespeicherten Fotos).
class ColorHuntPhotoTile extends StatefulWidget {
  const ColorHuntPhotoTile({
    super.key,
    required this.slotIndex,
    required this.accentColor,
    this.entry,
    required this.photosPurged,
    required this.interactive,
    this.onTapEmpty,
    this.onTapEntry,
  });

  final int slotIndex;
  final Color accentColor;
  final ColorHuntEntry? entry;
  final bool photosPurged;
  final bool interactive;
  final VoidCallback? onTapEmpty;
  final VoidCallback? onTapEntry;

  @override
  State<ColorHuntPhotoTile> createState() => _ColorHuntPhotoTileState();
}

class _ColorHuntPhotoTileState extends State<ColorHuntPhotoTile> {
  Uint8List? _thumbBytes;
  bool _loading = false;
  String? _loadedEntryId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadThumbIfNeeded();
  }

  @override
  void didUpdateWidget(covariant ColorHuntPhotoTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.entry?.id != widget.entry?.id ||
        oldWidget.entry?.capturedAt != widget.entry?.capturedAt) {
      _loadedEntryId = null;
      _thumbBytes = null;
      _loadThumbIfNeeded();
    }
  }

  Future<void> _loadThumbIfNeeded() async {
    final entry = widget.entry;
    if (entry == null || widget.photosPurged || !entry.hasPhoto) return;
    if (_loadedEntryId == entry.id || _loading) return;

    _loading = true;
    _loadedEntryId = entry.id;
    try {
      final photo = await AppScope.of(
        context,
      ).colorHunt.getEntryPhoto(entry.id, variant: 'thumb');
      if (!mounted) return;
      setState(() {
        _thumbBytes = photo.bytes;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final entry = widget.entry;

    if (entry == null) {
      return GestureDetector(
        onTap: widget.interactive ? widget.onTapEmpty : null,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: widget.accentColor.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: widget.accentColor.withValues(
                alpha: widget.interactive ? 0.45 : 0.20,
              ),
              width: 1.2,
            ),
          ),
          child: Center(
            child: widget.interactive
                ? Icon(
                    Icons.camera_alt_rounded,
                    size: 22,
                    color: widget.accentColor.withValues(alpha: 0.85),
                  )
                : const SizedBox.shrink(),
          ),
        ),
      );
    }

    return GestureDetector(
      onTap: widget.onTapEntry,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            if (_thumbBytes != null)
              Image.memory(_thumbBytes!, fit: BoxFit.cover)
            else
              DecoratedBox(
                decoration: BoxDecoration(
                  color: widget.accentColor.withValues(alpha: 0.22),
                ),
                child: Center(
                  child: Icon(
                    widget.photosPurged
                        ? Icons.auto_delete_outlined
                        : Icons.photo_rounded,
                    size: 20,
                    color: tokens.textLow,
                  ),
                ),
              ),
            Positioned(
              right: 4,
              bottom: 4,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.62),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: DesignText(
                  '${entry.points}',
                  style: DesignTextStyle.label,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
