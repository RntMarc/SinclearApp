import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../design/theme/design_theme.dart';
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
  return showDialog<ColorHuntCheckAction>(
    context: context,
    builder: (dialogContext) {
      final tokens = DesignTheme.of(dialogContext);
      final isWeak = analysis.isLowMatch;
      final bannerColor = isWeak ? Colors.amber : Colors.green;

      return AlertDialog(
        backgroundColor: tokens.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: DesignText(
          'Farb-Prüfung · Feld #${slotIndex + 1}',
          style: DesignTextStyle.title,
          color: tokens.textHigh,
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              AspectRatio(
                aspectRatio: 1,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.memory(photoBytes, fit: BoxFit.cover),
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: bannerColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: bannerColor.withValues(alpha: 0.45),
                  ),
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
                      const SizedBox(height: 4),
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
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(ColorHuntCheckAction.retake),
            child: const Text('Neu knipsen'),
          ),
          DesignButton(
            label: isWeak ? 'Trotzdem speichern' : 'Speichern',
            onPressed: () =>
                Navigator.of(dialogContext).pop(ColorHuntCheckAction.save),
          ),
        ],
      );
    },
  );
}
