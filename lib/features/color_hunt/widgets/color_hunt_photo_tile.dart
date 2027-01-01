import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../../../design/widgets/primitives/press_scale.dart';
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
    final radius = BorderRadius.circular(tokens.radiusSm);

    if (entry == null) {
      final tile = DecoratedBox(
        decoration: BoxDecoration(
          color: widget.accentColor.withValues(alpha: 0.10),
          borderRadius: radius,
          border: Border.all(
            color: widget.accentColor.withValues(
              alpha: widget.interactive ? 0.45 : 0.22,
            ),
          ),
        ),
        child: Center(
          child: widget.interactive
              ? Icon(
                  Icons.camera_alt_rounded,
                  size: 22,
                  color: tokens.textHigh,
                )
              : const SizedBox.shrink(),
        ),
      );

      if (!widget.interactive || widget.onTapEmpty == null) {
        return tile;
      }

      return PressScale(
        onTap: widget.onTapEmpty,
        borderRadius: radius,
        semanticLabel: 'Feld ${widget.slotIndex + 1} fotografieren',
        semanticButton: true,
        child: tile,
      );
    }

    final filledTile = ClipRRect(
      borderRadius: radius,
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
                child: _loading
                    ? DesignSpinner(
                        size: 18,
                        strokeWidth: 2,
                        color: tokens.textLow,
                      )
                    : Icon(
                        widget.photosPurged
                            ? Icons.auto_delete_outlined
                            : Icons.photo_rounded,
                        size: 20,
                        color: tokens.textLow,
                      ),
              ),
            ),
          Positioned(
            right: tokens.spaceXs,
            bottom: tokens.spaceXs,
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: tokens.spaceXs + tokens.spaceXs / 2,
                vertical: tokens.spaceXs / 2,
              ),
              decoration: BoxDecoration(
                color: tokens.mediaScrim,
                borderRadius: BorderRadius.circular(tokens.spaceXs * 1.5),
              ),
              child: DesignText(
                '${entry.points}',
                style: DesignTextStyle.label,
                color: tokens.mediaForeground,
              ),
            ),
          ),
        ],
      ),
    );

    if (widget.onTapEntry == null) {
      return filledTile;
    }

    return PressScale(
      onTap: widget.onTapEntry,
      borderRadius: radius,
      semanticLabel:
          'Feld ${widget.slotIndex + 1}, ${entry.points} Punkte öffnen',
      semanticButton: true,
      child: filledTile,
    );
  }
}
