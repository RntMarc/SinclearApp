import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:gal/gal.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/di/app_scope.dart';
import '../../../design/theme/app_design.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/composite/design_tab_bar.dart';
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
  return showDesignSheet<void>(
    context: context,
    child: _ColorHuntExportSheet(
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
      showDesignToast(
        context,
        'Im Browser bitte über „Teilen“ herunterladen.',
        tone: DesignToastTone.info,
      );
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
            showDesignToast(
              context,
              'Galerie-Berechtigung verweigert.',
              tone: DesignToastTone.warning,
            );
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
        showDesignToast(
          context,
          'Collage in der Galerie gespeichert.',
          tone: DesignToastTone.success,
        );
      }
    } catch (_) {
      if (mounted) {
        showDesignToast(
          context,
          'Speichern fehlgeschlagen.',
          tone: DesignToastTone.danger,
        );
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
        showDesignToast(
          context,
          'Teilen fehlgeschlagen.',
          tone: DesignToastTone.danger,
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final variant = DesignScope.variantOf(context);
    final customAccent = DesignScope.customAccentOf(context);
    final darkTokens = AppDesign.resolve(
      variant,
      Brightness.dark,
      customAccent: customAccent,
    );
    final lightTokens = AppDesign.resolve(
      variant,
      Brightness.light,
      customAccent: customAccent,
    );
    final accent = widget.targetColor.color;

    final accentBg =
        Color.lerp(accent, darkTokens.mediaBackdrop, 0.35) ?? accent;
    final accentFg = DesignTokens.contrastForeground(accentBg);
    final (bg, fg, sub, border) = switch (_theme) {
      _ExportTheme.dark => (
        darkTokens.surface,
        darkTokens.textHigh,
        darkTokens.textLow,
        darkTokens.border,
      ),
      _ExportTheme.light => (
        lightTokens.surface,
        lightTokens.textHigh,
        lightTokens.textLow,
        lightTokens.border,
      ),
      _ExportTheme.accent => (
        accentBg,
        accentFg,
        accentFg.withValues(alpha: 0.78),
        accent,
      ),
    };

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        DesignText(
          'Board exportieren',
          style: DesignTextStyle.subtitle,
          color: tokens.textHigh,
        ),
        SizedBox(height: tokens.spaceXs),
        DesignText(
          'Erstelle eine PNG-Collage zum Speichern oder Teilen.',
          style: DesignTextStyle.body,
          color: tokens.textLow,
        ),
        SizedBox(height: tokens.spaceLg),
        if (_loadingPhotos)
          Padding(
            padding: EdgeInsets.symmetric(vertical: tokens.spaceXxl),
            child: const Center(child: DesignSpinner()),
          )
        else
          RepaintBoundary(
            key: _repaintKey,
            child: Container(
              padding: EdgeInsets.all(tokens.spaceLg),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(tokens.radiusMd),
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
                            DesignText(
                              widget.roundTitle,
                              style: DesignTextStyle.subtitle,
                              color: fg,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            SizedBox(height: tokens.spaceXs / 2),
                            DesignText(
                              '${widget.targetColor.name} · ${widget.totalPoints} Punkte',
                              style: DesignTextStyle.label,
                              color: sub,
                            ),
                          ],
                        ),
                      ),
                      SizedBox(width: tokens.spaceSm),
                      Container(
                        width: tokens.spaceXl,
                        height: tokens.spaceXl,
                        decoration: BoxDecoration(
                          color: accent,
                          borderRadius: BorderRadius.circular(
                            tokens.spaceXs * 1.5,
                          ),
                          border: Border.all(color: fg.withValues(alpha: 0.35)),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: tokens.spaceMd),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    clipBehavior: Clip.none,
                    itemCount: widget.gridSize * widget.gridSize,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: widget.gridSize,
                      crossAxisSpacing: tokens.spaceXs + tokens.spaceXs / 2,
                      mainAxisSpacing: tokens.spaceXs + tokens.spaceXs / 2,
                    ),
                    itemBuilder: (context, index) {
                      final bytes = _slotPhotos[index];
                      return ClipRRect(
                        borderRadius: BorderRadius.circular(tokens.spaceSm),
                        child: bytes != null
                            ? Image.memory(bytes, fit: BoxFit.cover)
                            : Container(color: accent.withValues(alpha: 0.16)),
                      );
                    },
                  ),
                  SizedBox(height: tokens.spaceMd),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Flexible(
                        child: DesignText(
                          'Sinclear Beyond · Color Hunt',
                          style: DesignTextStyle.label,
                          color: sub,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      SizedBox(width: tokens.spaceSm),
                      DesignText(
                        widget.playerName,
                        style: DesignTextStyle.label,
                        color: sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        SizedBox(height: tokens.spaceLg),
        DesignTabBar(
          size: DesignTabBarSize.compact,
          items: const <DesignTabBarItem>[
            DesignTabBarItem(label: 'Beyond Dark'),
            DesignTabBarItem(label: 'Klassisch Hell'),
            DesignTabBarItem(label: 'Zielfarbe'),
          ],
          index: _theme.index,
          onChanged: (i) => setState(() => _theme = _ExportTheme.values[i]),
        ),
        SizedBox(height: tokens.spaceLg),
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
            SizedBox(width: tokens.spaceSm),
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
    );
  }
}
