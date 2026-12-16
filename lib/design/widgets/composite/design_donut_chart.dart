import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../theme/design_theme.dart';
import '../foundation/design_text.dart';

/// Ein Segment im [DesignDonutChart].
class DesignDonutSlice {
  const DesignDonutSlice({
    required this.label,
    required this.value,
    required this.valueText,
    this.color,
  });

  final String label;
  final double value;
  final String valueText;
  final Color? color;
}

/// Interaktives Donut-/Kreisdiagramm für homogene Verteilungen (100 % Anteile).
///
/// Ohne externe Chart-Dependency; wählt Farben automatisch aus dem aktiven
/// [DesignTokens]-Theme, wenn keine Segmentfarbe übergeben wurde.
class DesignDonutChart extends StatefulWidget {
  const DesignDonutChart({
    required this.slices,
    this.centerTitle,
    this.centerSubtitle,
    this.size = 152,
    this.strokeWidth = 22,
    this.emptyLabel = 'Keine Daten vorhanden.',
    super.key,
  });

  final List<DesignDonutSlice> slices;
  final String? centerTitle;
  final String? centerSubtitle;
  final double size;
  final double strokeWidth;
  final String emptyLabel;

  @override
  State<DesignDonutChart> createState() => _DesignDonutChartState();
}

class _DesignDonutChartState extends State<DesignDonutChart> {
  int? _selectedIndex;

  @override
  void didUpdateWidget(covariant DesignDonutChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_selectedIndex != null && _selectedIndex! >= widget.slices.length) {
      _selectedIndex = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final nonZero = widget.slices
        .where((slice) => slice.value > 0 && slice.value.isFinite)
        .toList(growable: false);
    if (nonZero.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: tokens.spaceMd),
        child: DesignText(
          widget.emptyLabel,
          style: DesignTextStyle.label,
          color: tokens.textLow,
        ),
      );
    }

    final total = nonZero.fold<double>(0, (sum, slice) => sum + slice.value);
    final palette = _palette(tokens);
    final selected = _selectedIndex != null && _selectedIndex! < nonZero.length
        ? nonZero[_selectedIndex!]
        : null;
    final centerPrimary = selected?.valueText ?? widget.centerTitle ?? '';
    final centerSecondary = selected?.label ?? widget.centerSubtitle ?? '';

    final donut = SizedBox(
      width: widget.size,
      height: widget.size,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          CustomPaint(
            size: Size.square(widget.size),
            painter: _DonutPainter(
              values: <double>[for (final slice in nonZero) slice.value],
              colors: <Color>[
                for (var i = 0; i < nonZero.length; i++)
                  nonZero[i].color ?? palette[i % palette.length],
              ],
              total: total,
              strokeWidth: widget.strokeWidth,
              selectedIndex: _selectedIndex,
              trackColor: tokens.surfaceVariant,
            ),
          ),
          Padding(
            padding: EdgeInsets.all(widget.strokeWidth + 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (centerPrimary.isNotEmpty)
                  DesignText(
                    centerPrimary,
                    style: DesignTextStyle.subtitle,
                    color: tokens.textHigh,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                  ),
                if (centerSecondary.isNotEmpty)
                  DesignText(
                    centerSecondary,
                    style: DesignTextStyle.label,
                    color: tokens.textLow,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                  ),
              ],
            ),
          ),
        ],
      ),
    );

    final legend = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (var i = 0; i < nonZero.length; i++)
          _legendRow(
            tokens: tokens,
            slice: nonZero[i],
            color: nonZero[i].color ?? palette[i % palette.length],
            fraction: total <= 0 ? 0 : nonZero[i].value / total,
            selected: _selectedIndex == i,
            onTap: () =>
                setState(() => _selectedIndex = _selectedIndex == i ? null : i),
          ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 420) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              donut,
              SizedBox(width: tokens.spaceLg),
              Expanded(child: legend),
            ],
          );
        }
        return Column(
          children: <Widget>[
            donut,
            SizedBox(height: tokens.spaceMd),
            legend,
          ],
        );
      },
    );
  }

  Widget _legendRow({
    required DesignTokens tokens,
    required DesignDonutSlice slice,
    required Color color,
    required double fraction,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final pct = '${(fraction * 100).round()} %';
    return Semantics(
      button: true,
      selected: selected,
      label: '${slice.label}: ${slice.valueText} ($pct)',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: tokens.spaceSm,
            vertical: tokens.spaceXs,
          ),
          decoration: BoxDecoration(
            color: selected
                ? tokens.surfaceVariant.withValues(alpha: 0.8)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(tokens.radiusSm),
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              SizedBox(width: tokens.spaceSm),
              Expanded(
                child: DesignText(
                  slice.label,
                  style: DesignTextStyle.body,
                  color: tokens.textHigh,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              SizedBox(width: tokens.spaceSm),
              DesignText(
                slice.valueText,
                style: DesignTextStyle.label,
                color: tokens.textHigh,
              ),
              SizedBox(width: tokens.spaceXs),
              SizedBox(
                width: 38,
                child: DesignText(
                  pct,
                  style: DesignTextStyle.label,
                  color: tokens.textLow,
                  textAlign: TextAlign.end,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static List<Color> _palette(DesignTokens tokens) => <Color>[
    tokens.primary,
    tokens.accentA,
    tokens.secondary,
    tokens.success,
    tokens.warning,
    tokens.accentB,
    tokens.danger,
  ];
}

class _DonutPainter extends CustomPainter {
  const _DonutPainter({
    required this.values,
    required this.colors,
    required this.total,
    required this.strokeWidth,
    required this.selectedIndex,
    required this.trackColor,
  });

  final List<double> values;
  final List<Color> colors;
  final double total;
  final double strokeWidth;
  final int? selectedIndex;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;
    if (radius <= 0 || total <= 0) return;

    final trackPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..color = trackColor.withValues(alpha: 0.45);
    canvas.drawCircle(center, radius, trackPaint);

    final rect = Rect.fromCircle(center: center, radius: radius);
    final gap = values.length > 1 ? 0.03 : 0.0;
    var startAngle = -math.pi / 2;

    for (var i = 0; i < values.length; i++) {
      final rawSweep = (values[i] / total) * math.pi * 2;
      final sweep = math.max(0.01, rawSweep - gap);
      final isSelected = selectedIndex == i;
      final isDimmed = selectedIndex != null && !isSelected;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = isSelected ? strokeWidth + 3 : strokeWidth
        ..strokeCap = StrokeCap.butt
        ..color = isDimmed ? colors[i].withValues(alpha: 0.35) : colors[i];

      canvas.drawArc(rect, startAngle + gap / 2, sweep, false, paint);
      startAngle += rawSweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter oldDelegate) =>
      oldDelegate.values != values ||
      oldDelegate.colors != colors ||
      oldDelegate.selectedIndex != selectedIndex ||
      oldDelegate.total != total;
}
