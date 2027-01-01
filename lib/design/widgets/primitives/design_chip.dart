import 'package:flutter/widgets.dart';
import '../../theme/design_theme.dart';
import '../foundation/design_text.dart';
import 'press_scale.dart';

/// Small pill label used for tags, categories, status markers and filters.
class DesignChip extends StatelessWidget {
  const DesignChip({
    required this.label,
    this.icon,
    this.dotColor,
    this.selected = false,
    this.onTap,
    this.semanticLabel,
    super.key,
  });

  final String label;

  /// Optional emoji rendered before [label] as text (not an [IconData]).
  final String? icon;

  /// Optional circular color swatch rendered before [label].
  final Color? dotColor;
  final bool selected;
  final VoidCallback? onTap;

  /// Optional screen-reader label overriding [label].
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final bg = selected ? tokens.primary : tokens.surfaceVariant;
    final fg = selected ? tokens.onPrimary : tokens.textLow;
    final radius = BorderRadius.circular(tokens.radiusPill);
    final interactive = onTap != null;

    final chip = Container(
      constraints: interactive
          ? const BoxConstraints(minHeight: 40, minWidth: 40)
          : null,
      padding: EdgeInsets.symmetric(
        horizontal: tokens.spaceMd,
        vertical: tokens.spaceXs + tokens.spaceXs / 2,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: radius,
        border: selected
            ? null
            : Border.all(color: tokens.border.withValues(alpha: 0.6)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (dotColor != null) ...<Widget>[
            Container(
              width: tokens.spaceMd,
              height: tokens.spaceMd,
              decoration: BoxDecoration(
                color: dotColor,
                shape: BoxShape.circle,
                border: Border.all(
                  color: (selected ? tokens.onPrimary : tokens.border)
                      .withValues(alpha: 0.7),
                ),
              ),
            ),
            SizedBox(width: tokens.spaceXs + tokens.spaceXs / 2),
          ],
          if (icon != null) ...<Widget>[
            DesignText(
              icon!,
              style: DesignTextStyle.label,
              color: fg,
              linkify: false,
            ),
            SizedBox(width: tokens.spaceXs),
          ],
          Flexible(
            child: DesignText(
              label,
              style: DesignTextStyle.label,
              color: fg,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );

    if (!interactive) {
      return Semantics(selected: selected, label: semanticLabel, child: chip);
    }

    return PressScale(
      onTap: onTap,
      borderRadius: radius,
      semanticLabel: semanticLabel ?? label,
      semanticButton: true,
      semanticSelected: selected,
      child: chip,
    );
  }
}
