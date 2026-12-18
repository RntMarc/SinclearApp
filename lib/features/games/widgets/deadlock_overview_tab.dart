import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_bar_chart.dart';
import '../../../design/widgets/composite/design_donut_chart.dart';
import '../../../design/widgets/composite/design_metric_bar.dart';
import '../../../design/widgets/composite/design_outcome_strip.dart';
import '../../../design/widgets/composite/design_stat_tile.dart';
import '../../../design/widgets/composite/design_tab_bar.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_avatar.dart';
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../models/game_models.dart';
import '../utils/deadlock_analytics.dart';
import '../utils/game_format.dart';
import 'deadlock_progress_tab.dart';
import 'deadlock_rank_card.dart';

enum _DistributionMode { donut, bars }

/// Spieler-Übersicht im neuen Deadlock-Bereich: Rang-Showcase, KPI-Grid,
/// aktuelle Form, Helden-Verteilung (Donut/Balken) und Kampf-Bilanz.
class DeadlockOverviewTab extends StatefulWidget {
  const DeadlockOverviewTab({
    required this.stats,
    required this.summary,
    required this.filteredMatches,
    required this.timezone,
    required this.onOpenHeroes,
    required this.onOpenProgress,
    required this.onOpenMatches,
    this.onOpenMatchDetail,
    super.key,
  });

  final DeadlockStats stats;
  final GameSummary summary;
  final List<DeadlockMatch> filteredMatches;
  final String timezone;
  final VoidCallback onOpenHeroes;
  final VoidCallback onOpenProgress;
  final VoidCallback onOpenMatches;
  final ValueChanged<String>? onOpenMatchDetail;

  @override
  State<DeadlockOverviewTab> createState() => _DeadlockOverviewTabState();
}

class _DeadlockOverviewTabState extends State<DeadlockOverviewTab> {
  _DistributionMode _heroMode = _DistributionMode.donut;
  _DistributionMode _combatMode = _DistributionMode.donut;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        tokens.spaceLg,
        0,
        tokens.spaceLg,
        tokens.spaceXl,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          DeadlockRankShowcaseCard(
            rank: widget.stats.rank,
            timezone: widget.timezone,
            onOpenMatch: widget.onOpenMatchDetail,
          ),
          SizedBox(height: tokens.spaceLg),
          _statGrid(tokens),
          SizedBox(height: tokens.spaceLg),
          _recentFormCard(tokens),
          SizedBox(height: tokens.spaceLg),
          _heroDistributionCard(tokens),
          SizedBox(height: tokens.spaceLg),
          _combatBalanceCard(tokens),
        ],
      ),
    );
  }

  Widget _statGrid(DesignTokens tokens) {
    final s = widget.summary;
    final tiles = <Widget>[
      DesignStatTile(
        label: 'Spiele',
        value: formatInt(s.matches),
        icon: Icons.sports_esports_rounded,
        emphasis: true,
      ),
      DesignStatTile(
        label: 'Winrate',
        value: formatPercent(s.winRate, digits: 1),
        icon: Icons.percent_rounded,
      ),
      DesignStatTile(
        label: 'KDA',
        value: formatDecimal(s.kda, digits: 2),
        icon: Icons.trending_up_rounded,
      ),
      DesignStatTile(
        label: 'Netto-Wert/Min.',
        value: formatInt(s.netWorthPerMin.round()),
        icon: Icons.paid_rounded,
      ),
      DesignStatTile(
        label: 'Schaden/Min.',
        value: formatInt(s.damagePerMin.round()),
        icon: Icons.local_fire_department_rounded,
      ),
      DesignStatTile(
        label: 'Genauigkeit',
        value: s.accuracy > 0 ? formatPercent(s.accuracy) : '–',
        icon: Icons.gps_fixed_rounded,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 560 ? 3 : 2;
        final width =
            (constraints.maxWidth - tokens.spaceSm * (columns - 1)) / columns;
        return Wrap(
          spacing: tokens.spaceSm,
          runSpacing: tokens.spaceSm,
          children: <Widget>[
            for (final tile in tiles) SizedBox(width: width, child: tile),
          ],
        );
      },
    );
  }

  Widget _recentFormCard(DesignTokens tokens) {
    final recent = widget.filteredMatches.take(20).toList(growable: false);
    final wins = recent.where((m) => m.outcome == MatchOutcome.win).length;
    final losses = recent.where((m) => m.outcome == MatchOutcome.loss).length;
    final streak = _streakOf(recent);

    return DesignCard(
      margin: EdgeInsets.zero,
      onTap: widget.onOpenMatches,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Expanded(
                child: DesignText(
                  'Aktuelle Form',
                  style: DesignTextStyle.subtitle,
                ),
              ),
              if (streak != 0)
                Padding(
                  padding: EdgeInsets.only(right: tokens.spaceSm),
                  child: DesignBadge(
                    label: streak > 0
                        ? '$streak ${streak == 1 ? 'Sieg' : 'Siege'}'
                        : '${streak.abs()} ${streak.abs() == 1 ? 'Niederlage' : 'Niederlagen'}',
                    color: streak > 0 ? tokens.success : tokens.danger,
                  ),
                ),
              DesignText(
                'Matches',
                style: DesignTextStyle.label,
                color: tokens.primary,
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: tokens.primary,
              ),
            ],
          ),
          SizedBox(height: tokens.spaceXs),
          DesignText(
            recent.isEmpty
                ? 'Keine Matches für diese Auswahl.'
                : '${recent.length} Matches · $wins Siege · $losses Niederlagen'
                      '${(wins + losses) > 0 ? ' · ${formatPercent(wins / (wins + losses))} Winrate' : ''}',
            style: DesignTextStyle.label,
            color: tokens.textLow,
          ),
          SizedBox(height: tokens.spaceMd),
          DesignOutcomeStrip(
            items: <DesignOutcomeItem>[
              for (final match in recent) _outcomeItem(match),
            ],
          ),
          SizedBox(height: tokens.spaceSm),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: <Widget>[
              GestureDetector(
                onTap: widget.onOpenProgress,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    DesignText(
                      'Verläufe & Heatmap öffnen',
                      style: DesignTextStyle.label,
                      color: tokens.primary,
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 16,
                      color: tokens.primary,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _heroDistributionCard(DesignTokens tokens) {
    final heroes = widget.summary.heroes;
    final top = heroes.take(5).toList(growable: false);
    final restSeconds = heroes
        .skip(5)
        .fold<int>(0, (sum, h) => sum + h.timePlayedSeconds);
    final totalSeconds = widget.summary.totalTimePlayedSeconds;
    final maxSeconds = top.isEmpty
        ? 1
        : math.max(1, top.first.timePlayedSeconds);

    return DesignCard(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: tokens.spaceSm,
            runSpacing: tokens.spaceXs,
            children: <Widget>[
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const DesignText(
                    'Meistgespielte Helden',
                    style: DesignTextStyle.subtitle,
                  ),
                  DesignText(
                    'Gesamtspielzeit ${formatPlayedDuration(totalSeconds)} · '
                    '${heroes.length} Helden',
                    style: DesignTextStyle.label,
                    color: tokens.textLow,
                  ),
                ],
              ),
              _modeToggle(
                tokens,
                mode: _heroMode,
                onChanged: (m) => setState(() => _heroMode = m),
              ),
            ],
          ),
          SizedBox(height: tokens.spaceMd),
          if (top.isEmpty)
            DesignText(
              'Noch keine Helden-Daten.',
              style: DesignTextStyle.label,
              color: tokens.textLow,
            )
          else if (_heroMode == _DistributionMode.donut)
            DesignDonutChart(
              centerTitle: formatPlayedDuration(totalSeconds),
              centerSubtitle: 'Spielzeit',
              slices: <DesignDonutSlice>[
                for (final hero in top)
                  DesignDonutSlice(
                    label: hero.displayName,
                    value: math.max(1, hero.timePlayedSeconds).toDouble(),
                    valueText:
                        '${formatPlayedDuration(hero.timePlayedSeconds)} · '
                        '${formatPercent(hero.winRate)}',
                  ),
                if (restSeconds > 0)
                  DesignDonutSlice(
                    label: 'Weitere (${heroes.length - 5})',
                    value: restSeconds.toDouble(),
                    valueText: formatPlayedDuration(restSeconds),
                  ),
              ],
            )
          else
            for (final hero in top)
              Padding(
                padding: EdgeInsets.only(bottom: tokens.spaceSm),
                child: DesignMetricBar(
                  leading: DesignAvatar(
                    imageUrl: hero.heroIconUrl,
                    name: hero.displayName,
                    size: 20,
                  ),
                  label: hero.displayName,
                  fraction: hero.timePlayedSeconds / maxSeconds,
                  valueText:
                      '${formatPlayedDuration(hero.timePlayedSeconds)} · '
                      '${formatPercent(hero.winRate)}',
                ),
              ),
          if (heroes.isNotEmpty) ...<Widget>[
            SizedBox(height: tokens.spaceXs),
            Align(
              alignment: Alignment.centerRight,
              child: GestureDetector(
                onTap: widget.onOpenHeroes,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    DesignText(
                      'Alle ${heroes.length} Helden ansehen',
                      style: DesignTextStyle.label,
                      color: tokens.primary,
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 16,
                      color: tokens.primary,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _combatBalanceCard(DesignTokens tokens) {
    final s = widget.summary;
    final dmgDealt = s.damagePerMin;
    final dmgTaken = s.damageTakenPerMin;
    final totalDmg = dmgDealt + dmgTaken;
    final ratio = dmgTaken > 0 ? dmgDealt / dmgTaken : 0.0;
    final maxKda = math.max(
      1,
      math.max(s.totalKills, math.max(s.totalDeaths, s.totalAssists)),
    );

    return DesignCard(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: tokens.spaceSm,
            runSpacing: tokens.spaceXs,
            children: <Widget>[
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const DesignText(
                    'Kampf- & Schadensbilanz',
                    style: DesignTextStyle.subtitle,
                  ),
                  DesignText(
                    ratio > 0
                        ? 'Schaden-Ratio ${formatDecimal(ratio, digits: 2)} · '
                              'K/D/A ${formatInt(s.totalKills)} / '
                              '${formatInt(s.totalDeaths)} / '
                              '${formatInt(s.totalAssists)}'
                        : 'K/D/A ${formatInt(s.totalKills)} / '
                              '${formatInt(s.totalDeaths)} / '
                              '${formatInt(s.totalAssists)}',
                    style: DesignTextStyle.label,
                    color: tokens.textLow,
                  ),
                ],
              ),
              _modeToggle(
                tokens,
                mode: _combatMode,
                onChanged: (m) => setState(() => _combatMode = m),
              ),
            ],
          ),
          SizedBox(height: tokens.spaceMd),
          if (totalDmg <= 0)
            DesignText(
              'Keine Schadenswerte vorhanden.',
              style: DesignTextStyle.label,
              color: tokens.textLow,
            )
          else if (_combatMode == _DistributionMode.donut)
            DesignDonutChart(
              centerTitle: formatDecimal(ratio, digits: 2),
              centerSubtitle: 'Ratio',
              slices: <DesignDonutSlice>[
                DesignDonutSlice(
                  label: 'Ausgeteilt/Min.',
                  value: dmgDealt,
                  valueText: formatInt(dmgDealt.round()),
                  color: tokens.success,
                ),
                DesignDonutSlice(
                  label: 'Eingesteckt/Min.',
                  value: dmgTaken,
                  valueText: formatInt(dmgTaken.round()),
                  color: tokens.danger,
                ),
              ],
            )
          else ...<Widget>[
            DesignMetricBar(
              label: 'Schaden ausgeteilt/Min.',
              fraction: totalDmg > 0
                  ? dmgDealt / math.max(dmgDealt, dmgTaken)
                  : 0,
              valueText: formatInt(dmgDealt.round()),
              color: tokens.success,
            ),
            SizedBox(height: tokens.spaceSm),
            DesignMetricBar(
              label: 'Schaden eingesteckt/Min.',
              fraction: totalDmg > 0
                  ? dmgTaken / math.max(dmgDealt, dmgTaken)
                  : 0,
              valueText: formatInt(dmgTaken.round()),
              color: tokens.danger,
            ),
          ],
          SizedBox(height: tokens.spaceMd),
          DesignMetricBar(
            label: 'Kills gesamt',
            fraction: s.totalKills / maxKda,
            valueText:
                '${formatInt(s.totalKills)} (${formatDecimal(s.killsPerMin, digits: 2)}/Min.)',
            color: tokens.primary,
          ),
          SizedBox(height: tokens.spaceXs),
          DesignMetricBar(
            label: 'Assists gesamt',
            fraction: s.totalAssists / maxKda,
            valueText:
                '${formatInt(s.totalAssists)} (${formatDecimal(s.assistsPerMin, digits: 2)}/Min.)',
            color: tokens.success,
          ),
          SizedBox(height: tokens.spaceXs),
          DesignMetricBar(
            label: 'Tode gesamt',
            fraction: s.totalDeaths / maxKda,
            valueText:
                '${formatInt(s.totalDeaths)} (${formatDecimal(s.deathsPerMin, digits: 2)}/Min.)',
            color: tokens.danger,
          ),
        ],
      ),
    );
  }

  Widget _modeToggle(
    DesignTokens tokens, {
    required _DistributionMode mode,
    required ValueChanged<_DistributionMode> onChanged,
  }) {
    return DesignTabBar(
      size: DesignTabBarSize.compact,
      expand: false,
      index: mode == _DistributionMode.donut ? 0 : 1,
      onChanged: (index) => onChanged(
        index == 0 ? _DistributionMode.donut : _DistributionMode.bars,
      ),
      items: const <DesignTabBarItem>[
        DesignTabBarItem(
          icon: Icons.donut_large_rounded,
          label: 'Kreisdiagramm',
          iconOnly: true,
        ),
        DesignTabBarItem(
          icon: Icons.bar_chart_rounded,
          label: 'Balkendiagramm',
          iconOnly: true,
        ),
      ],
    );
  }

  int _streakOf(List<DeadlockMatch> matches) {
    var streak = 0;
    MatchOutcome? first;
    for (final match in matches) {
      final outcome = match.outcome;
      if (outcome != MatchOutcome.win && outcome != MatchOutcome.loss) {
        continue;
      }
      first ??= outcome;
      if (outcome != first) break;
      streak++;
    }
    return first == MatchOutcome.loss ? -streak : streak;
  }

  DesignOutcomeItem _outcomeItem(DeadlockMatch match) {
    final (label, short, tone) = switch (match.outcome) {
      MatchOutcome.win => ('Sieg', 'S', DesignOutcomeTone.positive),
      MatchOutcome.loss => ('Niederlage', 'N', DesignOutcomeTone.negative),
      MatchOutcome.penalized => ('Penalty', 'P', DesignOutcomeTone.neutral),
      MatchOutcome.notScored => (
        'Nicht gewertet',
        '–',
        DesignOutcomeTone.neutral,
      ),
      MatchOutcome.unknown => ('Unbekannt', '?', DesignOutcomeTone.neutral),
    };
    return DesignOutcomeItem(label: label, shortLabel: short, tone: tone);
  }
}

/// Community-Übersicht über alle verknüpften Beyond-Deadlock-Spieler.
class DeadlockCommunityOverviewTab extends StatelessWidget {
  const DeadlockCommunityOverviewTab({
    required this.community,
    required this.timezone,
    required this.onOpenHeroes,
    required this.onOpenRankings,
    super.key,
  });

  final DeadlockCommunitySummary community;
  final String timezone;
  final VoidCallback onOpenHeroes;
  final VoidCallback onOpenRankings;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final topHeroes = community.heroes.take(5).toList(growable: false);
    final maxMatches = topHeroes.isEmpty
        ? 1
        : math.max(1, topHeroes.first.matchesPlayed);
    final tierEntries = community.rankTierCounts.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));

    return Padding(
      padding: EdgeInsets.fromLTRB(
        tokens.spaceLg,
        0,
        tokens.spaceLg,
        tokens.spaceXl,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 560 ? 3 : 2;
              final width =
                  (constraints.maxWidth - tokens.spaceSm * (columns - 1)) /
                  columns;
              final tiles = <Widget>[
                DesignStatTile(
                  label: 'Spieler',
                  value: formatInt(community.playerCount),
                  icon: Icons.group_rounded,
                  emphasis: true,
                ),
                DesignStatTile(
                  label: 'Spiele gesamt',
                  value: formatInt(community.totalMatches),
                  icon: Icons.sports_esports_rounded,
                ),
                DesignStatTile(
                  label: 'Ø-Winrate',
                  value: formatPercent(community.winRate, digits: 1),
                  icon: Icons.percent_rounded,
                ),
                DesignStatTile(
                  label: 'Ø-Rang',
                  value: community.averageRankLabel,
                  icon: Icons.military_tech_rounded,
                ),
                DesignStatTile(
                  label: 'Ø-KDA',
                  value: formatDecimal(community.averageKda, digits: 2),
                  icon: Icons.trending_up_rounded,
                ),
                DesignStatTile(
                  label: 'Spielzeit',
                  value: formatPlayedDuration(community.totalTimePlayedSeconds),
                  icon: Icons.schedule_rounded,
                ),
              ];
              return Wrap(
                spacing: tokens.spaceSm,
                runSpacing: tokens.spaceSm,
                children: <Widget>[
                  for (final tile in tiles) SizedBox(width: width, child: tile),
                ],
              );
            },
          ),
          SizedBox(height: tokens.spaceLg),
          DeadlockActivityCard(
            title: 'Community-Aktivität',
            matches: community.deduplicatedMatches,
            timezone: timezone,
          ),
          if (tierEntries.isNotEmpty) ...<Widget>[
            SizedBox(height: tokens.spaceLg),
            DesignCard(
              margin: EdgeInsets.zero,
              onTap: onOpenRankings,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      const Expanded(
                        child: DesignText(
                          'Rang-Verteilung',
                          style: DesignTextStyle.subtitle,
                        ),
                      ),
                      DesignText(
                        'Rangliste',
                        style: DesignTextStyle.label,
                        color: tokens.primary,
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: tokens.primary,
                      ),
                    ],
                  ),
                  SizedBox(height: tokens.spaceMd),
                  DesignBarChart(
                    height: 140,
                    bars: <DesignBar>[
                      for (final entry in tierEntries)
                        DesignBar(
                          value: entry.value.toDouble(),
                          label: rankNameForTier(entry.key),
                          semanticLabel:
                              '${rankNameForTier(entry.key)}: ${entry.value} Spieler',
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          SizedBox(height: tokens.spaceLg),
          DesignCard(
            margin: EdgeInsets.zero,
            onTap: onOpenHeroes,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    const Expanded(
                      child: DesignText(
                        'Beyond-Meta: Top-Helden',
                        style: DesignTextStyle.subtitle,
                      ),
                    ),
                    DesignText(
                      'alle ansehen',
                      style: DesignTextStyle.label,
                      color: tokens.primary,
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: tokens.primary,
                    ),
                  ],
                ),
                SizedBox(height: tokens.spaceMd),
                if (topHeroes.isEmpty)
                  DesignText(
                    'Noch keine Helden-Daten in der Community.',
                    style: DesignTextStyle.label,
                    color: tokens.textLow,
                  )
                else
                  for (final hero in topHeroes)
                    Padding(
                      padding: EdgeInsets.only(bottom: tokens.spaceSm),
                      child: DesignMetricBar(
                        leading: DesignAvatar(
                          imageUrl: hero.iconUrl,
                          name: hero.displayName,
                          size: 20,
                        ),
                        label: hero.displayName,
                        fraction: hero.matchesPlayed / maxMatches,
                        valueText:
                            '${hero.matchesPlayed} M · '
                            '${formatPercent(hero.winRate)}',
                      ),
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
