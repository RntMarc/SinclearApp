import 'package:material_ui/material_ui.dart';

import '../../../core/utils/date_utils.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../models/game_models.dart';
import '../models/minecraft_telemetry.dart';
import '../utils/game_format.dart';
import 'minecraft_overview_tab.dart';

/// Minecraft-Übersicht als Hub: vier anklickbare Karten mit Zusammenfassungen
/// (Sessions, Erfolge, Statistiken, Server) plus die bisherige Kennzahlen- und
/// Top-Listen-Übersicht.
class MinecraftHubTab extends StatelessWidget {
  const MinecraftHubTab({
    required this.data,
    required this.timezone,
    required this.sessions,
    required this.advancements,
    required this.translations,
    required this.onOpenSessions,
    required this.onOpenAchievements,
    required this.onOpenStats,
    required this.onOpenServers,
    this.footerLabel,
    super.key,
  });

  final MinecraftStats data;
  final String timezone;
  final List<MinecraftSession> sessions;
  final MinecraftPlayerAdvancements? advancements;
  final Map<String, String> translations;
  final VoidCallback onOpenSessions;
  final VoidCallback onOpenAchievements;
  final VoidCallback onOpenStats;
  final VoidCallback onOpenServers;
  final String? footerLabel;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final latest = sessions.isEmpty ? null : sessions.first;
    final latestTop =
        latest?.topEntries(limit: 1) ?? const <MinecraftStatEntry>[];

    final sessionsSummary = latest == null
        ? 'Noch keine abgeschlossenen Sessions'
        : '${formatTicksAsDuration(latest.durationTicks)} · '
              '${formatDateTimeInZone(parseApiInstant(latest.endedAt), timezone)}'
              '${latestTop.isEmpty ? '' : '\n${minecraftStatLabel(latestTop.first.stat)}: ${formatMinecraftStatValue(latestTop.first.category, latestTop.first.stat, latestTop.first.value)}'}';

    final summary = advancements?.summary;
    final advancementTotal = summary?.total ?? 0;
    final advancementCompleted = summary?.completed ?? 0;
    final advancementSummary = advancementTotal == 0
        ? 'Noch keine Erfolgsdaten'
        : '$advancementCompleted von $advancementTotal erledigt';

    final serverCount = data.serverIds.length;
    final serverSummary = serverCount == 0
        ? 'Keine Serverdaten'
        : '$serverCount ${serverCount == 1 ? 'Server' : 'Server'} · '
              '${formatInt(data.blocksMined)} Blöcke abgebaut';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SizedBox(height: tokens.spaceMd),
        _HubCard(
          icon: Icons.history_rounded,
          title: 'Sessions',
          summary: sessionsSummary,
          onTap: onOpenSessions,
        ),
        SizedBox(height: tokens.spaceMd),
        _HubCard(
          icon: Icons.emoji_events_rounded,
          title: 'Erfolge',
          summary: advancementSummary,
          onTap: onOpenAchievements,
        ),
        SizedBox(height: tokens.spaceMd),
        _HubCard(
          icon: Icons.insights_rounded,
          title: 'Statistiken',
          summary:
              '${formatTicksAsDuration(data.playTimeTicks)} Spielzeit · '
              '${formatInt(data.mobKills)} Mobs · ${formatInt(data.deaths)} Tode',
          onTap: onOpenStats,
        ),
        SizedBox(height: tokens.spaceMd),
        _HubCard(
          icon: Icons.dns_rounded,
          title: 'Server',
          summary: serverSummary,
          onTap: onOpenServers,
        ),
        SizedBox(height: tokens.spaceLg),
        MinecraftOverviewTab(
          data: data,
          timezone: timezone,
          footerLabel: footerLabel,
        ),
      ],
    );
  }
}

class _HubCard extends StatelessWidget {
  const _HubCard({
    required this.icon,
    required this.title,
    required this.summary,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String summary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return DesignCard(
      onTap: onTap,
      child: Row(
        children: <Widget>[
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: tokens.primary.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(tokens.radiusMd),
            ),
            child: Icon(icon, size: 22, color: tokens.primary),
          ),
          SizedBox(width: tokens.spaceMd),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                DesignText(title, style: DesignTextStyle.subtitle),
                SizedBox(height: tokens.spaceXs),
                DesignText(
                  summary,
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                ),
              ],
            ),
          ),
          SizedBox(width: tokens.spaceSm),
          Icon(Icons.chevron_right_rounded, color: tokens.textLow),
        ],
      ),
    );
  }
}
