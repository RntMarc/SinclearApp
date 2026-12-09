import 'package:material_ui/material_ui.dart';
import '../../theme/design_theme.dart';
import '../foundation/design_text.dart';
import 'press_scale.dart';

/// Small pill label used for tags, categories and status markers.
class DesignChip extends StatelessWidget {
  const DesignChip({
    required this.label,
    this.icon,
    this.selected = false,
    this.onTap,
    super.key,
  });

  final String label;

  /// Optionales Emoji vor dem Label (z. B. Kategorie-Symbol). Wird wie bei
  /// [DesignCardChipItem] als reiner Text und nicht als Icon gerendert.
  final String? icon;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final bg = selected ? tokens.primary : tokens.surfaceVariant;
    final fg = selected ? tokens.textOnPrimary : tokens.textLow;
    final chip = Container(
      padding: EdgeInsets.symmetric(
        horizontal: tokens.spaceMd,
        vertical: tokens.spaceXs + 2,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(tokens.radiusPill),
        border: selected
            ? null
            : Border.all(color: tokens.border.withValues(alpha: 0.6)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...<Widget>[
            Text(
              icon!,
              style: const TextStyle(
                fontSize: 14,
                decoration: TextDecoration.none,
              ),
            ),
            SizedBox(width: tokens.spaceXs),
          ],
          DesignText(label, style: DesignTextStyle.label, color: fg),
        ],
      ),
    );
    if (onTap == null) return chip;
    return PressScale(onTap: onTap, child: chip);
  }
}
