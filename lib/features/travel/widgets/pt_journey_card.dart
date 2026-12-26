import 'package:material_ui/material_ui.dart';
import '../../../core/di/app_scope.dart';
import '../../../core/utils/date_utils.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../models/pt_models.dart';

/// Kompakte Übersichtskarte für eine gespeicherte ÖPNV-Verbindung.
class PtJourneyCard extends StatelessWidget {
  const PtJourneyCard({required this.journey, this.onTap, super.key});

  final PtSavedJourney journey;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final mode = journey.legs.isNotEmpty ? journey.legs.first.mode : 'RAIL';
    final tzName = AppScope.maybeOf(context)?.timeZones.effective;
    final departureLabel = tzName != null
        ? formatDateTimeInZone(journey.departureTime, tzName)
        : formatDateTime(journey.departureTime);
    final transfersLabel = journey.transfers > 0
        ? ' \u2022 ${journey.transfers} Umstieg'
              '${journey.transfers == 1 ? '' : 'e'}'
        : '';

    return DesignCard(
      margin: EdgeInsets.fromLTRB(
        tokens.spaceLg,
        0,
        tokens.spaceLg,
        tokens.spaceMd,
      ),
      padding: EdgeInsets.all(tokens.spaceMd),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: tokens.surfaceVariant,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Icon(ptModeIcon(mode), color: tokens.primary, size: 20),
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
                  '$departureLabel \u2022 '
                  '${formatPtDuration(journey.duration)}$transfersLabel',
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.only(left: tokens.spaceMd),
            child: Icon(Icons.chevron_right_rounded, color: tokens.textLow),
          ),
        ],
      ),
    );
  }
}
