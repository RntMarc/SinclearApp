import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/utils/date_utils.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_metric_bar.dart';
import '../../../design/widgets/composite/design_tab_bar.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_avatar.dart';
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_divider.dart';
import '../../../design/widgets/primitives/press_scale.dart';
import '../models/game_models.dart';
import '../utils/deadlock_analytics.dart';
import '../utils/game_format.dart';

enum _DeadlockRankingMetric {
  rank('Rang', requiresMinMatches: false),
  winRate('Winrate', requiresMinMatches: true),
  kda('KDA', requiresMinMatches: true),
  matches('Spiele', requiresMinMatches: false),
  netWorth('Netto/Min.', requiresMinMatches: true),
  damage('Schaden/Min.', requiresMinMatches: true),
  accuracy('Genauigkeit', requiresMinMatches: true);

  const _DeadlockRankingMetric(this.label, {required this.requiresMinMatches});

  final String label;
  final bool requiresMinMatches;
}

/// Ranglisten-Tab für Deadlock: Sortierbares Beyond-Leaderboard (mit
/// Mindestspiele-Schutz bei Quoten) + Beyond-Duos/Synergien.
class DeadlockRankingsTab extends StatefulWidget {
  const DeadlockRankingsTab({
    required this.players,
    required this.timezone,
    required this.onTapPlayer,
    super.key,
  });

  final List<GamePlayer> players;
  final String timezone;
  final ValueChanged<String> onTapPlayer;

  static const int minQualifiedMatches = 10;

  @override
  State<DeadlockRankingsTab> createState() => _DeadlockRankingsTabState();
}

class _DeadlockRankingsTabState extends State<DeadlockRankingsTab> {
  _DeadlockRankingMetric _metric = _DeadlockRankingMetric.rank;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final entries = _sortedPlayers();
    final duos = computeDeadlockDuos(widget.players);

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
          DesignCard(
            margin: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const DesignText(
                  'Beyond-Rangliste',
                  style: DesignTextStyle.subtitle,
                ),
                SizedBox(height: tokens.spaceXs),
                DesignText(
                  _metric.requiresMinMatches
                      ? 'Regulär ab ${DeadlockRankingsTab.minQualifiedMatches} '
                            'Spielen gewertet · Tippe für Spielerprofil'
                      : 'Alle verknüpften Beyond-Deadlock-Spieler · Tippe für Profil',
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                ),
                SizedBox(height: tokens.spaceSm),
                DesignTabBar(
                  size: DesignTabBarSize.compact,
                  scrollable: true,
                  index: _DeadlockRankingMetric.values.indexOf(_metric),
                  onChanged: (index) => setState(
                    () => _metric = _DeadlockRankingMetric.values[index],
                  ),
                  items: <DesignTabBarItem>[
                    for (final metric in _DeadlockRankingMetric.values)
                      DesignTabBarItem(label: metric.label),
                  ],
                ),
                SizedBox(height: tokens.spaceMd),
                if (entries.isEmpty)
                  DesignText(
                    'Noch keine Beyond-Spieler mit Deadlock-Daten gefunden.',
                    style: DesignTextStyle.body,
                    color: tokens.textLow,
                  )
                else
                  _buildRankingList(tokens, entries),
              ],
            ),
          ),
          SizedBox(height: tokens.spaceLg),
          DesignCard(
            margin: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const DesignText(
                  'Beyond-Duos & Synergien',
                  style: DesignTextStyle.subtitle,
                ),
                SizedBox(height: tokens.spaceXs),
                DesignText(
                  'Gemeinsame Matches im selben Team (aus dem aktuellen Match-Cache)',
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                ),
                SizedBox(height: tokens.spaceMd),
                if (duos.isEmpty)
                  DesignText(
                    'Bisher wurden keine gemeinsamen Matches zwischen Beyond-Spielern gefunden.',
                    style: DesignTextStyle.body,
                    color: tokens.textLow,
                  )
                else
                  for (var i = 0; i < duos.length; i++) ...<Widget>[
                    if (i > 0) const DesignDivider(),
                    _duoRow(tokens, duos[i]),
                  ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRankingList(
    DesignTokens tokens,
    List<({GamePlayer player, double value, bool qualified})> entries,
  ) {
    var maxValue = 0.0;
    for (final entry in entries) {
      if (entry.value > maxValue) maxValue = entry.value;
    }
    if (maxValue <= 0) maxValue = 1;

    var qualifiedPlace = 0;
    return Column(
      children: <Widget>[
        for (var i = 0; i < entries.length; i++) ...<Widget>[
          if (i > 0) const DesignDivider(),
          Builder(
            builder: (context) {
              final item = entries[i];
              final place = item.qualified ? ++qualifiedPlace : null;
              return _rankingTile(
                tokens,
                place: place,
                player: item.player,
                value: item.value,
                fraction: (item.value / maxValue).clamp(0.0, 1.0),
                qualified: item.qualified,
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _rankingTile(
    DesignTokens tokens, {
    required int? place,
    required GamePlayer player,
    required double value,
    required double fraction,
    required bool qualified,
  }) {
    final summary = player.summary;
    final rank = player.rank;
    final subtitleParts = <String>[
      rank?.label ?? 'Unkalibriert',
      '${summary.matches} Spiele',
      if (summary.topHero != null) 'Main: ${summary.topHero!.displayName}',
    ];

    return PressScale(
      onTap: () => widget.onTapPlayer(player.userId),
      child: Opacity(
        opacity: qualified ? 1.0 : 0.62,
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
          child: Column(
            children: <Widget>[
              Row(
                children: <Widget>[
                  SizedBox(
                    width: 28,
                    child: DesignText(
                      place == null ? '–' : '$place',
                      style: DesignTextStyle.label,
                      color: place != null && place <= 3
                          ? tokens.primary
                          : tokens.textLow,
                    ),
                  ),
                  DesignAvatar(
                    imageUrl: player.imageUrl,
                    name: player.displayName,
                    size: 32,
                  ),
                  SizedBox(width: tokens.spaceSm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Flexible(
                              child: DesignText(
                                player.displayName,
                                style: DesignTextStyle.body,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (!qualified) ...<Widget>[
                              SizedBox(width: tokens.spaceXs),
                              const DesignBadge(label: '< 10 Spiele'),
                            ],
                          ],
                        ),
                        DesignText(
                          subtitleParts.join(' · '),
                          style: DesignTextStyle.label,
                          color: tokens.textLow,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  SizedBox(width: tokens.spaceSm),
                  DesignText(
                    _formatValue(player, value),
                    style: DesignTextStyle.body,
                    color: tokens.textHigh,
                  ),
                  SizedBox(width: tokens.spaceXs),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 16,
                    color: tokens.textLow,
                  ),
                ],
              ),
              SizedBox(height: tokens.spaceXs),
              DesignMetricBar(label: '', fraction: fraction),
            ],
          ),
        ),
      ),
    );
  }

  Widget _duoRow(DesignTokens tokens, DeadlockDuoSynergy duo) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              DesignAvatar(
                imageUrl: duo.left.imageUrl,
                name: duo.left.displayName,
                size: 28,
              ),
              SizedBox(width: tokens.spaceXs),
              DesignAvatar(
                imageUrl: duo.right.imageUrl,
                name: duo.right.displayName,
                size: 28,
              ),
              SizedBox(width: tokens.spaceSm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    DesignText(
                      '${duo.left.displayName} & ${duo.right.displayName}',
                      style: DesignTextStyle.body,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    DesignText(
                      '${duo.sharedMatches} gemeinsame '
                      '${duo.sharedMatches == 1 ? 'Partie' : 'Partien'} · '
                      '${duo.wins} S / ${duo.losses} N'
                      '${duo.lastPlayedAt != null ? ' · zuletzt ${formatDateInZone(parseApiInstant(duo.lastPlayedAt!), widget.timezone)}' : ''}',
                      style: DesignTextStyle.label,
                      color: tokens.textLow,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              DesignBadge(
                label: formatPercent(duo.winRate),
                color: duo.winRate >= 0.5 ? tokens.success : tokens.danger,
              ),
            ],
          ),
          SizedBox(height: tokens.spaceXs),
          DesignMetricBar(
            label: '',
            fraction: duo.winRate,
            color: duo.winRate >= 0.5 ? tokens.success : tokens.danger,
          ),
        ],
      ),
    );
  }

  List<({GamePlayer player, double value, bool qualified})> _sortedPlayers() {
    final rows = <({GamePlayer player, double value, bool qualified})>[];
    for (final player in widget.players) {
      if (player.stats?.stats == null) continue;
      final value = _metricValue(player);
      final qualified =
          !_metric.requiresMinMatches ||
          player.summary.matches >= DeadlockRankingsTab.minQualifiedMatches;
      rows.add((player: player, value: value, qualified: qualified));
    }

    rows.sort((a, b) {
      if (a.qualified != b.qualified) return a.qualified ? -1 : 1;
      final byValue = b.value.compareTo(a.value);
      if (byValue != 0) return byValue;
      return b.player.summary.matches.compareTo(a.player.summary.matches);
    });
    return rows;
  }

  double _metricValue(GamePlayer player) {
    final summary = player.summary;
    return switch (_metric) {
      _DeadlockRankingMetric.rank => deadlockRankNumeric(player.rank) ?? 0,
      _DeadlockRankingMetric.winRate => summary.winRate,
      _DeadlockRankingMetric.kda => summary.kda,
      _DeadlockRankingMetric.matches => summary.matches.toDouble(),
      _DeadlockRankingMetric.netWorth => summary.netWorthPerMin,
      _DeadlockRankingMetric.damage => summary.damagePerMin,
      _DeadlockRankingMetric.accuracy => summary.accuracy,
    };
  }

  String _formatValue(GamePlayer player, double value) {
    return switch (_metric) {
      _DeadlockRankingMetric.rank => player.rank?.label ?? 'Unkalibriert',
      _DeadlockRankingMetric.winRate => formatPercent(value, digits: 1),
      _DeadlockRankingMetric.kda => formatDecimal(value, digits: 2),
      _DeadlockRankingMetric.matches => formatInt(value.round()),
      _DeadlockRankingMetric.netWorth => formatInt(math.max(0, value.round())),
      _DeadlockRankingMetric.damage => formatInt(math.max(0, value.round())),
      _DeadlockRankingMetric.accuracy => value > 0 ? formatPercent(value) : '–',
    };
  }
}
