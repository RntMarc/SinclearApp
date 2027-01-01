import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_dialog.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../models/color_hunt_models.dart';

enum ColorHuntCheckAction { save, retake, cancel }

/// Soft-Farbcheck-Vorschau direkt nach der Live-Kamera-Aufnahme.
/// Zeigt das Foto, den lokal erkannten Farbanteil (%) und die geschätzten
/// Punkte (1–10). Bei niedrigem Farbanteil erscheint eine freundliche Warnung,
/// Speichern bleibt aber immer möglich.
Future<ColorHuntCheckAction?> showColorHuntCameraCheckDialog(
  BuildContext context, {
  required Uint8List photoBytes,
  required ColorHuntColor targetColor,
  required ColorHuntLocalAnalysis analysis,
  required int slotIndex,
}) {
  final tokens = DesignTheme.of(context);
  final isWeak = analysis.isLowMatch;
  final bannerColor = isWeak ? tokens.warning : tokens.success;

  return showDesignDialog<ColorHuntCheckAction>(
    context: context,
    title: 'Farb-Prüfung · Feld #${slotIndex + 1}',
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        AspectRatio(
          aspectRatio: 1,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(tokens.radiusMd),
            child: Image.memory(photoBytes, fit: BoxFit.cover),
          ),
        ),
        SizedBox(height: tokens.spaceMd),
        Container(
          padding: EdgeInsets.all(tokens.spaceMd),
          decoration: BoxDecoration(
            color: bannerColor.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(tokens.radiusSm),
            border: Border.all(color: bannerColor.withValues(alpha: 0.45)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              DesignText(
                isWeak
                    ? 'Wenig ${targetColor.name} erkannt (${analysis.matchPercent}% · ~${analysis.estimatedPoints} Pkt)'
                    : 'Guter Treffer! ${analysis.matchPercent}% ${targetColor.name} · ~${analysis.estimatedPoints}/10 Pkt',
                style: DesignTextStyle.subtitle,
                color: tokens.textHigh,
              ),
              if (isWeak) ...<Widget>[
                SizedBox(height: tokens.spaceXs),
                DesignText(
                  'Vielleicht waren Licht oder Winkel ungünstig. Du kannst es trotzdem speichern oder neu knipsen.',
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                ),
              ],
            ],
          ),
        ),
      ],
    ),
    actions: <Widget>[
      Expanded(
        child: DesignButton(
          label: 'Neu knipsen',
          variant: DesignButtonVariant.outlined,
          onPressed: () => Navigator.of(
            context,
            rootNavigator: true,
          ).pop(ColorHuntCheckAction.retake),
        ),
      ),
      SizedBox(width: tokens.spaceSm),
      Expanded(
        child: DesignButton(
          label: isWeak ? 'Trotzdem speichern' : 'Speichern',
          onPressed: () => Navigator.of(
            context,
            rootNavigator: true,
          ).pop(ColorHuntCheckAction.save),
        ),
      ),
    ],
  );
}
