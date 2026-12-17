import 'package:material_ui/material_ui.dart';

import '../../../core/utils/date_utils.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_avatar.dart';
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/press_scale.dart';
import '../models/game_models.dart';

/// Rang-Showcase-Karte mit großem Badge-Icon, Subrank-Pips, 12-stufiger
/// Tier-Leiter (Obscurus → Eternus) und Link zum letzten gewerteten Match.
class DeadlockRankShowcaseCard extends StatelessWidget {
  const DeadlockRankShowcaseCard({
    required this.rank,
    required this.timezone,
    this.onOpenMatch,
    super.key,
  });

  final DeadlockRank? rank;
  final String timezone;
  final ValueChanged<String>? onOpenMatch;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final tier = rank?.tier ?? 0;
    final subrank = rank?.subrank ?? 0;
    final label = rank?.label ?? 'Unkalibriert';
    final lastMatchId = rank?.lastMatchId;
    final lastMatchStartAt = rank?.lastMatchStartAt;

    return DesignCard(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              _rankBadgeArt(tokens),
              SizedBox(width: tokens.spaceMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    DesignText(
                      'Aktueller Rang',
                      style: DesignTextStyle.label,
                      color: tokens.textLow,
                    ),
                    SizedBox(height: tokens.spaceXs),
                    DesignText(
                      label,
                      style: DesignTextStyle.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (tier > 0) ...<Widget>[
                      SizedBox(height: tokens.spaceXs),
                      _subrankPips(tokens, subrank),
                    ] else ...<Widget>[
                      SizedBox(height: tokens.spaceXs),
                      DesignText(
                        'Noch keine gewertete Einstufung im Cache.',
                        style: DesignTextStyle.label,
                        color: tokens.textLow,
                      ),
                    ],
                  ],
                ),
              ),
              if (tier > 0)
                DesignBadge(label: 'Tier $tier/11', color: tokens.primary),
            ],
          ),
          SizedBox(height: tokens.spaceMd),
          _tierLadder(tokens, tier),
          if (lastMatchStartAt != null) ...<Widget>[
            SizedBox(height: tokens.spaceMd),
            _lastRankedFooter(tokens, lastMatchStartAt, lastMatchId),
          ],
        ],
      ),
    );
  }

  Widget _rankBadgeArt(DesignTokens tokens) {
    final iconUrl = rank?.iconUrl;
    if (iconUrl != null && iconUrl.isNotEmpty) {
      return Container(
        width: 56,
        height: 56,
        padding: EdgeInsets.all(tokens.spaceXs),
        decoration: BoxDecoration(
          color: tokens.primary.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(tokens.radiusMd),
          border: Border.all(color: tokens.primary.withValues(alpha: 0.28)),
        ),
        child: DesignAvatar(
          imageUrl: iconUrl,
          name: rank?.label ?? 'Rang',
          size: 46,
        ),
      );
    }
    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        color: tokens.primary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(tokens.radiusMd),
        border: Border.all(color: tokens.primary.withValues(alpha: 0.25)),
      ),
      child: Icon(Icons.military_tech_rounded, size: 30, color: tokens.primary),
    );
  }

  Widget _subrankPips(DesignTokens tokens, int subrank) {
    return Row(
      children: <Widget>[
        for (var step = 1; step <= 6; step++) ...<Widget>[
          if (step > 1) SizedBox(width: tokens.spaceXs),
          Expanded(
            child: Container(
              height: 6,
              decoration: BoxDecoration(
                color: step <= subrank
                    ? tokens.primary
                    : tokens.surfaceVariant.withValues(alpha: 0.8),
                borderRadius: BorderRadius.circular(tokens.radiusPill),
              ),
            ),
          ),
        ],
        SizedBox(width: tokens.spaceSm),
        DesignText(
          romanNumeral(subrank) ?? '–',
          style: DesignTextStyle.label,
          color: tokens.textLow,
        ),
      ],
    );
  }

  Widget _tierLadder(DesignTokens tokens, int currentTier) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: DesignText(
                'Rang-Leiter',
                style: DesignTextStyle.label,
                color: tokens.textLow,
              ),
            ),
            DesignText(
              'Obscurus → Eternus',
              style: DesignTextStyle.label,
              color: tokens.textLow,
            ),
          ],
        ),
        SizedBox(height: tokens.spaceXs),
        Row(
          children: <Widget>[
            for (var i = 0; i < deadlockRankTiers.length; i++) ...<Widget>[
              if (i > 0) const SizedBox(width: 3),
              Expanded(
                child: Tooltip(
                  message: deadlockRankTiers[i],
                  child: Container(
                    height: i == currentTier ? 12 : 8,
                    decoration: BoxDecoration(
                      color: i == currentTier
                          ? tokens.primary
                          : (i < currentTier && currentTier > 0)
                          ? tokens.primary.withValues(alpha: 0.42)
                          : tokens.surfaceVariant.withValues(alpha: 0.75),
                      borderRadius: BorderRadius.circular(tokens.radiusPill),
                      boxShadow: i == currentTier ? tokens.glowShadow : null,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _lastRankedFooter(
    DesignTokens tokens,
    String lastMatchStartAt,
    String? lastMatchId,
  ) {
    final canOpen =
        onOpenMatch != null && lastMatchId != null && lastMatchId.isNotEmpty;
    final content = Row(
      children: <Widget>[
        Icon(Icons.schedule_rounded, size: 15, color: tokens.textLow),
        SizedBox(width: tokens.spaceXs),
        Expanded(
          child: DesignText(
            'Letztes gewertetes Match: '
            '${formatDateTimeInZone(parseApiInstant(lastMatchStartAt), timezone)}',
            style: DesignTextStyle.label,
            color: tokens.textLow,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (canOpen) ...<Widget>[
          DesignText(
            'Details',
            style: DesignTextStyle.label,
            color: tokens.primary,
          ),
          Icon(Icons.chevron_right_rounded, size: 16, color: tokens.primary),
        ],
      ],
    );

    if (!canOpen) return content;
    return PressScale(
      onTap: () => onOpenMatch!(lastMatchId),
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: tokens.spaceXs),
        child: content,
      ),
    );
  }
}
