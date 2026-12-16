import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../theme/design_theme.dart';
import '../foundation/design_text.dart';

/// Ein Datenpunkt im [DesignLineChart].
class DesignLinePoint {
  const DesignLinePoint({
    required this.value,
    required this.label,
    this.valueText,
  });

  final double value;
  final String label;
  final String? valueText;
}

/// Linien-/Flächendiagramm für zeitliche Verläufe (z. B. Spielzeit pro Tag
/// oder Session-Dauern), ohne externe Chart-Dependency.
class DesignLineChart extends StatefulWidget {
  const DesignLineChart({
    required this.points,
    this.height = 160,
    this.maxLabelFormatter,
    this.emptyLabel = 'Keine Verlaufsdaten vorhanden.',
    super.key,
  });

  final List<DesignLinePoint> points;
  final double height;
  final String Function(double maxValue)? maxLabelFormatter;
  final String emptyLabel;

  @override
  State<DesignLineChart> createState() => _DesignLineChartState();
}

class _DesignLineChartState extends State<DesignLineChart> {
  int? _selectedIndex;

  @override
  void didUpdateWidget(covariant DesignLineChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_selectedIndex != null && _selectedIndex! >= widget.points.length) {
      _selectedIndex = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    if (widget.points.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: tokens.spaceLg),
        child: DesignText(
          widget.emptyLabel,
          style: DesignTextStyle.label,
          color: tokens.textLow,
        ),
      );
    }

    var maxValue = 0.0;
    for (final point in widget.points) {
      if (point.value > maxValue) maxValue = point.value;
    }
    if (maxValue <= 0) maxValue = 1;

    final selected =
        _selectedIndex != null && _selectedIndex! < widget.points.length
        ? widget.points[_selectedIndex!]
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: DesignText(
                selected == null
                    ? 'Tippe auf die Linie für Einzelwerte'
                    : '${selected.label}: '
                          '${selected.valueText ?? selected.value.toStringAsFixed(0)}',
                style: DesignTextStyle.label,
                color: selected == null ? tokens.textLow : tokens.textHigh,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (widget.maxLabelFormatter != null)
              DesignText(
                'Max ${widget.maxLabelFormatter!(maxValue)}',
                style: DesignTextStyle.label,
                color: tokens.textLow,
              ),
          ],
        ),
        SizedBox(height: tokens.spaceSm),
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (details) =>
                  _selectAt(details.localPosition.dx, width),
              onHorizontalDragUpdate: (details) =>
                  _selectAt(details.localPosition.dx, width),
              child: SizedBox(
                height: widget.height,
                width: width,
                child: CustomPaint(
                  painter: _LineChartPainter(
                    points: widget.points,
                    maxValue: maxValue,
                    selectedIndex: _selectedIndex,
                    lineColor: tokens.primary,
                    gridColor: tokens.divider,
                    dotFill: tokens.surface,
                  ),
                ),
              ),
            );
          },
        ),
        SizedBox(height: tokens.spaceXs),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            DesignText(
              widget.points.first.label,
              style: DesignTextStyle.label,
              color: tokens.textLow,
            ),
            if (widget.points.length >= 3)
              DesignText(
                widget.points[widget.points.length ~/ 2].label,
                style: DesignTextStyle.label,
                color: tokens.textLow,
              ),
            if (widget.points.length >= 2)
              DesignText(
                widget.points.last.label,
                style: DesignTextStyle.label,
                color: tokens.textLow,
              ),
          ],
        ),
      ],
    );
  }

  void _selectAt(double dx, double width) {
    if (widget.points.isEmpty || width <= 0) return;
    if (widget.points.length == 1) {
      setState(() => _selectedIndex = 0);
      return;
    }
    final fraction = (dx / width).clamp(0.0, 1.0);
    final idx = (fraction * (widget.points.length - 1)).round();
    setState(() => _selectedIndex = idx);
  }
}

class _LineChartPainter extends CustomPainter {
  const _LineChartPainter({
    required this.points,
    required this.maxValue,
    required this.selectedIndex,
    required this.lineColor,
    required this.gridColor,
    required this.dotFill,
  });

  final List<DesignLinePoint> points;
  final double maxValue;
  final int? selectedIndex;
  final Color lineColor;
  final Color gridColor;
  final Color dotFill;

  @override
  void paint(Canvas canvas, Size size) {
    const padTop = 8.0;
    const padBottom = 6.0;
    const padX = 6.0;
    final usableWidth = math.max(1.0, size.width - padX * 2);
    final usableHeight = math.max(1.0, size.height - padTop - padBottom);

    // Horizontale Hilfslinien (0 %, 50 %, 100 %)
    final gridPaint = Paint()
      ..color = gridColor.withValues(alpha: 0.55)
      ..strokeWidth = 1;
    for (final factor in <double>[0, 0.5, 1]) {
      final y = padTop + usableHeight * factor;
      canvas.drawLine(Offset(padX, y), Offset(size.width - padX, y), gridPaint);
    }

    final coords = <Offset>[];
    for (var i = 0; i < points.length; i++) {
      final x = points.length == 1
          ? padX + usableWidth / 2
          : padX + (i / (points.length - 1)) * usableWidth;
      final normalized = (points[i].value / maxValue).clamp(0.0, 1.0);
      final y = padTop + usableHeight * (1 - normalized);
      coords.add(Offset(x, y));
    }

    if (coords.length >= 2) {
      final linePath = Path()..moveTo(coords.first.dx, coords.first.dy);
      for (var i = 1; i < coords.length; i++) {
        linePath.lineTo(coords[i].dx, coords[i].dy);
      }

      final areaPath = Path.from(linePath)
        ..lineTo(coords.last.dx, padTop + usableHeight)
        ..lineTo(coords.first.dx, padTop + usableHeight)
        ..close();

      final areaPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            lineColor.withValues(alpha: 0.28),
            lineColor.withValues(alpha: 0.02),
          ],
        ).createShader(Rect.fromLTWH(0, padTop, size.width, usableHeight));
      canvas.drawPath(areaPath, areaPaint);

      final strokePaint = Paint()
        ..color = lineColor
        ..strokeWidth = 2.2
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round;
      canvas.drawPath(linePath, strokePaint);
    }

    // Einzelpunkte bei wenigen Datenpunkten oder aktivem Fokus
    final showAllDots = coords.length <= 16;
    for (var i = 0; i < coords.length; i++) {
      final isSelected = selectedIndex == i;
      if (!showAllDots && !isSelected) continue;
      if (isSelected) {
        canvas.drawLine(
          Offset(coords[i].dx, padTop),
          Offset(coords[i].dx, padTop + usableHeight),
          Paint()
            ..color = lineColor.withValues(alpha: 0.4)
            ..strokeWidth = 1.2,
        );
      }
      canvas.drawCircle(
        coords[i],
        isSelected ? 5.0 : 3.0,
        Paint()..color = dotFill,
      );
      canvas.drawCircle(
        coords[i],
        isSelected ? 5.0 : 3.0,
        Paint()
          ..color = lineColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = isSelected ? 2.5 : 1.8,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _LineChartPainter oldDelegate) =>
      oldDelegate.points != points ||
      oldDelegate.maxValue != maxValue ||
      oldDelegate.selectedIndex != selectedIndex ||
      oldDelegate.lineColor != lineColor;
}
