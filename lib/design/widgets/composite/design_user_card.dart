import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';
import '../../theme/design_theme.dart';
import '../foundation/design_text.dart';
import '../primitives/design_avatar.dart';
import '../primitives/design_badge.dart';
import '../primitives/design_card.dart';
import '../primitives/design_icon_button.dart';

/// A person/contact row built entirely from catalog primitives.
///
/// Composes [DesignCard], [DesignAvatar], [DesignText] (`subtitle` per
/// `DESIGN.md` card typography rule) and [DesignBadge]. Pass `compact: true`
/// for an inline avatar+name row without card chrome (e.g. inside trip cards).
class DesignUserCard extends StatelessWidget {
  const DesignUserCard({
    this.imageUrl,
    required this.name,
    this.userId,
    this.subtitle,
    this.isSelf = false,
    this.isCloseFriend = false,
    this.onToggleCloseFriend,
    this.onTap,
    this.compact = false,
    this.avatarSize,
    super.key,
  });

  final String? imageUrl;
  final String name;
  final String? userId;
  final String? subtitle;
  final bool isSelf;
  final bool isCloseFriend;
  final VoidCallback? onToggleCloseFriend;
  final VoidCallback? onTap;

  /// Renders a bare inline row (avatar + name) without card chrome.
  final bool compact;

  /// Overrides the default avatar diameter (`32` compact, `48` card).
  final double? avatarSize;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    if (compact) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          DesignAvatar(
            imageUrl: imageUrl,
            name: name,
            userId: userId,
            size: avatarSize ?? 32,
          ),
          SizedBox(width: tokens.spaceSm),
          Flexible(
            child: DesignText(
              name,
              style: DesignTextStyle.body,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              linkify: false,
            ),
          ),
        ],
      );
    }

    return DesignCard(
      onTap: onTap,
      margin: EdgeInsets.zero,
      padding: EdgeInsets.symmetric(
        horizontal: tokens.spaceLg,
        vertical: tokens.spaceMd,
      ),
      child: Row(
        children: <Widget>[
          DesignAvatar(
            imageUrl: imageUrl,
            name: name,
            userId: userId,
            size: avatarSize ?? 48,
          ),
          SizedBox(width: tokens.spaceLg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: tokens.spaceSm,
                  runSpacing: tokens.spaceXs,
                  children: <Widget>[
                    DesignText(
                      name,
                      style: DesignTextStyle.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (isSelf) const DesignBadge(label: 'Das bist du'),
                  ],
                ),
                if (subtitle != null)
                  DesignText(
                    subtitle!,
                    style: DesignTextStyle.label,
                    color: tokens.textLow,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          if (onToggleCloseFriend != null)
            DesignIconButton(
              icon: isCloseFriend
                  ? Icons.star_rounded
                  : Icons.star_border_rounded,
              tinted: isCloseFriend,
              semanticLabel: isCloseFriend
                  ? 'Enge Freundschaft entfernen'
                  : 'Als engen Freund markieren',
              onPressed: onToggleCloseFriend,
            ),
        ],
      ),
    );
  }
}
