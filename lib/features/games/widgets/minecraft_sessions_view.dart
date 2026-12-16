import 'package:material_ui/material_ui.dart';

import '../../../core/utils/date_utils.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_metric_bar.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../models/minecraft_telemetry.dart';
import '../utils/game_format.dart';

/// Sessions-Unterseite: zeigt die letzten abgeschlossenen Playsessions mit
/// Dauer und Delta-Zählern.
class MinecraftSessionsView extends StatelessWidget {
  const MinecraftSessionsView({
    required this.sessions,
    required this.timezone,
    this.isLoading = false,
    super.key,
  });

  final List<MinecraftSession> sessions;
  final String timezone;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    if (isLoading) {
      return Padding(
        padding: EdgeInsets.fromLTRB(
          tokens.spaceLg,
          0,
          tokens.spaceLg,
          tokens.spaceLg,
        ),
        child: Center(child: CircularProgressIndicator(color: tokens.primary)),
      );
    }

    if (sessions.isEmpty) {
      return Padding(
        padding: EdgeInsets.fromLTRB(
          tokens.spaceLg,
          0,
          tokens.spaceLg,
          tokens.spaceLg,
        ),
        child: DesignCard(
          margin: EdgeInsets.zero,
          child: DesignText(
            'Noch keine abgeschlossenen Sessions. Sessions erscheinen, '
            'sobald ein Spieler den Server verlässt oder der Server '
            'gestoppt wird.',
            style: DesignTextStyle.body,
            color: tokens.textLow,
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: EdgeInsets.fromLTRB(
            tokens.spaceLg,
            0,
            tokens.spaceLg,
            tokens.spaceMd,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              DesignText(
                'Die letzten ${sessions.length} abgeschlossenen '
                '${sessions.length == 1 ? 'Session' : 'Sessions'}',
                style: DesignTextStyle.subtitle,
              ),
              SizedBox(height: tokens.spaceXs),
              DesignText(
                'Zuletzt online: '
                '${formatDateTimeInZone(parseApiInstant(sessions.first.endedAt), timezone)}',
                style: DesignTextStyle.label,
                color: tokens.textLow,
              ),
            ],
          ),
        ),
        for (final (index, session) in sessions.indexed) ...<Widget>[
          if (index > 0) SizedBox(height: tokens.spaceMd),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: tokens.spaceLg),
            child: _SessionCard(session: session, timezone: timezone),
          ),
        ],
        SizedBox(height: tokens.spaceLg),
      ],
    );
  }
}

class _SessionCard extends StatefulWidget {
  const _SessionCard({required this.session, required this.timezone});

  final MinecraftSession session;
  final String timezone;

  @override
  State<_SessionCard> createState() => _SessionCardState();
}

class _SessionCardState extends State<_SessionCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final session = widget.session;
    final ended = parseApiInstant(session.endedAt);
    final started = parseApiInstant(session.startedAt);
    final entries = session.statEntries;
    final top = session.topEntries(limit: 3);
    final maxValue = top.isEmpty ? 0 : top.first.value;
    final visible = _expanded ? entries : top;

    return DesignCard(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          DesignText(
            formatDateTimeInZone(ended, widget.timezone),
            style: DesignTextStyle.subtitle,
          ),
          SizedBox(height: tokens.spaceXs),
          DesignText(
            '${formatTicksAsDuration(session.durationTicks)} · '
            '${session.serverId}${session.world.isEmpty ? '' : ' · ${session.world}'}',
            style: DesignTextStyle.label,
            color: tokens.textLow,
          ),
          SizedBox(height: tokens.spaceXs),
          DesignText(
            '${formatTimeInZone(started, widget.timezone)} – '
            '${formatTimeInZone(ended, widget.timezone)}',
            style: DesignTextStyle.label,
            color: tokens.textLow,
          ),
          SizedBox(height: tokens.spaceMd),
          if (visible.isEmpty)
            DesignText(
              'Keine Zähleränderungen in dieser Session.',
              style: DesignTextStyle.label,
              color: tokens.textLow,
            )
          else
            for (final entry in visible)
              Padding(
                padding: EdgeInsets.only(bottom: tokens.spaceSm),
                child: DesignMetricBar(
                  label: minecraftStatLabel(entry.stat),
                  fraction: _expanded
                      ? (entries.isEmpty || entries.first.value == 0
                            ? 0
                            : entry.value / entries.first.value)
                      : (maxValue == 0 ? 0 : entry.value / maxValue),
                  valueText: formatMinecraftStatValue(
                    entry.category,
                    entry.stat,
                    entry.value,
                  ),
                ),
              ),
          if (entries.length > top.length) ...<Widget>[
            SizedBox(height: tokens.spaceXs),
            DesignButton(
              label: _expanded
                  ? 'Weniger anzeigen'
                  : 'Alle Änderungen anzeigen',
              variant: DesignButtonVariant.text,
              onPressed: () => setState(() => _expanded = !_expanded),
            ),
          ],
        ],
      ),
    );
  }
}
