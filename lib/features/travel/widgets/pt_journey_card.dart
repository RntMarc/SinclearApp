import 'package:material_ui/material_ui.dart';
import '../../../core/di/app_scope.dart';
import '../../../core/utils/date_utils.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_avatar.dart';
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../models/pt_models.dart';

/// Übersichtskarte für eine gespeicherte ÖPNV-Verbindung.
///
/// Zeigt Strecke, Abfahrts-/Ankunftszeit in der effektiven Nutzer-Zeitzone,
/// Linien-Badges, Echtzeit-Hinweise (Verspätung/Ausfall), optionale
/// Reise-Kennzeichnung sowie Mitfahrer-Avatare.
class PtJourneyCard extends StatelessWidget {
  const PtJourneyCard({
    required this.journey,
    this.onTap,
    this.margin = EdgeInsets.zero,
    this.showTripBadge = true,
    this.showParticipationBadge = false,
    this.currentUserId,
    super.key,
  });

  final PtSavedJourney journey;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry margin;
  final bool showTripBadge;
  final bool showParticipationBadge;
  final String? currentUserId;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final tzName = AppScope.maybeOf(context)?.timeZones.effective;
    final timeLabel = _formatTimeRange(tzName);
    final transfersLabel = journey.transfers > 0
        ? ' \u2022 ${journey.transfers} Umstieg'
              '${journey.transfers == 1 ? '' : 'e'}'
        : ' \u2022 Direkt';

    final transitLegs = journey.transitLegs;
    const maxLinesShown = 4;
    final visibleLegs = transitLegs.take(maxLinesShown).toList();
    final extraLegCount = transitLegs.length - visibleLegs.length;

    final badges = <Widget>[
      if (journey.hasCancellation)
        DesignBadge(label: 'Ausgefallen', color: tokens.danger)
      else if (journey.maxDelayMinutes > 0)
        DesignBadge(
          label: '+${journey.maxDelayMinutes} Min.',
          color: tokens.warning,
        ),
      for (final leg in visibleLegs)
        DesignBadge(
          label: leg.lineName ?? ptModeLabel(leg.mode),
          color: tokens.surfaceVariant,
        ),
      if (extraLegCount > 0)
        DesignBadge(label: '+$extraLegCount', color: tokens.surfaceVariant),
      if (showTripBadge && journey.tripId != null)
        DesignBadge(
          label: journey.tripName?.isNotEmpty == true
              ? journey.tripName!
              : 'Reise',
          color: tokens.primary,
        ),
      if (showParticipationBadge && journey.hasParticipant(currentUserId))
        DesignBadge(label: 'Dabei', color: tokens.success),
    ];

    return DesignCard(
      margin: margin,
      padding: EdgeInsets.all(tokens.spaceMd),
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: tokens.surfaceVariant,
              borderRadius: BorderRadius.circular(tokens.radiusPill),
            ),
            child: Icon(
              ptModeIcon(journey.primaryMode),
              color: tokens.primary,
              size: 20,
            ),
          ),
          SizedBox(width: tokens.spaceMd),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DesignText(
                  '${journey.fromStationName} \u2192 ${journey.toStationName}',
                  style: DesignTextStyle.body,
                  color: tokens.textHigh,
                  linkify: false,
                ),
                SizedBox(height: tokens.spaceXs),
                DesignText(
                  '$timeLabel \u2022 '
                  '${formatPtDuration(journey.duration)}$transfersLabel',
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                ),
                if (badges.isNotEmpty) ...[
                  SizedBox(height: tokens.spaceSm),
                  Wrap(
                    spacing: tokens.spaceXs,
                    runSpacing: tokens.spaceXs,
                    children: badges,
                  ),
                ],
                if (journey.participants.isNotEmpty) ...[
                  SizedBox(height: tokens.spaceSm),
                  _ParticipantsPreview(participants: journey.participants),
                ],
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.only(left: tokens.spaceSm),
            child: Icon(Icons.chevron_right_rounded, color: tokens.textLow),
          ),
        ],
      ),
    );
  }

  String _formatTimeRange(String? tzName) {
    if (tzName != null) {
      final depWall = instantToWallTime(journey.departureTime, tzName);
      final arrWall = instantToWallTime(journey.arrivalTime, tzName);
      final sameDay =
          depWall.year == arrWall.year &&
          depWall.month == arrWall.month &&
          depWall.day == arrWall.day;
      final dep = formatDateTimeInZone(journey.departureTime, tzName);
      final arr = sameDay
          ? formatTimeInZone(journey.arrivalTime, tzName)
          : formatDateTimeInZone(journey.arrivalTime, tzName);
      return '$dep \u2013 $arr';
    }
    return '${formatDateTime(journey.departureTime)} '
        '\u2013 ${formatTime(journey.arrivalTime)}';
  }
}

class _ParticipantsPreview extends StatelessWidget {
  const _ParticipantsPreview({required this.participants});

  final List<UserBrief> participants;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    const maxAvatars = 4;
    final shown = participants.take(maxAvatars).toList();
    final remaining = participants.length - shown.length;
    final names = shown.map((p) => p.displayName).join(', ');
    final label = remaining > 0 ? '$names +$remaining' : names;

    return Row(
      children: [
        for (final (i, p) in shown.indexed) ...[
          if (i > 0) SizedBox(width: tokens.spaceXs),
          DesignAvatar(imageUrl: p.image, name: p.displayName, size: 22),
        ],
        SizedBox(width: tokens.spaceSm),
        Expanded(
          child: DesignText(
            label,
            style: DesignTextStyle.label,
            color: tokens.textLow,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
