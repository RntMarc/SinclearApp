import 'package:material_ui/material_ui.dart';
import '../../../design/widgets/primitives/design_spinner.dart';

import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_activity_heatmap.dart';
import '../../../design/widgets/composite/design_bar_chart.dart';
import '../../../design/widgets/composite/design_line_chart.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_chip.dart';
import '../models/minecraft_telemetry.dart';
import '../utils/game_format.dart';

/// Darstellungsart für den Aktivitäts- und Spielzeitverlauf.
enum MinecraftActivityChartStyle {
  heatmap('Heatmap'),
  bars('Balken'),
  line('Linie');

  const MinecraftActivityChartStyle(this.label);

  final String label;
}

/// Umschaltbare Aktivitäts-Karte (GitHub-Heatmap, Balken- oder Liniendiagramm)
/// inklusive Zeitraum-Auswahl (`30 T`, `90 T`, `180 T`, `1 J`) und Serien-KPIs.
class MinecraftActivityCard extends StatefulWidget {
  const MinecraftActivityCard({
    required this.activity,
    required this.selectedDays,
    this.onDaysChanged,
    this.isLoading = false,
    this.showPlayerCount = false,
    this.initialStyle = MinecraftActivityChartStyle.heatmap,
    super.key,
  });

  final MinecraftActivity? activity;
  final int selectedDays;
  final ValueChanged<int>? onDaysChanged;
  final bool isLoading;
  final bool showPlayerCount;
  final MinecraftActivityChartStyle initialStyle;

  static const List<int> dayOptions = <int>[30, 90, 180, 365];

  @override
  State<MinecraftActivityCard> createState() => _MinecraftActivityCardState();
}

class _MinecraftActivityCardState extends State<MinecraftActivityCard> {
  late MinecraftActivityChartStyle _style = widget.initialStyle;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final activity = widget.activity;

    return DesignCard(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Expanded(
                child: DesignText(
                  'Aktivität & Spielzeit',
                  style: DesignTextStyle.subtitle,
                ),
              ),
              if (widget.isLoading)
                SizedBox(
                  width: 16,
                  height: 16,
                  child: DesignSpinner(
                    strokeWidth: 2,
                    color: tokens.primary,
                  ),
                ),
            ],
          ),
          SizedBox(height: tokens.spaceSm),
          Wrap(
            spacing: tokens.spaceXs,
            runSpacing: tokens.spaceXs,
            children: <Widget>[
              for (final style in MinecraftActivityChartStyle.values)
                DesignChip(
                  label: style.label,
                  selected: _style == style,
                  onTap: () => setState(() => _style = style),
                ),
              if (widget.onDaysChanged != null) ...<Widget>[
                SizedBox(width: tokens.spaceXs),
                for (final days in MinecraftActivityCard.dayOptions)
                  DesignChip(
                    label: days == 365 ? '1 J' : '$days T',
                    selected: widget.selectedDays == days,
                    onTap: () => widget.onDaysChanged!(days),
                  ),
              ],
            ],
          ),
          SizedBox(height: tokens.spaceMd),
          if (activity == null)
            DesignText(
              widget.isLoading
                  ? 'Aktivitätsdaten werden geladen…'
                  : 'Noch keine Aktivitätsdaten für diesen Zeitraum.',
              style: DesignTextStyle.label,
              color: tokens.textLow,
            )
          else ...<Widget>[
            _summaryStrip(tokens, activity.summary),
            SizedBox(height: tokens.spaceMd),
            _buildChart(activity),
          ],
        ],
      ),
    );
  }

  Widget _summaryStrip(DesignTokens tokens, MinecraftActivitySummary summary) {
    final metrics = <({String label, String value})>[
      (
        label: 'Spielzeit',
        value: formatTicksAsDuration(summary.totalDurationTicks),
      ),
      (label: 'Aktive Tage', value: formatInt(summary.activeDays)),
      (label: 'Sessions', value: formatInt(summary.totalSessions)),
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

  Widget _buildChart(MinecraftActivity activity) {
    final now = DateTime.now();
    final end =
        parseCivilDate(activity.endDate) ??
        DateTime(now.year, now.month, now.day);
    final start =
        parseCivilDate(activity.startDate) ??
        end.subtract(Duration(days: activity.days - 1));

    final byDate = <String, MinecraftActivityDay>{
      for (final day in activity.daily) day.date: day,
    };

    switch (_style) {
      case MinecraftActivityChartStyle.heatmap:
        return DesignActivityHeatmap(
          startDate: start,
          endDate: end,
          days: <DesignHeatmapDay>[
            for (final day in activity.daily)
              if (parseCivilDate(day.date) != null)
                DesignHeatmapDay(
                  date: parseCivilDate(day.date)!,
                  value: day.durationSeconds.toDouble(),
                  detailText: _dayDetail(day),
                ),
          ],
        );

      case MinecraftActivityChartStyle.bars:
        final buckets = _bucketSeries(start, end, byDate);
        return DesignBarChart(
          height: 150,
          emptyLabel: 'Keine Spielzeit in diesem Zeitraum.',
          bars: <DesignBar>[
            for (final bucket in buckets)
              DesignBar(
                value: bucket.durationSeconds.toDouble(),
                label: bucket.label,
                semanticLabel:
                    '${bucket.fullLabel}: '
                    '${formatTicksAsDuration(bucket.durationTicks)}',
              ),
          ],
        );

      case MinecraftActivityChartStyle.line:
        final buckets = _bucketSeries(start, end, byDate);
        return DesignLineChart(
          height: 150,
          emptyLabel: 'Keine Spielzeit in diesem Zeitraum.',
          maxLabelFormatter: (maxSec) =>
              formatTicksAsDuration((maxSec * 20).round()),
          points: <DesignLinePoint>[
            for (final bucket in buckets)
              DesignLinePoint(
                value: bucket.durationSeconds.toDouble(),
                label: bucket.fullLabel,
                valueText: formatTicksAsDuration(bucket.durationTicks),
              ),
          ],
        );
    }
  }

  String _dayDetail(MinecraftActivityDay day) {
    final parts = <String>[
      formatTicksAsDuration(day.durationTicks),
      '${day.sessionCount} ${day.sessionCount == 1 ? 'Session' : 'Sessions'}',
      if (widget.showPlayerCount)
        '${day.playerCount} ${day.playerCount == 1 ? 'Spieler' : 'Spieler'}',
    ];
    return parts.join(' · ');
  }

  /// Gruppiert bei langen Zeiträumen (>= 60 Tage) wochenweise, damit Balken-
  /// und Liniendiagramm lesbar bleiben.
  List<_SeriesBucket> _bucketSeries(
    DateTime start,
    DateTime end,
    Map<String, MinecraftActivityDay> byDate,
  ) {
    final totalDays = end.difference(start).inDays + 1;
    if (totalDays <= 0) return const <_SeriesBucket>[];

    final weekly = totalDays >= 60;
    final step = weekly ? 7 : 1;
    final buckets = <_SeriesBucket>[];

    var cursor = start;
    var index = 0;
    while (!cursor.isAfter(end)) {
      var ticks = 0;
      var seconds = 0;
      final bucketEnd = cursor.add(Duration(days: step - 1));
      final actualEnd = bucketEnd.isAfter(end) ? end : bucketEnd;
      for (
        var day = cursor;
        !day.isAfter(actualEnd);
        day = day.add(const Duration(days: 1))
      ) {
        final key =
            '${day.year}-${day.month.toString().padLeft(2, '0')}-'
            '${day.day.toString().padLeft(2, '0')}';
        final entry = byDate[key];
        if (entry != null) {
          ticks += entry.durationTicks;
          seconds += entry.durationSeconds;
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
        _SeriesBucket(
          label: shortLabel,
          fullLabel: fullLabel,
          durationTicks: ticks,
          durationSeconds: seconds,
        ),
      );
      cursor = cursor.add(Duration(days: step));
      index++;
    }

    return buckets;
  }
}

class _SeriesBucket {
  const _SeriesBucket({
    required this.label,
    required this.fullLabel,
    required this.durationTicks,
    required this.durationSeconds,
  });

  final String label;
  final String fullLabel;
  final int durationTicks;
  final int durationSeconds;
}
