import 'package:material_ui/material_ui.dart';

import '../../../core/utils/date_utils.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_tab_bar.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_avatar.dart';
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_divider.dart';
import '../../../design/widgets/primitives/design_progress_bar.dart';
import '../../../design/widgets/primitives/press_scale.dart';
import '../models/game_models.dart';
import '../utils/game_format.dart';

/// Übersicht-Tab für Rainbow Six Siege: Aktueller Rang, Gesamt-KPIs,
/// Ranked-Sessions der Saison, Saison-Verlauf sowie Top-Operatoren & -Maps.
class SiegeOverviewTab extends StatelessWidget {
  const SiegeOverviewTab({
    required this.stats,
    required this.onOpenOperators,
    required this.onOpenMaps,
    required this.onOpenMatches,
    super.key,
  });

  final SiegeStats stats;
  final VoidCallback onOpenOperators;
  final VoidCallback onOpenMaps;
  final VoidCallback onOpenMatches;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final overall = stats.overall;
    final hsRate = overall.headshotRate ?? stats.headshotRate;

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
          _SiegeRankCard(
            rank: stats.rank,
            rankedSolo: stats.rankedSolo,
            level: stats.level,
            headshotRate: hsRate,
            season: stats.currentSeason,
          ),
          SizedBox(height: tokens.spaceMd),
          DesignCard(
            margin: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const DesignText(
                  'Gesamtstatistik',
                  style: DesignTextStyle.subtitle,
                ),
                SizedBox(height: tokens.spaceMd),
                _KpiGrid(
                  items: <({String label, String value})>[
                    (label: 'Matches', value: formatInt(overall.matches)),
                    (label: 'Winrate', value: formatPercent(overall.winRate)),
                    (label: 'K/D', value: formatDecimal(overall.kd, digits: 2)),
                    (
                      label: 'KDA',
                      value: formatDecimal(overall.kda, digits: 2),
                    ),
                    (label: 'Headshots', value: formatPercent(hsRate)),
                    (
                      label: 'Kills/Match',
                      value: formatDecimal(overall.killsPerMatch, digits: 1),
                    ),
                  ],
                ),
                SizedBox(height: tokens.spaceSm),
                DesignText(
                  '${formatInt(overall.wins)} Siege · '
                  '${formatInt(overall.losses)} Niederlagen · '
                  '${formatInt(overall.kills)} Kills / '
                  '${formatInt(overall.deaths)} Tode',
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                ),
              ],
            ),
          ),
          if (stats.sessions.isNotEmpty) ...<Widget>[
            SizedBox(height: tokens.spaceMd),
            _SiegeSessionsCard(sessions: stats.sessions),
          ],
          if (stats.seasons.isNotEmpty) ...<Widget>[
            SizedBox(height: tokens.spaceMd),
            _SiegeSeasonsCard(seasons: stats.seasons),
          ],
          if (stats.operators.isNotEmpty) ...<Widget>[
            SizedBox(height: tokens.spaceMd),
            DesignCard(
              margin: EdgeInsets.zero,
              onTap: onOpenOperators,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      const Expanded(
                        child: DesignText(
                          'Top-Operatoren',
                          style: DesignTextStyle.subtitle,
                        ),
                      ),
                      Icon(Icons.chevron_right_rounded, color: tokens.textLow),
                    ],
                  ),
                  SizedBox(height: tokens.spaceSm),
                  for (final (i, op) in stats.operators.take(3).indexed) ...[
                    if (i > 0) const DesignDivider(),
                    _CompactStatRow(
                      title: op.operatorName,
                      subtitle:
                          '${op.roundsPlayed} Runden · ${op.sideName ?? ''}',
                      trailing:
                          '${formatDecimal(op.kd, digits: 2)} K/D · '
                          '${formatPercent(op.winRate)}',
                      accent: parseSiegeHexColor(op.color),
                    ),
                  ],
                ],
              ),
            ),
          ],
          if (stats.maps.isNotEmpty) ...<Widget>[
            SizedBox(height: tokens.spaceMd),
            DesignCard(
              margin: EdgeInsets.zero,
              onTap: onOpenMaps,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      const Expanded(
                        child: DesignText(
                          'Top-Maps',
                          style: DesignTextStyle.subtitle,
                        ),
                      ),
                      Icon(Icons.chevron_right_rounded, color: tokens.textLow),
                    ],
                  ),
                  SizedBox(height: tokens.spaceSm),
                  for (final (i, map) in stats.maps.take(3).indexed) ...[
                    if (i > 0) const DesignDivider(),
                    _CompactStatRow(
                      title: map.mapName,
                      subtitle:
                          '${map.matchesPlayed} Matches · '
                          '${map.wins}S / ${map.losses}N',
                      trailing:
                          '${formatPercent(map.winRate)} · '
                          '${formatDecimal(map.kd, digits: 2)} K/D',
                    ),
                  ],
                ],
              ),
            ),
          ],
          if (stats.matchHistory.isNotEmpty) ...<Widget>[
            SizedBox(height: tokens.spaceMd),
            DesignCard(
              margin: EdgeInsets.zero,
              onTap: onOpenMatches,
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        const DesignText(
                          'Letzte Matches',
                          style: DesignTextStyle.subtitle,
                        ),
                        SizedBox(height: tokens.spaceXs),
                        DesignText(
                          '${stats.matchHistory.length} Matches im Verlauf gespeichert',
                          style: DesignTextStyle.label,
                          color: tokens.textLow,
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: tokens.textLow),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SiegeRankCard extends StatelessWidget {
  const _SiegeRankCard({
    required this.rank,
    required this.rankedSolo,
    required this.level,
    required this.headshotRate,
    required this.season,
  });

  final SiegeRank? rank;
  final SiegeRank? rankedSolo;
  final int level;
  final double headshotRate;
  final SiegeSeasonInfo? season;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final tierColor = parseSiegeHexColor(rank?.tierColor) ?? tokens.primary;
    final progress = rank?.tierProgress;

    return DesignCard(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: tierColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(tokens.radiusMd),
                  border: Border.all(color: tierColor.withValues(alpha: 0.45)),
                ),
                child: Icon(
                  Icons.military_tech_rounded,
                  color: tierColor,
                  size: 26,
                ),
              ),
              SizedBox(width: tokens.spaceMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Flexible(
                          child: DesignText(
                            rank?.rankName ?? 'Kein Rang',
                            style: DesignTextStyle.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (rank != null && rank!.rankPoints > 0) ...<Widget>[
                          SizedBox(width: tokens.spaceSm),
                          DesignBadge(
                            label: '${formatInt(rank!.rankPoints)} RP',
                            color: tierColor,
                          ),
                        ],
                      ],
                    ),
                    SizedBox(height: tokens.spaceXs),
                    DesignText(
                      <String>[
                        if (season != null)
                          '${season!.name} (${season!.shortCode})',
                        'Level $level',
                        'HS ${formatPercent(headshotRate)}',
                      ].join(' · '),
                      style: DesignTextStyle.label,
                      color: tokens.textLow,
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (progress != null) ...<Widget>[
            SizedBox(height: tokens.spaceMd),
            DesignProgressBar(
              value: progress,
              color: tierColor,
              semanticLabel: 'Rang-Fortschritt',
            ),
            SizedBox(height: tokens.spaceXs),
            DesignText(
              '${formatInt(rank!.minPoints ?? 0)} – '
              '${formatInt(rank!.maxPoints ?? 0)} RP',
              style: DesignTextStyle.label,
              color: tokens.textLow,
            ),
          ],
          if (rank != null &&
              rank!.maxRankName.isNotEmpty &&
              rank!.maxRankPoints > 0) ...<Widget>[
            SizedBox(height: tokens.spaceSm),
            DesignText(
              'Saison-Bestwert: ${rank!.maxRankName} '
              '(${formatInt(rank!.maxRankPoints)} RP)',
              style: DesignTextStyle.label,
              color: tokens.textLow,
            ),
          ],
          if (rankedSolo != null && rankedSolo!.rankPoints > 0) ...<Widget>[
            SizedBox(height: tokens.spaceXs),
            DesignText(
              'Ranked Solo/Duo: ${rankedSolo!.rankName} '
              '(${formatInt(rankedSolo!.rankPoints)} RP)',
              style: DesignTextStyle.label,
              color: tokens.textLow,
            ),
          ],
        ],
      ),
    );
  }
}

class _SiegeSessionsCard extends StatelessWidget {
  const _SiegeSessionsCard({required this.sessions});

  final List<SiegeSession> sessions;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final recent = sessions.reversed.take(8).toList();

    return DesignCard(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const DesignText(
            'Ranked-Verlauf (aktuelle Saison)',
            style: DesignTextStyle.subtitle,
          ),
          SizedBox(height: tokens.spaceSm),
          for (final (i, session) in recent.indexed) ...[
            if (i > 0) const DesignDivider(),
            Padding(
              padding: EdgeInsets.symmetric(vertical: tokens.spaceXs),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        DesignText(
                          session.rankName.isNotEmpty
                              ? session.rankName
                              : 'Session',
                          style: DesignTextStyle.body,
                        ),
                        DesignText(
                          '${session.wins}S / ${session.losses}N'
                          '${session.abandons > 0 ? ' · ${session.abandons} Abbr.' : ''}'
                          '${session.createdAt != null ? ' · ${formatRelativeDate(session.createdAt!)}' : ''}',
                          style: DesignTextStyle.label,
                          color: tokens.textLow,
                        ),
                      ],
                    ),
                  ),
                  if (session.rankPoints != null)
                    DesignText(
                      '${formatInt(session.rankPoints!)} RP',
                      style: DesignTextStyle.body,
                    ),
                  if (session.rankPointsDelta != null) ...<Widget>[
                    SizedBox(width: tokens.spaceSm),
                    DesignBadge(
                      label:
                          '${session.rankPointsDelta! >= 0 ? '+' : ''}${session.rankPointsDelta}',
                      color: session.rankPointsDelta! >= 0
                          ? tokens.success
                          : tokens.danger,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SiegeSeasonsCard extends StatelessWidget {
  const _SiegeSeasonsCard({required this.seasons});

  final List<SiegeSeasonRecord> seasons;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);

    return DesignCard(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const DesignText('Saison-Historie', style: DesignTextStyle.subtitle),
          SizedBox(height: tokens.spaceSm),
          for (final (i, s) in seasons.take(8).indexed) ...[
            if (i > 0) const DesignDivider(),
            Padding(
              padding: EdgeInsets.symmetric(vertical: tokens.spaceXs),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        DesignText(
                          s.shortCode.isNotEmpty
                              ? '${s.seasonName} (${s.shortCode})'
                              : s.seasonName,
                          style: DesignTextStyle.body,
                        ),
                        DesignText(
                          '${s.matches} Matches · '
                          '${formatPercent(s.winRate)} WR · '
                          '${formatDecimal(s.kd, digits: 2)} K/D',
                          style: DesignTextStyle.label,
                          color: tokens.textLow,
                        ),
                      ],
                    ),
                  ),
                  if (s.rankName != null && s.rankName!.isNotEmpty)
                    DesignBadge(
                      label: s.rankPoints != null && s.rankPoints! > 0
                          ? '${s.rankName} · ${formatInt(s.rankPoints!)}'
                          : s.rankName!,
                      color: parseSiegeHexColor(s.tierColor) ?? tokens.primary,
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Operatoren-Tab mit Seiten-Filter (Alle / Angreifer / Verteidiger) und
/// Sortierung.
class SiegeOperatorsTab extends StatefulWidget {
  const SiegeOperatorsTab({required this.operators, super.key});

  final List<SiegeOperatorStat> operators;

  @override
  State<SiegeOperatorsTab> createState() => _SiegeOperatorsTabState();
}

enum _OpSideFilter {
  all('Alle'),
  attacker('Angreifer'),
  defender('Verteidiger');

  const _OpSideFilter(this.label);
  final String label;
}

enum _OpSort {
  rounds('Runden'),
  winRate('Winrate'),
  kd('K/D'),
  headshots('Headshots');

  const _OpSort(this.label);
  final String label;
}

class _SiegeOperatorsTabState extends State<SiegeOperatorsTab> {
  _OpSideFilter _side = _OpSideFilter.all;
  _OpSort _sort = _OpSort.rounds;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final list = widget.operators.where((op) {
      if (_side == _OpSideFilter.all) return true;
      final side = (op.side ?? '').toLowerCase();
      return _side == _OpSideFilter.attacker
          ? side.contains('attack')
          : side.contains('defend');
    }).toList();

    list.sort(
      (a, b) => switch (_sort) {
        _OpSort.rounds => b.roundsPlayed.compareTo(a.roundsPlayed),
        _OpSort.winRate => b.winRate.compareTo(a.winRate),
        _OpSort.kd => b.kd.compareTo(a.kd),
        _OpSort.headshots => b.headshotRate.compareTo(a.headshotRate),
      },
    );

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
          Align(
            alignment: Alignment.centerLeft,
            child: DesignTabBar(
              size: DesignTabBarSize.compact,
              scrollable: true,
              index: _OpSideFilter.values.indexOf(_side),
              onChanged: (index) =>
                  setState(() => _side = _OpSideFilter.values[index]),
              items: <DesignTabBarItem>[
                for (final f in _OpSideFilter.values)
                  DesignTabBarItem(label: f.label),
              ],
            ),
          ),
          SizedBox(height: tokens.spaceXs),
          Align(
            alignment: Alignment.centerLeft,
            child: DesignTabBar(
              size: DesignTabBarSize.compact,
              scrollable: true,
              index: _OpSort.values.indexOf(_sort),
              onChanged: (index) =>
                  setState(() => _sort = _OpSort.values[index]),
              items: <DesignTabBarItem>[
                for (final s in _OpSort.values)
                  DesignTabBarItem(label: s.label),
              ],
            ),
          ),
          SizedBox(height: tokens.spaceMd),
          if (list.isEmpty)
            DesignCard(
              margin: EdgeInsets.zero,
              child: DesignText(
                'Keine Operator-Statistiken für diesen Filter vorhanden.',
                style: DesignTextStyle.body,
                color: tokens.textLow,
              ),
            )
          else
            for (final (i, op) in list.indexed) ...[
              if (i > 0) SizedBox(height: tokens.spaceSm),
              _OperatorCard(op: op),
            ],
        ],
      ),
    );
  }
}

class _OperatorCard extends StatelessWidget {
  const _OperatorCard({required this.op});

  final SiegeOperatorStat op;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final accent = parseSiegeHexColor(op.color) ?? tokens.primary;

    return DesignCard(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 6,
                height: 36,
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              SizedBox(width: tokens.spaceSm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    DesignText(
                      op.operatorName,
                      style: DesignTextStyle.subtitle,
                    ),
                    DesignText(
                      <String>[
                        if (op.sideName != null && op.sideName!.isNotEmpty)
                          op.sideName!,
                        if (op.ctu != null && op.ctu!.isNotEmpty) op.ctu!,
                        '${op.roundsPlayed} Runden (${op.wins}S / ${op.losses}N)',
                      ].join(' · '),
                      style: DesignTextStyle.label,
                      color: tokens.textLow,
                    ),
                  ],
                ),
              ),
              DesignBadge(label: formatPercent(op.winRate), color: accent),
            ],
          ),
          SizedBox(height: tokens.spaceSm),
          _KpiGrid(
            items: <({String label, String value})>[
              (label: 'K/D', value: formatDecimal(op.kd, digits: 2)),
              (
                label: 'K / D / A',
                value: '${op.kills}/${op.deaths}/${op.assists}',
              ),
              (label: 'Headshots', value: formatPercent(op.headshotRate)),
              (
                label: 'Opening',
                value: '${op.openingKills}/${op.openingDeaths}',
              ),
              (label: 'Clutches', value: '${op.clutchesWon}'),
              (label: 'Multi-Kills', value: '${op.totalMultiKills}'),
            ],
          ),
        ],
      ),
    );
  }
}

/// Maps-Tab mit Sortierung.
class SiegeMapsTab extends StatefulWidget {
  const SiegeMapsTab({required this.maps, super.key});

  final List<SiegeMapStat> maps;

  @override
  State<SiegeMapsTab> createState() => _SiegeMapsTabState();
}

enum _MapSort {
  matches('Matches'),
  winRate('Winrate'),
  kd('K/D'),
  playtime('Spielzeit');

  const _MapSort(this.label);
  final String label;
}

class _SiegeMapsTabState extends State<SiegeMapsTab> {
  _MapSort _sort = _MapSort.matches;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final list = List<SiegeMapStat>.of(widget.maps);
    list.sort(
      (a, b) => switch (_sort) {
        _MapSort.matches => b.matchesPlayed.compareTo(a.matchesPlayed),
        _MapSort.winRate => b.winRate.compareTo(a.winRate),
        _MapSort.kd => b.kd.compareTo(a.kd),
        _MapSort.playtime => b.playtimeSeconds.compareTo(a.playtimeSeconds),
      },
    );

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
          Align(
            alignment: Alignment.centerLeft,
            child: DesignTabBar(
              size: DesignTabBarSize.compact,
              scrollable: true,
              index: _MapSort.values.indexOf(_sort),
              onChanged: (index) =>
                  setState(() => _sort = _MapSort.values[index]),
              items: <DesignTabBarItem>[
                for (final s in _MapSort.values)
                  DesignTabBarItem(label: s.label),
              ],
            ),
          ),
          SizedBox(height: tokens.spaceMd),
          if (list.isEmpty)
            DesignCard(
              margin: EdgeInsets.zero,
              child: DesignText(
                'Noch keine Map-Statistiken vorhanden.',
                style: DesignTextStyle.body,
                color: tokens.textLow,
              ),
            )
          else
            for (final (i, map) in list.indexed) ...[
              if (i > 0) SizedBox(height: tokens.spaceSm),
              DesignCard(
                margin: EdgeInsets.zero,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              DesignText(
                                map.mapName,
                                style: DesignTextStyle.subtitle,
                              ),
                              DesignText(
                                '${map.matchesPlayed} Matches (${map.wins}S / ${map.losses}N)'
                                ' · Runden ${map.roundWins}:${map.roundLosses}',
                                style: DesignTextStyle.label,
                                color: tokens.textLow,
                              ),
                            ],
                          ),
                        ),
                        DesignBadge(
                          label: formatPercent(map.winRate),
                          color: map.winRate >= 0.5
                              ? tokens.success
                              : tokens.warning,
                        ),
                      ],
                    ),
                    SizedBox(height: tokens.spaceSm),
                    _KpiGrid(
                      items: <({String label, String value})>[
                        (label: 'K/D', value: formatDecimal(map.kd, digits: 2)),
                        (
                          label: 'Headshots',
                          value: formatPercent(map.headshotRate),
                        ),
                        (
                          label: 'Opening',
                          value: '${map.openingKills}/${map.openingDeaths}',
                        ),
                        (label: 'Clutches', value: '${map.clutchesWon}'),
                        (
                          label: 'Spielzeit',
                          value: formatPlayedDuration(map.playtimeSeconds),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
        ],
      ),
    );
  }
}

/// Match-History-Tab mit Playlist-Filter und Klick auf On-Demand-Match-Details.
class SiegeMatchesTab extends StatefulWidget {
  const SiegeMatchesTab({
    required this.matches,
    required this.onTapMatch,
    super.key,
  });

  final List<SiegeMatch> matches;
  final ValueChanged<String> onTapMatch;

  @override
  State<SiegeMatchesTab> createState() => _SiegeMatchesTabState();
}

class _SiegeMatchesTabState extends State<SiegeMatchesTab> {
  String _playlist = 'all';

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final playlists = <String, String>{'all': 'Alle'};
    for (final m in widget.matches) {
      if (m.playlistSlug.isNotEmpty) {
        playlists[m.playlistSlug] = m.playlistName.isNotEmpty
            ? m.playlistName
            : m.playlistSlug;
      }
    }

    final filtered = _playlist == 'all'
        ? widget.matches
        : widget.matches.where((m) => m.playlistSlug == _playlist).toList();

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
          if (playlists.length > 2) ...<Widget>[
            Align(
              alignment: Alignment.centerLeft,
              child: Builder(
                builder: (_) {
                  final keys = playlists.keys.toList(growable: false);
                  final activeIndex = keys.indexOf(_playlist);
                  return DesignTabBar(
                    size: DesignTabBarSize.compact,
                    scrollable: true,
                    index: activeIndex < 0 ? 0 : activeIndex,
                    onChanged: (index) =>
                        setState(() => _playlist = keys[index]),
                    items: <DesignTabBarItem>[
                      for (final key in keys)
                        DesignTabBarItem(label: playlists[key]!),
                    ],
                  );
                },
              ),
            ),
            SizedBox(height: tokens.spaceMd),
          ],
          if (filtered.isEmpty)
            DesignCard(
              margin: EdgeInsets.zero,
              child: DesignText(
                'Noch keine Matches im Verlauf.',
                style: DesignTextStyle.body,
                color: tokens.textLow,
              ),
            )
          else
            for (final (i, match) in filtered.indexed) ...[
              if (i > 0) SizedBox(height: tokens.spaceSm),
              _SiegeMatchCard(
                match: match,
                onTap: () => widget.onTapMatch(match.matchId),
              ),
            ],
        ],
      ),
    );
  }
}

class _SiegeMatchCard extends StatelessWidget {
  const _SiegeMatchCard({required this.match, required this.onTap});

  final SiegeMatch match;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final outcomeColor = match.isWin
        ? tokens.success
        : match.isAbandon
        ? tokens.warning
        : tokens.danger;
    final outcomeLabel = match.isWin
        ? 'Sieg'
        : match.isAbandon
        ? 'Abbruch'
        : 'Niederlage';
    final dateText = match.endedAt ?? match.startedAt;

    return DesignCard(
      margin: EdgeInsets.zero,
      onTap: onTap,
      child: Row(
        children: <Widget>[
          Container(
            width: 5,
            height: 52,
            decoration: BoxDecoration(
              color: outcomeColor,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          SizedBox(width: tokens.spaceSm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: DesignText(
                        match.mapName.isNotEmpty ? match.mapName : 'Match',
                        style: DesignTextStyle.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    DesignBadge(
                      label:
                          '$outcomeLabel ${match.teamScore}:${match.enemyScore}',
                      color: outcomeColor,
                    ),
                  ],
                ),
                SizedBox(height: tokens.spaceXs),
                DesignText(
                  <String>[
                    if (match.playlistName.isNotEmpty) match.playlistName,
                    '${match.kills}/${match.deaths}/${match.assists} KDA',
                    if (match.headshots > 0) '${match.headshots} HS',
                    if (match.durationSeconds > 0)
                      formatMatchDuration(match.durationSeconds),
                    if (dateText != null) formatRelativeDate(dateText),
                  ].join(' · '),
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                ),
                if (match.rankPointsDelta != null) ...<Widget>[
                  SizedBox(height: tokens.spaceXs),
                  DesignText(
                    '${match.rankPointsDelta! >= 0 ? '+' : ''}${match.rankPointsDelta} RP'
                    '${match.rankPoints != null ? ' (${formatInt(match.rankPoints!)} RP)' : ''}',
                    style: DesignTextStyle.label,
                    color: match.rankPointsDelta! >= 0
                        ? tokens.success
                        : tokens.danger,
                  ),
                ],
              ],
            ),
          ),
          SizedBox(width: tokens.spaceXs),
          Icon(Icons.chevron_right_rounded, color: tokens.textLow),
        ],
      ),
    );
  }
}

/// Community-Ranglisten-Tab für alle Beyond-Nutzer mit verknüpftem Siege-Account.
class SiegeRankingsTab extends StatefulWidget {
  const SiegeRankingsTab({
    required this.players,
    required this.onTapPlayer,
    super.key,
  });

  final List<GamePlayer> players;
  final ValueChanged<String> onTapPlayer;

  @override
  State<SiegeRankingsTab> createState() => _SiegeRankingsTabState();
}

enum _RankingSort {
  rp('Rang / RP'),
  kd('K/D'),
  winRate('Winrate'),
  hs('Headshots'),
  matches('Matches');

  const _RankingSort(this.label);
  final String label;
}

class _SiegeRankingsTabState extends State<SiegeRankingsTab> {
  _RankingSort _sort = _RankingSort.rp;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final withStats = widget.players.where((p) => p.siege != null).toList();
    withStats.sort((a, b) {
      final sa = a.siege!;
      final sb = b.siege!;
      return switch (_sort) {
        _RankingSort.rp => (sb.rank?.rankPoints ?? 0).compareTo(
          sa.rank?.rankPoints ?? 0,
        ),
        _RankingSort.kd => sb.overall.kd.compareTo(sa.overall.kd),
        _RankingSort.winRate => sb.overall.winRate.compareTo(
          sa.overall.winRate,
        ),
        _RankingSort.hs =>
          (sb.overall.headshotRate ?? sb.headshotRate).compareTo(
            sa.overall.headshotRate ?? sa.headshotRate,
          ),
        _RankingSort.matches => sb.overall.matches.compareTo(
          sa.overall.matches,
        ),
      };
    });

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
          Align(
            alignment: Alignment.centerLeft,
            child: DesignTabBar(
              size: DesignTabBarSize.compact,
              scrollable: true,
              index: _RankingSort.values.indexOf(_sort),
              onChanged: (index) =>
                  setState(() => _sort = _RankingSort.values[index]),
              items: <DesignTabBarItem>[
                for (final s in _RankingSort.values)
                  DesignTabBarItem(label: s.label),
              ],
            ),
          ),
          SizedBox(height: tokens.spaceMd),
          if (withStats.isEmpty)
            DesignCard(
              margin: EdgeInsets.zero,
              child: DesignText(
                'Noch keine Beyond-Spieler mit Siege-Statistiken vorhanden.',
                style: DesignTextStyle.body,
                color: tokens.textLow,
              ),
            )
          else
            DesignCard(
              margin: EdgeInsets.zero,
              child: Column(
                children: <Widget>[
                  for (final (i, player) in withStats.indexed) ...[
                    if (i > 0) const DesignDivider(),
                    _RankingRow(
                      position: i + 1,
                      player: player,
                      sort: _sort,
                      onTap: () => widget.onTapPlayer(player.userId),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _RankingRow extends StatelessWidget {
  const _RankingRow({
    required this.position,
    required this.player,
    required this.sort,
    required this.onTap,
  });

  final int position;
  final GamePlayer player;
  final _RankingSort sort;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final siege = player.siege!;
    final tierColor =
        parseSiegeHexColor(siege.rank?.tierColor) ?? tokens.primary;
    final hs = siege.overall.headshotRate ?? siege.headshotRate;

    final highlight = switch (sort) {
      _RankingSort.rp =>
        siege.rank != null
            ? '${siege.rank!.rankName} (${formatInt(siege.rank!.rankPoints)})'
            : 'Unranked',
      _RankingSort.kd => '${formatDecimal(siege.overall.kd, digits: 2)} K/D',
      _RankingSort.winRate => formatPercent(siege.overall.winRate),
      _RankingSort.hs => '${formatPercent(hs)} HS',
      _RankingSort.matches => '${formatInt(siege.overall.matches)} Matches',
    };

    return PressScale(
      onTap: onTap,
      borderRadius: BorderRadius.circular(tokens.radiusMd),
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
        child: Row(
          children: <Widget>[
            SizedBox(
              width: 28,
              child: DesignText(
                '#$position',
                style: DesignTextStyle.subtitle,
                color: position <= 3 ? tokens.primary : tokens.textLow,
              ),
            ),
            DesignAvatar(
              imageUrl: player.imageUrl ?? siege.avatarUrl,
              name: player.displayName,
              size: 36,
            ),
            SizedBox(width: tokens.spaceSm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  DesignText(
                    player.displayName,
                    style: DesignTextStyle.body,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  DesignText(
                    '${formatDecimal(siege.overall.kd, digits: 2)} K/D · '
                    '${formatPercent(siege.overall.winRate)} WR · '
                    '${formatInt(siege.overall.matches)} Spiele',
                    style: DesignTextStyle.label,
                    color: tokens.textLow,
                  ),
                ],
              ),
            ),
            DesignBadge(label: highlight, color: tierColor),
          ],
        ),
      ),
    );
  }
}

class _KpiGrid extends StatelessWidget {
  const _KpiGrid({required this.items});

  final List<({String label, String value})> items;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Wrap(
      spacing: tokens.spaceMd,
      runSpacing: tokens.spaceSm,
      children: <Widget>[
        for (final item in items)
          SizedBox(
            width: 96,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                DesignText(
                  item.value,
                  style: DesignTextStyle.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                DesignText(
                  item.label,
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _CompactStatRow extends StatelessWidget {
  const _CompactStatRow({
    required this.title,
    required this.subtitle,
    required this.trailing,
    this.accent,
  });

  final String title;
  final String subtitle;
  final String trailing;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Padding(
      padding: EdgeInsets.symmetric(vertical: tokens.spaceXs),
      child: Row(
        children: <Widget>[
          if (accent != null) ...<Widget>[
            Container(
              width: 4,
              height: 28,
              decoration: BoxDecoration(
                color: accent,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            SizedBox(width: tokens.spaceSm),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                DesignText(title, style: DesignTextStyle.body),
                DesignText(
                  subtitle,
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                ),
              ],
            ),
          ),
          DesignText(
            trailing,
            style: DesignTextStyle.label,
            color: tokens.textHigh,
          ),
        ],
      ),
    );
  }
}
