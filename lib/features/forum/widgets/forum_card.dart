import 'package:material_ui/material_ui.dart';
import '../../../design/widgets/primitives/design_adaptive_image.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../models/forum_models.dart';

class ForumCard extends StatelessWidget {
  final Forum forum;
  final VoidCallback onTap;

  /// Kennzeichnet ungelesene Aktivität in diesem Forum mit einem
  /// pulsierenden Karten-Glow.
  final bool hasUnread;

  const ForumCard({
    super.key,
    required this.forum,
    required this.onTap,
    this.hasUnread = false,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return DesignCard(
      onTap: onTap,
      margin: EdgeInsets.zero,
      padding: EdgeInsets.all(tokens.spaceLg),
      pulseColor: hasUnread ? tokens.accentA : null,
      child: Row(
        children: [
          DesignAdaptiveImage(
            source: forum.image,
            width: 56,
            height: 56,
            fit: BoxFit.cover,
            enableHd: false,
            borderRadius: BorderRadius.circular(tokens.radiusSm),
            placeholder: _fallbackIcon(tokens),
          ),
          SizedBox(width: tokens.spaceLg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DesignText(
                  forum.name,
                  style: DesignTextStyle.subtitle,
                  color: tokens.textHigh,
                ),
                if (forum.description != null &&
                    forum.description!.isNotEmpty) ...[
                  SizedBox(height: tokens.spaceXs),
                  DesignText(
                    forum.description!,
                    style: DesignTextStyle.label,
                    color: tokens.textLow,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          SizedBox(width: tokens.spaceMd),
          Column(
            children: [
              Icon(Icons.people_rounded, size: 18, color: tokens.textLow),
              const SizedBox(height: 2),
              DesignText(
                '${forum.memberCount}',
                style: DesignTextStyle.label,
                color: tokens.textLow,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _fallbackIcon(DesignTokens tokens) {
    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        color: tokens.primary.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(tokens.radiusSm),
      ),
      child: Icon(Icons.forum_rounded, color: tokens.primary),
    );
  }
}
