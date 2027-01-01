import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:gal/gal.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/di/app_scope.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../models/color_hunt_models.dart';

enum _ExportTheme { dark, light, accent }

/// Sheet zum Exportieren und Teilen eines Color-Hunt-Boards als PNG-Collage.
Future<void> showColorHuntExportSheet(
  BuildContext context, {
  required String roundTitle,
  required int gridSize,
  required ColorHuntColor targetColor,
  required int totalPoints,
  required String playerName,
  required List<ColorHuntEntry> entries,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _ColorHuntExportSheet(
      roundTitle: roundTitle,
      gridSize: gridSize,
      targetColor: targetColor,
      totalPoints: totalPoints,
      playerName: playerName,
      entries: entries,
    ),
  );
}

class _ColorHuntExportSheet extends StatefulWidget {
  const _ColorHuntExportSheet({
    required this.roundTitle,
    required this.gridSize,
    required this.targetColor,
    required this.totalPoints,
    required this.playerName,
    required this.entries,
  });

  final String roundTitle;
  final int gridSize;
  final ColorHuntColor targetColor;
  final int totalPoints;
  final String playerName;
  final List<ColorHuntEntry> entries;

  @override
  State<_ColorHuntExportSheet> createState() => _ColorHuntExportSheetState();
}

class _ColorHuntExportSheetState extends State<_ColorHuntExportSheet> {
  final GlobalKey _repaintKey = GlobalKey();
  _ExportTheme _theme = _ExportTheme.dark;
  final Map<int, Uint8List> _slotPhotos = <int, Uint8List>{};
  bool _loadingPhotos = true;
  bool _exporting = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loadingPhotos && _slotPhotos.isEmpty) {
      _loadAllPhotos();
    }
  }

  Future<void> _loadAllPhotos() async {
    final service = AppScope.of(context).colorHunt;
    final loaded = <int, Uint8List>{};
    await Future.wait(
      widget.entries.where((e) => e.hasPhoto).map((entry) async {
        try {
          final data = await service.getEntryPhoto(entry.id, variant: 'full');
          loaded[entry.slotIndex] = data.bytes;
        } catch (_) {
          // Einzelne fehlende Fotos still überspringen
        }
      }),
    );
    if (!mounted) return;
    setState(() {
      _slotPhotos.addAll(loaded);
      _loadingPhotos = false;
    });
  }

  Future<Uint8List?> _renderCollagePng() async {
    final boundary =
        _repaintKey.currentContext?.findRenderObject()
            as RenderRepaintBoundary?;
    if (boundary == null) return null;
    final image = await boundary.toImage(pixelRatio: 3.0);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    return byteData?.buffer.asUint8List();
  }

  Future<void> _saveToGallery() async {
    if (kIsWeb) {
      showDesignToast(context, 'Im Browser bitte über „Teilen“ herunterladen.');
      return;
    }
    setState(() => _exporting = true);
    try {
      final bytes = await _renderCollagePng();
      if (bytes == null) throw Exception('render_failed');
      final hasPerm = await Gal.hasPermission(toAlbum: false);
      if (!hasPerm) {
        final granted = await Gal.requestPermission(toAlbum: false);
        if (!granted) {
          if (mounted) {
            showDesignToast(context, 'Galerie-Berechtigung verweigert.');
          }
          return;
        }
      }
      final safeName = widget.roundTitle.replaceAll(
        RegExp(r'[^a-zA-Z0-9_-]'),
        '_',
      );
      await Gal.putImageBytes(bytes, name: 'color_hunt_$safeName');
      if (mounted) {
        showDesignToast(context, 'Collage in der Galerie gespeichert.');
      }
    } catch (_) {
      if (mounted) {
        showDesignToast(context, 'Speichern fehlgeschlagen.');
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _shareCollage() async {
    setState(() => _exporting = true);
    try {
      final bytes = await _renderCollagePng();
      if (bytes == null) throw Exception('render_failed');
      final file = XFile.fromData(
        bytes,
        mimeType: 'image/png',
        name: 'color_hunt_board.png',
      );
      await SharePlus.instance.share(
        ShareParams(
          files: <XFile>[file],
          text:
              'Mein Color-Hunt-Board „${widget.roundTitle}“ (${widget.targetColor.name} · ${widget.totalPoints} Punkte)',
        ),
      );
    } catch (_) {
      if (mounted) {
        showDesignToast(context, 'Teilen fehlgeschlagen.');
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final accent = widget.targetColor.color;

    final (bg, fg, sub, border) = switch (_theme) {
      _ExportTheme.dark => (
        const Color(0xFF0F172A),
        const Color(0xFFF8FAFC),
        const Color(0xFF94A3B8),
        const Color(0xFF334155),
      ),
      _ExportTheme.light => (
        const Color(0xFFFAFAF9),
        const Color(0xFF1C1917),
        const Color(0xFF78716C),
        const Color(0xFFE7E5E4),
      ),
      _ExportTheme.accent => (
        Color.lerp(accent, Colors.black, 0.35) ?? accent,
        Colors.white,
        Colors.white.withValues(alpha: 0.78),
        accent,
      ),
    };

    return Container(
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        MediaQuery.of(context).padding.bottom + 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                DesignText(
                  'Board exportieren',
                  style: DesignTextStyle.title,
                  color: tokens.textHigh,
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: Icon(Icons.close_rounded, color: tokens.textLow),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_loadingPhotos)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: DesignSpinner()),
              )
            else
              RepaintBoundary(
                key: _repaintKey,
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  widget.roundTitle,
                                  style: TextStyle(
                                    color: fg,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${widget.targetColor.name} · ${widget.totalPoints} Punkte',
                                  style: TextStyle(color: sub, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            width: 24,
                            height: 24,
                            decoration: BoxDecoration(
                              color: accent,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.35),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: widget.gridSize * widget.gridSize,
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: widget.gridSize,
                          crossAxisSpacing: 6,
                          mainAxisSpacing: 6,
                        ),
                        itemBuilder: (context, index) {
                          final bytes = _slotPhotos[index];
                          return ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: bytes != null
                                ? Image.memory(bytes, fit: BoxFit.cover)
                                : Container(
                                    color: accent.withValues(alpha: 0.16),
                                  ),
                          );
                        },
                      ),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: <Widget>[
                          Text(
                            'Sinclear Beyond · Color Hunt',
                            style: TextStyle(color: sub, fontSize: 11),
                          ),
                          Text(
                            widget.playerName,
                            style: TextStyle(
                              color: sub,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                _ThemeChip(
                  label: 'Beyond Dark',
                  selected: _theme == _ExportTheme.dark,
                  onTap: () => setState(() => _theme = _ExportTheme.dark),
                ),
                const SizedBox(width: 8),
                _ThemeChip(
                  label: 'Klassisch Hell',
                  selected: _theme == _ExportTheme.light,
                  onTap: () => setState(() => _theme = _ExportTheme.light),
                ),
                const SizedBox(width: 8),
                _ThemeChip(
                  label: 'Zielfarbe',
                  selected: _theme == _ExportTheme.accent,
                  onTap: () => setState(() => _theme = _ExportTheme.accent),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: <Widget>[
                Expanded(
                  child: DesignButton(
                    label: 'In Galerie',
                    icon: Icons.download_rounded,
                    variant: DesignButtonVariant.outlined,
                    loading: _exporting,
                    onPressed: _loadingPhotos ? null : _saveToGallery,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DesignButton(
                    label: 'Teilen',
                    icon: Icons.share_rounded,
                    loading: _exporting,
                    onPressed: _loadingPhotos ? null : _shareCollage,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ThemeChip extends StatelessWidget {
  const _ThemeChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? tokens.accentA : tokens.surfaceVariant,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected
                ? tokens.accentA
                : tokens.textLow.withValues(alpha: 0.25),
          ),
        ),
        child: DesignText(
          label,
          style: DesignTextStyle.label,
          color: selected ? tokens.onPrimary : tokens.textHigh,
        ),
      ),
    );
  }
}
