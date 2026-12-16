import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../theme/design_theme.dart';
import '../foundation/design_text.dart';

/// Datenpunkt für einen einzelnen Kalendertag in [DesignActivityHeatmap].
class DesignHeatmapDay {
  const DesignHeatmapDay({
    required this.date,
    required this.value,
    required this.detailText,
  });

  /// Ziviles Datum (`YYYY-MM-DD`, nur Datumsteil wird ausgewertet).
  final DateTime date;

  /// Intensitätswert (>= 0), z. B. Spielzeit in Sekunden.
  final double value;

  /// Formatierter Hinweistext bei Auswahl des Tages.
  final String detailText;
}

/// GitHub-ähnliche Aktivitäts-Heatmap über Wochenspalten (Mo–So).
///
/// Modellfrei und ohne externe Chart-Dependency: Nutzt 5 Intensitätsstufen aus
/// [DesignTokens.surfaceVariant] bis [DesignTokens.primary], scrollt horizontal
/// direkt ans aktuelle Ende und erlaubt das Antippen einzelner Tage für
/// Detailangaben.
class DesignActivityHeatmap extends StatefulWidget {
  const DesignActivityHeatmap({
    required this.startDate,
    required this.endDate,
    required this.days,
    this.emptyDayLabel = 'Keine Aktivität',
    this.cellSize = 13,
    this.cellSpacing = 3,
    super.key,
  });

  final DateTime startDate;
  final DateTime endDate;
  final List<DesignHeatmapDay> days;
  final String emptyDayLabel;
  final double cellSize;
  final double cellSpacing;

  @override
  State<DesignActivityHeatmap> createState() => _DesignActivityHeatmapState();
}

class _DesignActivityHeatmapState extends State<DesignActivityHeatmap> {
  static const List<String> _monthNames = <String>[
    'Jan',
    'Feb',
    'Mär',
    'Apr',
    'Mai',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Okt',
    'Nov',
    'Dez',
  ];

  final ScrollController _scrollController = ScrollController();
  DateTime? _selectedDate;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToEnd());
  }

  @override
  void didUpdateWidget(covariant DesignActivityHeatmap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.endDate != widget.endDate ||
        oldWidget.startDate != widget.startDate) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToEnd());
    }
  }

  void _scrollToEnd() {
    if (!mounted || !_scrollController.hasClients) return;
    _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final start = DateTime(
      widget.startDate.year,
      widget.startDate.month,
      widget.startDate.day,
    );
    final end = DateTime(
      widget.endDate.year,
      widget.endDate.month,
      widget.endDate.day,
    );
    if (end.isBefore(start)) return const SizedBox.shrink();

    final byDay = <String, DesignHeatmapDay>{};
    var maxValue = 0.0;
    for (final entry in widget.days) {
      final key = _dayKey(entry.date);
      byDay[key] = entry;
      if (entry.value > maxValue) maxValue = entry.value;
    }

    // Beginne am Montag der Startwoche, damit die Zeilen immer Mo–So bilden.
    final gridStart = start.subtract(Duration(days: start.weekday - 1));
    final totalDays = end.difference(gridStart).inDays + 1;
    final weekCount = (totalDays / 7).ceil();
    final step = widget.cellSize + widget.cellSpacing;

    final selectedKey = _selectedDate == null ? null : _dayKey(_selectedDate!);
    final selectedDay = selectedKey == null ? null : byDay[selectedKey];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            // Wochentags-Achse (Mo / Mi / Fr)
            Padding(
              padding: EdgeInsets.only(top: 18, right: tokens.spaceSm),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  for (var row = 0; row < 7; row++)
                    SizedBox(
                      height:
                          widget.cellSize + (row < 6 ? widget.cellSpacing : 0),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: DesignText(
                          switch (row) {
                            0 => 'Mo',
                            2 => 'Mi',
                            4 => 'Fr',
                            _ => '',
                          },
                          style: DesignTextStyle.label,
                          color: tokens.textLow,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                controller: _scrollController,
                scrollDirection: Axis.horizontal,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    // Monats-Kopfzeile
                    SizedBox(
                      height: 18,
                      width: weekCount * step,
                      child: Stack(
                        children: _buildMonthLabels(
                          tokens,
                          gridStart,
                          weekCount,
                          step,
                        ),
                      ),
                    ),
                    // Wochen-Spalten × 7 Tage
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        for (var week = 0; week < weekCount; week++)
                          Padding(
                            padding: EdgeInsets.only(
                              right: week < weekCount - 1
                                  ? widget.cellSpacing
                                  : 0,
                            ),
                            child: Column(
                              children: <Widget>[
                                for (
                                  var dayOfWeek = 0;
                                  dayOfWeek < 7;
                                  dayOfWeek++
                                ) ...<Widget>[
                                  _buildCell(
                                    tokens: tokens,
                                    date: gridStart.add(
                                      Duration(days: week * 7 + dayOfWeek),
                                    ),
                                    start: start,
                                    end: end,
                                    entry:
                                        byDay[_dayKey(
                                          gridStart.add(
                                            Duration(
                                              days: week * 7 + dayOfWeek,
                                            ),
                                          ),
                                        )],
                                    maxValue: maxValue,
                                  ),
                                  if (dayOfWeek < 6)
                                    SizedBox(height: widget.cellSpacing),
                                ],
                              ],
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        SizedBox(height: tokens.spaceSm),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: tokens.spaceSm,
          runSpacing: tokens.spaceXs,
          children: <Widget>[
            DesignText(
              _selectedDate == null
                  ? 'Tippe auf einen Tag für Details'
                  : '${_formatDate(_selectedDate!)} · '
                        '${selectedDay?.detailText ?? widget.emptyDayLabel}',
              style: DesignTextStyle.label,
              color: _selectedDate == null ? tokens.textLow : tokens.textHigh,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                DesignText(
                  'Weniger',
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                ),
                SizedBox(width: tokens.spaceXs),
                for (var level = 0; level <= 4; level++)
                  Container(
                    width: 10,
                    height: 10,
                    margin: const EdgeInsets.symmetric(horizontal: 1.5),
                    decoration: BoxDecoration(
                      color: _levelColor(tokens, level),
                      borderRadius: BorderRadius.circular(2.5),
                    ),
                  ),
                SizedBox(width: tokens.spaceXs),
                DesignText(
                  'Mehr',
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  List<Widget> _buildMonthLabels(
    DesignTokens tokens,
    DateTime gridStart,
    int weekCount,
    double step,
  ) {
    final labels = <Widget>[];
    int? lastMonth;
    double lastX = -40;
    for (var week = 0; week < weekCount; week++) {
      final weekDate = gridStart.add(Duration(days: week * 7));
      final x = week * step;
      if (weekDate.month != lastMonth && x - lastX >= 28) {
        lastMonth = weekDate.month;
        lastX = x;
        labels.add(
          Positioned(
            left: x,
            top: 0,
            child: DesignText(
              _monthNames[weekDate.month - 1],
              style: DesignTextStyle.label,
              color: tokens.textLow,
            ),
          ),
        );
      }
    }
    return labels;
  }

  Widget _buildCell({
    required DesignTokens tokens,
    required DateTime date,
    required DateTime start,
    required DateTime end,
    required DesignHeatmapDay? entry,
    required double maxValue,
  }) {
    final outOfRange = date.isBefore(start) || date.isAfter(end);
    if (outOfRange) {
      return SizedBox(width: widget.cellSize, height: widget.cellSize);
    }

    final level = _intensityLevel(entry?.value ?? 0, maxValue);
    final selected =
        _selectedDate != null && _dayKey(_selectedDate!) == _dayKey(date);
    final tooltip =
        '${_formatDate(date)}: ${entry?.detailText ?? widget.emptyDayLabel}';

    return Semantics(
      button: true,
      selected: selected,
      label: tooltip,
      excludeSemantics: true,
      child: Tooltip(
        message: tooltip,
        child: GestureDetector(
          onTap: () => setState(() => _selectedDate = date),
          child: Container(
            width: widget.cellSize,
            height: widget.cellSize,
            decoration: BoxDecoration(
              color: _levelColor(tokens, level),
              borderRadius: BorderRadius.circular(3),
              border: selected
                  ? Border.all(color: tokens.textHigh, width: 1.5)
                  : null,
            ),
          ),
        ),
      ),
    );
  }

  static int _intensityLevel(double value, double maxValue) {
    if (value <= 0 || maxValue <= 0) return 0;
    final ratio = (value / maxValue).clamp(0.0, 1.0);
    if (ratio <= 0.25) return 1;
    if (ratio <= 0.50) return 2;
    if (ratio <= 0.75) return 3;
    return 4;
  }

  static Color _levelColor(DesignTokens tokens, int level) {
    return switch (level) {
      0 => tokens.surfaceVariant.withValues(alpha: 0.75),
      1 => tokens.primary.withValues(alpha: 0.28),
      2 => tokens.primary.withValues(alpha: 0.52),
      3 => tokens.primary.withValues(alpha: 0.76),
      _ => tokens.primary,
    };
  }

  static String _dayKey(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  static String _formatDate(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}.'
      '${date.month.toString().padLeft(2, '0')}.${date.year}';
}

/// Hilfsfunktion, um eine YYYY-MM-DD-Zeichenkette in ein lokales [DateTime]
/// zu parsen (Fallback: [math.max] nicht benötigt, liefert `null` bei Fehler).
DateTime? parseCivilDate(String raw) {
  final parts = raw.split('-');
  if (parts.length != 3) return null;
  final y = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  final d = int.tryParse(parts[2]);
  if (y == null || m == null || d == null) return null;
  return DateTime(
    y,
    math.max(1, math.min(12, m)),
    math.max(1, math.min(31, d)),
  );
}
