import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/utils/date_utils.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_activity_heatmap.dart';
import '../../../design/widgets/composite/design_bar_chart.dart';
import '../../../design/widgets/composite/design_line_chart.dart';
import '../../../design/widgets/composite/design_tab_bar.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../models/game_models.dart';
import '../utils/deadlock_analytics.dart';
import '../utils/game_format.dart';

enum _ActivityStyle {
  heatmap('Heatmap', Icons.grid_view_rounded),
  bars('Balken', Icons.bar_chart_rounded),
  line('Linie', Icons.show_chart_rounded);

  const _ActivityStyle(this.label, this.icon);

  final String label;
  final IconData icon;
}

enum _TrendMetric {
  netWorthPerMin('Netto/Min.'),
  kda('KDA'),
  lastHitsPerMin('LH/Min.'),
  duration('Dauer');

  const _TrendMetric(this.label);

  final String label;
}

enum _TrendChartStyle {
  line('Liniendiagramm', Icons.show_chart_rounded),
  bars('Balkendiagramm', Icons.bar_chart_rounded);

  const _TrendChartStyle(this.label, this.icon);

  final String label;
  final IconData icon;
}

enum _MmrMetric {
  rank('Rang'),
  score('Score');

  const _MmrMetric(this.label);

  final String label;
}

/// Umschaltbare Aktivitätskarte (Heatmap / Balken / Linie) für Deadlock-Matches.
class DeadlockActivityCard extends StatefulWidget {
  const DeadlockActivityCard({
    required this.matches,
    required this.timezone,
    this.title = 'Aktivität & Spielzeit',
    this.initialDays = 90,
    super.key,
  });

  final List<DeadlockMatch> matches;
  final String timezone;
  final String title;
  final int initialDays;

  static const List<int> dayOptions = <int>[30, 90, 180];

  @override
  State<DeadlockActivityCard> createState() => _DeadlockActivityCardState();
}

class _DeadlockActivityCardState extends State<DeadlockActivityCard> {
  _ActivityStyle _style = _ActivityStyle.heatmap;
  late int _days = widget.initialDays;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final summary = buildDeadlockActivity(
      widget.matches,
      timezone: widget.timezone,
      days: _days,
    );

    return DesignCard(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: DesignText(
                  widget.title,
                  style: DesignTextStyle.subtitle,
                ),
              ),
              SizedBox(width: tokens.spaceSm),
              DesignTabBar(
                size: DesignTabBarSize.compact,
                expand: false,
                index: _ActivityStyle.values.indexOf(_style),
                onChanged: (index) =>
                    setState(() => _style = _ActivityStyle.values[index]),
                items: <DesignTabBarItem>[
                  for (final style in _ActivityStyle.values)
                    DesignTabBarItem(
                      icon: style.icon,
                      label: style.label,
                      iconOnly: true,
                    ),
                ],
              ),
            ],
          ),
          SizedBox(height: tokens.spaceSm),
          Align(
            alignment: Alignment.centerLeft,
            child: DesignTabBar(
              size: DesignTabBarSize.compact,
              scrollable: true,
              index: DeadlockActivityCard.dayOptions
                  .indexOf(_days)
                  .clamp(0, DeadlockActivityCard.dayOptions.length - 1),
              onChanged: (index) => setState(
                () => _days = DeadlockActivityCard.dayOptions[index],
              ),
              items: <DesignTabBarItem>[
                for (final days in DeadlockActivityCard.dayOptions)
                  DesignTabBarItem(label: '$days T'),
              ],
            ),
          ),
          SizedBox(height: tokens.spaceMd),
          _summaryStrip(tokens, summary),
          SizedBox(height: tokens.spaceMd),
          _buildChart(summary),
        ],
      ),
    );
  }

  Widget _summaryStrip(DesignTokens tokens, DeadlockActivitySummary summary) {
    final metrics = <({String label, String value})>[
      (label: 'Matches', value: formatInt(summary.totalMatches)),
      (
        label: 'Winrate',
        value: summary.totalMatches > 0 ? formatPercent(summary.winRate) : '–',
      ),
      (label: 'Aktive Tage', value: formatInt(summary.activeDays)),
      (
        label: 'Spielzeit',
        value: formatPlayedDuration(summary.totalDurationSeconds),
      ),
      (
        label: 'Serie (Max)',
        value:
            '${summary.currentStreakDays} T (${summary.longestStreakDays} T)',
      ),
    ];

    return Wrap(
      spacing: tokens.spaceMd,
      runSpacing: tokens.spaceSm,
      children: <Widget>[
        for (final metric in metrics)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              DesignText(
                metric.value,
                style: DesignTextStyle.body,
                color: tokens.textHigh,
              ),
              DesignText(
                metric.label,
                style: DesignTextStyle.label,
                color: tokens.textLow,
              ),
            ],
          ),
      ],
    );
  }

  Widget _buildChart(DeadlockActivitySummary summary) {
    final byDate = <DateTime, DeadlockActivityDay>{
      for (final day in summary.days) day.date: day,
    };

    switch (_style) {
      case _ActivityStyle.heatmap:
        return DesignActivityHeatmap(
          startDate: summary.startDate,
          endDate: summary.endDate,
          days: <DesignHeatmapDay>[
            for (final day in summary.days)
              DesignHeatmapDay(
                date: day.date,
                value: day.matches.toDouble(),
                detailText:
                    '${day.matches} ${day.matches == 1 ? 'Match' : 'Matches'} · '
                    '${day.wins} S / ${day.losses} N · '
                    '${formatPlayedDuration(day.durationSeconds)}',
              ),
          ],
        );

      case _ActivityStyle.bars:
        final buckets = _bucketSeries(
          summary.startDate,
          summary.endDate,
          byDate,
        );
        return DesignBarChart(
          height: 150,
          emptyLabel: 'Keine Matches in diesem Zeitraum.',
          bars: <DesignBar>[
            for (final bucket in buckets)
              DesignBar(
                value: bucket.matches.toDouble(),
                label: bucket.label,
                semanticLabel:
                    '${bucket.fullLabel}: ${bucket.matches} Matches '
                    '(${bucket.wins} S / ${bucket.losses} N)',
              ),
          ],
        );

      case _ActivityStyle.line:
        final buckets = _bucketSeries(
          summary.startDate,
          summary.endDate,
          byDate,
        );
        return DesignLineChart(
          height: 150,
          emptyLabel: 'Keine Matches in diesem Zeitraum.',
          maxLabelFormatter: (maxVal) => '${maxVal.round()} M',
          points: <DesignLinePoint>[
            for (final bucket in buckets)
              DesignLinePoint(
                value: bucket.matches.toDouble(),
                label: bucket.fullLabel,
                valueText:
                    '${bucket.matches} Matches (${bucket.wins} S / ${bucket.losses} N)',
              ),
          ],
        );
    }
  }

  List<_ActivityBucket> _bucketSeries(
    DateTime start,
    DateTime end,
    Map<DateTime, DeadlockActivityDay> byDate,
  ) {
    final totalDays = end.difference(start).inDays + 1;
    if (totalDays <= 0) return const <_ActivityBucket>[];
    final weekly = totalDays >= 60;
    final step = weekly ? 7 : 1;
    final buckets = <_ActivityBucket>[];

    var cursor = start;
    var index = 0;
    while (!cursor.isAfter(end)) {
      var matches = 0;
      var wins = 0;
      var losses = 0;
      final bucketEnd = cursor.add(Duration(days: step - 1));
      final actualEnd = bucketEnd.isAfter(end) ? end : bucketEnd;
      for (
        var day = cursor;
        !day.isAfter(actualEnd);
        day = day.add(const Duration(days: 1))
      ) {
        final entry = byDate[day];
        if (entry != null) {
          matches += entry.matches;
          wins += entry.wins;
          losses += entry.losses;
        }
      }

      final shortLabel = (index == 0 || index % (weekly ? 4 : 7) == 0)
          ? '${cursor.day}.${cursor.month}.'
          : '';
      final fullLabel = weekly
          ? '${cursor.day}.${cursor.month}. – ${actualEnd.day}.${actualEnd.month}.'
          : '${cursor.day.toString().padLeft(2, '0')}.'
                '${cursor.month.toString().padLeft(2, '0')}.${cursor.year}';

      buckets.add(
        _ActivityBucket(
          label: shortLabel,
          fullLabel: fullLabel,
          matches: matches,
          wins: wins,
          losses: losses,
        ),
      );
      cursor = cursor.add(Duration(days: step));
      index++;
    }
    return buckets;
  }
}

class _ActivityBucket {
  const _ActivityBucket({
    required this.label,
    required this.fullLabel,
    required this.matches,
    required this.wins,
    required this.losses,
  });

  final String label;
  final String fullLabel;
  final int matches;
  final int wins;
  final int losses;
}

/// Fortschritts-Tab: MMR-/Rang-Verlauf, Aktivitäts-Heatmap & umschaltbare
/// Performance-Verläufe über die letzten Matches.
class DeadlockProgressTab extends StatefulWidget {
  const DeadlockProgressTab({
    required this.stats,
    required this.matches,
    required this.timezone,
    super.key,
  });

  final DeadlockStats stats;
  final List<DeadlockMatch> matches;
  final String timezone;

  @override
  State<DeadlockProgressTab> createState() => _DeadlockProgressTabState();
}

class _DeadlockProgressTabState extends State<DeadlockProgressTab> {
  _TrendMetric _trendMetric = _TrendMetric.netWorthPerMin;
  _TrendChartStyle _trendStyle = _TrendChartStyle.line;
  _MmrMetric _mmrMetric = _MmrMetric.rank;
  int _trendCount = 20;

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
          _mmrHistoryCard(tokens),
          SizedBox(height: tokens.spaceLg),
          DeadlockActivityCard(
            matches: widget.matches,
            timezone: widget.timezone,
          ),
          SizedBox(height: tokens.spaceLg),
          _performanceTrendCard(tokens),
        ],
      ),
    );
  }

  Widget _mmrHistoryCard(DesignTokens tokens) {
    final history = [...widget.stats.mmrHistory]
      ..sort((a, b) => (a.startTime ?? '').compareTo(b.startTime ?? ''));
    final hasScores = history.any((e) => e.playerScore != null);

    Widget? deltaBadge;
    if (history.length >= 2) {
      final first = history.first;
      final last = history.last;
      if (_mmrMetric == _MmrMetric.score &&
          first.playerScore != null &&
          last.playerScore != null) {
        final delta = last.playerScore! - first.playerScore!;
        final prefix = delta > 0 ? '+' : '';
        deltaBadge = DesignBadge(
          label: '$prefix${formatDecimal(delta, digits: 0)} Score',
          color: delta > 0
              ? tokens.success
              : delta < 0
              ? tokens.danger
              : null,
        );
      } else {
        final delta = (last.numericRank - first.numericRank).round();
        final prefix = delta > 0 ? '+' : '';
        final unit = delta.abs() == 1 ? 'Subrang' : 'Subränge';
        deltaBadge = DesignBadge(
          label: delta == 0 ? 'Unverändert' : '$prefix$delta $unit',
          color: delta > 0
              ? tokens.success
              : delta < 0
              ? tokens.danger
              : null,
        );
      }
    }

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
              const DesignText(
                'MMR- & Rang-Verlauf',
                style: DesignTextStyle.subtitle,
              ),
              ?deltaBadge,
            ],
          ),
          if (hasScores) ...<Widget>[
            SizedBox(height: tokens.spaceSm),
            Align(
              alignment: Alignment.centerLeft,
              child: DesignTabBar(
                size: DesignTabBarSize.compact,
                expand: false,
                index: _MmrMetric.values.indexOf(_mmrMetric),
                onChanged: (index) =>
                    setState(() => _mmrMetric = _MmrMetric.values[index]),
                items: <DesignTabBarItem>[
                  for (final metric in _MmrMetric.values)
                    DesignTabBarItem(label: metric.label),
                ],
              ),
            ),
          ],
          SizedBox(height: tokens.spaceMd),
          if (history.isEmpty)
            DesignText(
              'Noch kein MMR-Verlauf im Cache. Sobald die Deadlock API '
              'Rang-Daten liefert, erscheint hier deine Entwicklung.',
              style: DesignTextStyle.label,
              color: tokens.textLow,
            )
          else ...<Widget>[
            DesignText(
              '${history.length} Datenpunkte · '
              '${history.first.label} → ${history.last.label}',
              style: DesignTextStyle.label,
              color: tokens.textLow,
            ),
            SizedBox(height: tokens.spaceMd),
            DesignLineChart(
              height: 165,
              maxLabelFormatter: (maxVal) {
                if (_mmrMetric == _MmrMetric.score && hasScores) {
                  return formatInt(maxVal.round());
                }
                final clamped = math.max(1, maxVal.round());
                final tier = ((clamped - 1) ~/ 6) + 1;
                return rankNameForTier(tier);
              },
              points: <DesignLinePoint>[
                for (final entry in history)
                  DesignLinePoint(
                    value: _mmrMetric == _MmrMetric.score && hasScores
                        ? (entry.playerScore ?? 0)
                        : entry.numericRank,
                    label: entry.startTime != null
                        ? formatDateInZone(
                            parseApiInstant(entry.startTime!),
                            widget.timezone,
                          )
                        : 'Match',
                    valueText: _mmrMetric == _MmrMetric.score && hasScores
                        ? '${formatDecimal(entry.playerScore ?? 0, digits: 0)} '
                              '(${entry.label})'
                        : entry.label,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _performanceTrendCard(DesignTokens tokens) {
    final slice = widget.matches.take(_trendCount).toList().reversed.toList();
    final values = slice.map(_metricValue).toList(growable: false);

    String statsSubtitle() {
      if (values.isEmpty) return 'Keine Matches für diese Auswahl.';
      final minVal = values.reduce(math.min);
      final maxVal = values.reduce(math.max);
      final avgVal = values.reduce((a, b) => a + b) / values.length;
      return 'Letzte ${slice.length} Matches · '
          'Min. ${_formatMetric(minVal)} · '
          'Ø ${_formatMetric(avgVal)} · '
          'Max. ${_formatMetric(maxVal)}';
    }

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
              const DesignText(
                'Performance-Verlauf',
                style: DesignTextStyle.subtitle,
              ),
              DesignTabBar(
                size: DesignTabBarSize.compact,
                expand: false,
                index: _TrendChartStyle.values.indexOf(_trendStyle),
                onChanged: (index) => setState(
                  () => _trendStyle = _TrendChartStyle.values[index],
                ),
                items: <DesignTabBarItem>[
                  for (final style in _TrendChartStyle.values)
                    DesignTabBarItem(
                      icon: style.icon,
                      label: style.label,
                      iconOnly: true,
                    ),
                ],
              ),
            ],
          ),
          SizedBox(height: tokens.spaceSm),
          Wrap(
            spacing: tokens.spaceSm,
            runSpacing: tokens.spaceXs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              DesignTabBar(
                size: DesignTabBarSize.compact,
                scrollable: true,
                index: _TrendMetric.values.indexOf(_trendMetric),
                onChanged: (index) =>
                    setState(() => _trendMetric = _TrendMetric.values[index]),
                items: <DesignTabBarItem>[
                  for (final metric in _TrendMetric.values)
                    DesignTabBarItem(label: metric.label),
                ],
              ),
              if (widget.matches.length > 20)
                DesignTabBar(
                  size: DesignTabBarSize.compact,
                  expand: false,
                  index: _trendCount == 50 ? 1 : 0,
                  onChanged: (index) =>
                      setState(() => _trendCount = index == 1 ? 50 : 20),
                  items: const <DesignTabBarItem>[
                    DesignTabBarItem(label: '20 M'),
                    DesignTabBarItem(label: '50 M'),
                  ],
                ),
            ],
          ),
          SizedBox(height: tokens.spaceXs),
          DesignText(
            statsSubtitle(),
            style: DesignTextStyle.label,
            color: tokens.textLow,
          ),
          SizedBox(height: tokens.spaceMd),
          if (slice.isEmpty)
            DesignText(
              'Keine Match-Daten vorhanden.',
              style: DesignTextStyle.label,
              color: tokens.textLow,
            )
          else if (_trendStyle == _TrendChartStyle.line)
            DesignLineChart(
              height: 165,
              maxLabelFormatter: _formatMetric,
              points: <DesignLinePoint>[
                for (final match in slice)
                  DesignLinePoint(
                    value: _metricValue(match),
                    label:
                        '${match.displayName}'
                        '${match.startTime != null ? ' · ${formatDateInZone(parseApiInstant(match.startTime!), widget.timezone)}' : ''}',
                    valueText: _formatMetric(_metricValue(match)),
                  ),
              ],
            )
          else ...<Widget>[
            DesignBarChart(
              height: 165,
              bars: <DesignBar>[
                for (final match in slice)
                  DesignBar(
                    value: _metricValue(match),
                    color: match.outcome == MatchOutcome.win
                        ? tokens.success
                        : tokens.danger,
                    semanticLabel:
                        '${match.displayName}: ${_formatMetric(_metricValue(match))}',
                  ),
              ],
            ),
            SizedBox(height: tokens.spaceSm),
            Wrap(
              spacing: tokens.spaceSm,
              runSpacing: tokens.spaceXs,
              children: <Widget>[
                DesignBadge(label: 'Sieg', color: tokens.success),
                DesignBadge(label: 'Niederlage', color: tokens.danger),
              ],
            ),
          ],
        ],
      ),
    );
  }

  double _metricValue(DeadlockMatch match) => switch (_trendMetric) {
    _TrendMetric.netWorthPerMin => match.netWorthPerMin,
    _TrendMetric.kda => match.kda,
    _TrendMetric.lastHitsPerMin => match.lastHitsPerMin,
    _TrendMetric.duration => match.matchDurationSeconds / 60.0,
  };

  String _formatMetric(double value) => switch (_trendMetric) {
    _TrendMetric.netWorthPerMin => formatInt(value.round()),
    _TrendMetric.kda => formatDecimal(value, digits: 2),
    _TrendMetric.lastHitsPerMin => formatDecimal(value, digits: 1),
    _TrendMetric.duration => '${value.round()} Min.',
  };
}
