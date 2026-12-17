import 'package:flutter/widgets.dart';
import '../../theme/design_theme.dart';
import '../foundation/design_text.dart';
import '../primitives/press_scale.dart';

/// A list row composed from catalog primitives: leading, title, subtitle and
/// an optional trailing widget.
///
/// Defaults to `EdgeInsets.zero` so containers with their own vertical rhythm
/// (such as [DesignCard.list]) do not double-space rows. In picker/selection
/// lists, pass `padding: EdgeInsets.symmetric(vertical: tokens.spaceSm)` to
/// reach a >= 48 px touch target.
class DesignListTile extends StatelessWidget {
  const DesignListTile({
    this.leading,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.padding,
    this.enabled = true,
    this.selected = false,
    this.semanticLabel,
    super.key,
  });

  final Widget? leading;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry? padding;
  final bool enabled;
  final bool selected;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final titleColor = !enabled
        ? tokens.disabledForeground
        : selected
        ? tokens.primary
        : tokens.textHigh;
    final tile = Padding(
      padding: padding ?? EdgeInsets.zero,
      child: Row(
        children: <Widget>[
          if (leading != null) ...<Widget>[
            leading!,
            SizedBox(width: tokens.spaceMd),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                DesignText(
                  title,
                  style: DesignTextStyle.body,
                  color: titleColor,
                  linkify: false,
                ),
                if (subtitle != null) ...<Widget>[
                  SizedBox(height: tokens.spaceXs),
                  DesignText(
                    subtitle!,
                    style: DesignTextStyle.label,
                    color: enabled ? tokens.textLow : tokens.disabledForeground,
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null)
            Padding(
              padding: EdgeInsets.only(left: tokens.spaceMd),
              child: trailing!,
            ),
        ],
      ),
    );
    if (onTap == null) {
      return Semantics(
        enabled: enabled,
        selected: selected,
        label: semanticLabel,
        child: tile,
      );
    }
    return PressScale(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(tokens.radiusMd),
      semanticLabel: semanticLabel ?? title,
      semanticButton: true,
      semanticSelected: selected,
      child: tile,
    );
  }
}
