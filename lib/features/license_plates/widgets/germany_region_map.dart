import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_badge.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../models/license_plate_models.dart';
import '../utils/license_plate_geo.dart';
import '../utils/license_plate_stats.dart';

/// Visueller Füllstatus einer Region auf der Deutschland- bzw. Landkreiskarte.
class RegionFillInfo {
  const RegionFillInfo({
    required this.name,
    required this.caught,
    required this.total,
    this.subtitle,
  });

  final String name;
  final int caught;
  final int total;
  final String? subtitle;

  double get fraction => total > 0 ? (caught / total).clamp(0.0, 1.0) : 0.0;
  int get percent => (fraction * 100).round();
  bool get isComplete => total > 0 && caught >= total;
  bool get isStarted => caught > 0;
}

/// Kompakte Silhouette eines einzelnen Bundeslands (für die Sammlungs-Karten).
///
/// Solid gefüllt bei 100 %, diagonal gestreift bei begonnen (< 100 %),
/// neutral bei 0 %. Optional mit Häkchen-Badge bei Abschluss.
class SubdivisionSilhouette extends StatelessWidget {
  const SubdivisionSilhouette({
    required this.region,
    required this.caught,
    required this.total,
    this.size = 56,
    this.showCheckmark = true,
    super.key,
  });

  final GeoRegion? region;
  final int caught;
  final int total;
  final double size;
  final bool showCheckmark;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final complete = total > 0 && caught >= total;
    final started = caught > 0;

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: complete
                  ? tokens.success.withValues(alpha: 0.14)
                  : started
                  ? tokens.primary.withValues(alpha: 0.10)
                  : tokens.surfaceVariant,
            ),
            padding: EdgeInsets.all(size * 0.14),
            child: region == null
                ? Icon(
                    Icons.map_outlined,
                    size: size * 0.45,
                    color: complete
                        ? tokens.success
                        : started
                        ? tokens.primary
                        : tokens.textLow,
                  )
                : CustomPaint(
                    painter: _GeoMapPainter(
                      regions: <GeoRegion>[region!],
                      bounds: region!.bounds,
                      fills: <String, RegionFillInfo>{
                        region!.id: RegionFillInfo(
                          name: region!.name,
                          caught: caught,
                          total: total,
                        ),
                      },
                      tokens: tokens,
                      strokeWidth: 1.1,
                      stripeSpacing: 5,
                    ),
                  ),
          ),
          if (showCheckmark && complete)
            Positioned(
              right: -2,
              bottom: -2,
              child: Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: tokens.success,
                  border: Border.all(color: tokens.surface, width: 2),
                ),
                child: Icon(
                  Icons.check_rounded,
                  size: 12,
                  color: DesignTokens.contrastForeground(tokens.success),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Interaktive Vektor-Karte für Deutschland (16 Bundesländer) mit Drill-Down
/// in die 400 Landkreise & kreisfreien Städte.
///
/// - **Komplett (100 %):** solide `tokens.success`-Füllung
/// - **Begonnen (1–99 %):** diagonal schraffiert (`tokens.primary`)
/// - **Offen (0 %):** neutrales `tokens.surfaceVariant`
class GermanyRegionMap extends StatefulWidget {
  const GermanyRegionMap({
    required this.geo,
    required this.catalog,
    required this.caughtPlateIds,
    this.selectedState,
    this.onStateChanged,
    this.onOpenSubdivisionPlates,
    this.onOpenDistrictPlates,
    this.interactive = true,
    this.showLegend = true,
    this.height = 360,
    super.key,
  });

  final GermanyGeoData geo;
  final List<LicensePlateCatalogItem> catalog;
  final Set<String> caughtPlateIds;

  /// Wenn gesetzt, zeigt die Karte alle Landkreise dieses Bundeslands.
  final String? selectedState;
  final ValueChanged<String?>? onStateChanged;
  final ValueChanged<String>? onOpenSubdivisionPlates;
  final void Function(
    String stateName,
    String districtName,
    List<String> plateIds,
  )?
  onOpenDistrictPlates;
  final bool interactive;
  final bool showLegend;
  final double? height;

  @override
  State<GermanyRegionMap> createState() => _GermanyRegionMapState();
}

class _GermanyRegionMapState extends State<GermanyRegionMap> {
  final TransformationController _transform = TransformationController();
  String? _selectedRegionId;

  @override
  void didUpdateWidget(covariant GermanyRegionMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedState != widget.selectedState) {
      _selectedRegionId = null;
      _transform.value = Matrix4.identity();
    }
  }

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  Map<String, RegionFillInfo> _buildStateFills() {
    final counts = <String, ({int c, int t})>{};
    for (final item in widget.catalog) {
      final prev = counts[item.subdivision] ?? (c: 0, t: 0);
      counts[item.subdivision] = (
        c: prev.c + (widget.caughtPlateIds.contains(item.id) ? 1 : 0),
        t: prev.t + 1,
      );
    }
    final result = <String, RegionFillInfo>{};
    for (final state in widget.geo.states) {
      final pair = counts[state.name] ?? (c: 0, t: 0);
      result[state.id] = RegionFillInfo(
        name: state.name,
        caught: pair.c,
        total: pair.t,
      );
    }
    return result;
  }

  Map<String, DistrictPlateProgress> _buildDistrictProgress(String stateName) {
    return widget.geo.computeDistrictProgress(
      stateName: stateName,
      items: widget.catalog,
      idOf: (i) => (i as LicensePlateCatalogItem).id,
      regionNameOf: (i) => (i as LicensePlateCatalogItem).regionName,
      subdivisionOf: (i) => (i as LicensePlateCatalogItem).subdivision,
      caughtPlateIds: widget.caughtPlateIds,
    );
  }

  void _handleTap(
    Offset localPos,
    Size size,
    List<GeoRegion> regions,
    GeoBounds bounds,
  ) {
    if (!widget.interactive) return;
    final geoPt = _screenToGeo(localPos, size, bounds);
    // City-Districts (kleiner) zuerst prüfen, damit Städte in Landkreisen treffbar sind.
    final ordered = List<GeoRegion>.from(regions)
      ..sort((a, b) {
        if (a.isCity != b.isCity) return a.isCity ? -1 : 1;
        return 0;
      });
    for (final region in ordered) {
      if (region.containsPoint(geoPt.lng, geoPt.lat)) {
        setState(() {
          _selectedRegionId = _selectedRegionId == region.id ? null : region.id;
        });
        return;
      }
    }
    setState(() => _selectedRegionId = null);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final activeState = widget.selectedState;
    final isDrillDown = activeState != null && activeState.isNotEmpty;

    final regions = isDrillDown
        ? widget.geo.districtsForState(activeState)
        : widget.geo.states;
    final bounds = isDrillDown && regions.isNotEmpty
        ? GeoBounds.unionOf(regions.map((r) => r.bounds))
        : widget.geo.stateBounds;

    final Map<String, RegionFillInfo> fills;
    final Map<String, DistrictPlateProgress> districtMap;
    if (isDrillDown) {
      districtMap = _buildDistrictProgress(activeState);
      fills = <String, RegionFillInfo>{
        for (final entry in districtMap.entries)
          entry.key: RegionFillInfo(
            name: entry.value.region.name,
            caught: entry.value.caughtCount,
            total: entry.value.totalCount,
            subtitle: entry.value.region.type,
          ),
      };
    } else {
      districtMap = const <String, DistrictPlateProgress>{};
      fills = _buildStateFills();
    }

    final selectedRegion = _selectedRegionId != null
        ? regions.where((r) => r.id == _selectedRegionId).firstOrNull
        : null;
    final selectedFill = selectedRegion != null
        ? fills[selectedRegion.id]
        : null;

    final mapCanvas = LayoutBuilder(
      builder: (ctx, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        final painter = CustomPaint(
          size: size,
          painter: _GeoMapPainter(
            regions: regions,
            bounds: bounds,
            fills: fills,
            selectedRegionId: _selectedRegionId,
            tokens: tokens,
            strokeWidth: isDrillDown ? 0.9 : 1.35,
            stripeSpacing: isDrillDown ? 6.5 : 8.5,
          ),
        );
        if (!widget.interactive) return painter;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (details) =>
              _handleTap(details.localPosition, size, regions, bounds),
          child: painter,
        );
      },
    );

    final mapArea = Stack(
      children: <Widget>[
        Positioned.fill(
          child: widget.interactive
              ? InteractiveViewer(
                  transformationController: _transform,
                  minScale: 1,
                  maxScale: 5,
                  child: mapCanvas,
                )
              : mapCanvas,
        ),
        if (widget.interactive && isDrillDown)
          Positioned(
            left: tokens.spaceSm,
            top: tokens.spaceSm,
            child: DesignButton(
              label: 'Deutschland',
              icon: Icons.arrow_back_rounded,
              variant: DesignButtonVariant.outlined,
              onPressed: () => widget.onStateChanged?.call(null),
            ),
          ),
        if (widget.interactive)
          Positioned(
            right: tokens.spaceSm,
            top: tokens.spaceSm,
            child: DesignIconButton(
              icon: Icons.fit_screen_rounded,
              tinted: true,
              tooltip: 'Ansicht zurücksetzen',
              semanticLabel: 'Ansicht zurücksetzen',
              onPressed: () => _transform.value = Matrix4.identity(),
            ),
          ),
        Positioned(
          right: tokens.spaceSm,
          bottom: tokens.spaceXs,
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: tokens.spaceSm,
              vertical: tokens.spaceXs / 2,
            ),
            decoration: BoxDecoration(
              color: tokens.surface.withValues(alpha: 0.82),
              borderRadius: BorderRadius.circular(tokens.radiusPill),
            ),
            child: DesignText(
              widget.geo.attribution,
              style: DesignTextStyle.label,
              color: tokens.textLow,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: widget.height != null ? MainAxisSize.min : MainAxisSize.max,
      children: <Widget>[
        if (widget.height != null)
          SizedBox(height: widget.height, child: mapArea)
        else
          Expanded(child: mapArea),
        if (widget.showLegend) ...<Widget>[
          SizedBox(height: tokens.spaceSm),
          Wrap(
            spacing: tokens.spaceMd,
            runSpacing: tokens.spaceXs,
            alignment: WrapAlignment.center,
            children: <Widget>[
              _LegendSwatch(
                label: 'Komplett',
                kind: _SwatchKind.complete,
                tokens: tokens,
              ),
              _LegendSwatch(
                label: 'Begonnen',
                kind: _SwatchKind.started,
                tokens: tokens,
              ),
              _LegendSwatch(
                label: 'Offen',
                kind: _SwatchKind.empty,
                tokens: tokens,
              ),
            ],
          ),
        ],
        if (widget.interactive &&
            selectedRegion != null &&
            selectedFill != null) ...<Widget>[
          SizedBox(height: tokens.spaceSm),
          DesignCard(
            margin: EdgeInsets.zero,
            padding: EdgeInsets.all(tokens.spaceMd),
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
                            selectedRegion.name,
                            style: DesignTextStyle.subtitle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (selectedFill.subtitle != null)
                            DesignText(
                              selectedFill.subtitle!,
                              style: DesignTextStyle.label,
                              color: tokens.textLow,
                            ),
                        ],
                      ),
                    ),
                    SizedBox(width: tokens.spaceSm),
                    DesignBadge(
                      label: '${selectedFill.caught} / ${selectedFill.total}',
                      color: selectedFill.isComplete
                          ? tokens.success
                          : selectedFill.isStarted
                          ? tokens.primary
                          : tokens.surfaceVariant,
                    ),
                  ],
                ),
                SizedBox(height: tokens.spaceSm),
                DesignText(
                  selectedFill.total == 0
                      ? 'Keine Kennzeichen zugeordnet.'
                      : selectedFill.isComplete
                      ? 'Vollständig gesammelt!'
                      : '${selectedFill.percent} % gesammelt',
                  style: DesignTextStyle.label,
                  color: selectedFill.isComplete
                      ? tokens.success
                      : tokens.textLow,
                ),
                SizedBox(height: tokens.spaceMd),
                Row(
                  children: <Widget>[
                    if (!isDrillDown) ...<Widget>[
                      Expanded(
                        child: DesignButton(
                          label: 'Landkreise',
                          icon: Icons.zoom_in_map_rounded,
                          fullWidth: true,
                          onPressed: () {
                            widget.onStateChanged?.call(selectedRegion.name);
                          },
                        ),
                      ),
                      if (widget.onOpenSubdivisionPlates != null) ...<Widget>[
                        SizedBox(width: tokens.spaceSm),
                        Expanded(
                          child: DesignButton(
                            label: 'Liste öffnen',
                            icon: Icons.list_rounded,
                            variant: DesignButtonVariant.outlined,
                            fullWidth: true,
                            onPressed: () => widget.onOpenSubdivisionPlates!(
                              selectedRegion.name,
                            ),
                          ),
                        ),
                      ],
                    ] else if (widget.onOpenDistrictPlates != null) ...<Widget>[
                      Expanded(
                        child: DesignButton(
                          label: 'Kennzeichen anzeigen',
                          icon: Icons.list_rounded,
                          fullWidth: true,
                          onPressed: () {
                            final d = districtMap[selectedRegion.id];
                            widget.onOpenDistrictPlates!(
                              activeState,
                              selectedRegion.name,
                              d?.plateIds ?? const <String>[],
                            );
                          },
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

enum _SwatchKind { complete, started, empty }

class _LegendSwatch extends StatelessWidget {
  const _LegendSwatch({
    required this.label,
    required this.kind,
    required this.tokens,
  });

  final String label;
  final _SwatchKind kind;
  final DesignTokens tokens;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        SizedBox(
          width: 16,
          height: 16,
          child: CustomPaint(
            painter: _SwatchPainter(kind: kind, tokens: tokens),
          ),
        ),
        SizedBox(width: tokens.spaceXs),
        DesignText(label, style: DesignTextStyle.label, color: tokens.textLow),
      ],
    );
  }
}

class _SwatchPainter extends CustomPainter {
  const _SwatchPainter({required this.kind, required this.tokens});

  final _SwatchKind kind;
  final DesignTokens tokens;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(4));
    canvas.save();
    canvas.clipRRect(rrect);
    switch (kind) {
      case _SwatchKind.complete:
        canvas.drawRect(rect, Paint()..color = tokens.success);
      case _SwatchKind.started:
        canvas.drawRect(
          rect,
          Paint()..color = tokens.primary.withValues(alpha: 0.20),
        );
        final stripe = Paint()
          ..color = tokens.primary
          ..strokeWidth = 2.2;
        for (double x = -size.height; x < size.width + size.height; x += 6) {
          canvas.drawLine(
            Offset(x, size.height),
            Offset(x + size.height, 0),
            stripe,
          );
        }
      case _SwatchKind.empty:
        canvas.drawRect(rect, Paint()..color = tokens.surfaceVariant);
    }
    canvas.restore();
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = tokens.border
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(covariant _SwatchPainter oldDelegate) =>
      oldDelegate.kind != kind || oldDelegate.tokens != tokens;
}

class _MapProjection {
  const _MapProjection({
    required this.minLng,
    required this.minMy,
    required this.scale,
    required this.offsetX,
    required this.offsetY,
    required this.height,
  });

  final double minLng;
  final double minMy;
  final double scale;
  final double offsetX;
  final double offsetY;
  final double height;

  Offset toScreen(double lng, double lat) {
    final x = offsetX + (lng - minLng) * scale;
    final y = height - (offsetY + (mercatorY(lat) - minMy) * scale);
    return Offset(x, y);
  }

  OffsetPoint toGeo(Offset p) {
    final lng = (p.dx - offsetX) / scale + minLng;
    final myDeg = (height - p.dy - offsetY) / scale + minMy;
    final myRad = myDeg * math.pi / 180.0;
    final lat =
        (2 * math.atan(math.exp(myRad)) - math.pi / 2) * 180.0 / math.pi;
    return OffsetPoint(lng, lat);
  }
}

_MapProjection _computeProjection(Size size, GeoBounds bounds) {
  const pad = 12.0;
  final usableW = math.max(1.0, size.width - pad * 2);
  final usableH = math.max(1.0, size.height - pad * 2);
  final minMy = mercatorY(bounds.minLat);
  final maxMy = mercatorY(bounds.maxLat);
  final geoW = math.max(0.001, bounds.width);
  final geoH = math.max(0.001, maxMy - minMy);
  final scale = math.min(usableW / geoW, usableH / geoH);
  final offsetX = (size.width - geoW * scale) / 2;
  final offsetY = (size.height - geoH * scale) / 2;
  return _MapProjection(
    minLng: bounds.minLng,
    minMy: minMy,
    scale: scale,
    offsetX: offsetX,
    offsetY: offsetY,
    height: size.height,
  );
}

OffsetPoint _screenToGeo(Offset pos, Size size, GeoBounds bounds) =>
    _computeProjection(size, bounds).toGeo(pos);

class _GeoMapPainter extends CustomPainter {
  const _GeoMapPainter({
    required this.regions,
    required this.bounds,
    required this.fills,
    required this.tokens,
    this.selectedRegionId,
    this.strokeWidth = 1.2,
    this.stripeSpacing = 8.0,
  });

  final List<GeoRegion> regions;
  final GeoBounds bounds;
  final Map<String, RegionFillInfo> fills;
  final DesignTokens tokens;
  final String? selectedRegionId;
  final double strokeWidth;
  final double stripeSpacing;

  @override
  void paint(Canvas canvas, Size size) {
    final proj = _computeProjection(size, bounds);

    // Draw larger districts first, smaller cities on top so enclaves stay visible.
    final ordered = List<GeoRegion>.from(regions)
      ..sort((a, b) {
        if (a.isCity != b.isCity) return a.isCity ? 1 : -1;
        return 0;
      });

    Path? selectedPath;
    for (final region in ordered) {
      final path = _buildRegionPath(region, proj);
      final info = fills[region.id];
      final isComplete = info?.isComplete ?? false;
      final isStarted = info?.isStarted ?? false;

      if (isComplete) {
        canvas.drawPath(path, Paint()..color = tokens.success);
      } else if (isStarted) {
        final fraction = info!.fraction;
        final bgAlpha = (0.14 + fraction * 0.24).clamp(0.14, 0.38);
        canvas.drawPath(
          path,
          Paint()..color = tokens.primary.withValues(alpha: bgAlpha),
        );
        // Diagonal hatch stripes clipped cleanly to the region polygon.
        final pathBounds = path.getBounds();
        canvas.save();
        canvas.clipPath(path);
        final stripePaint = Paint()
          ..color = tokens.primary.withValues(alpha: 0.72)
          ..strokeWidth = (1.6 + fraction * 1.4).clamp(1.6, 3.0)
          ..isAntiAlias = true;
        final h = pathBounds.height;
        final startX = pathBounds.left - h;
        final endX = pathBounds.right + h;
        for (double x = startX; x <= endX; x += stripeSpacing) {
          canvas.drawLine(
            Offset(x, pathBounds.bottom + 2),
            Offset(x + h + 4, pathBounds.top - 2),
            stripePaint,
          );
        }
        canvas.restore();
      } else {
        canvas.drawPath(path, Paint()..color = tokens.surfaceVariant);
      }

      canvas.drawPath(
        path,
        Paint()
          ..color = tokens.surface
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth
          ..strokeJoin = StrokeJoin.round,
      );

      if (region.id == selectedRegionId) {
        selectedPath = path;
      }
    }

    if (selectedPath != null) {
      canvas.drawPath(
        selectedPath,
        Paint()
          ..color = tokens.textHigh
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth * 2.0
          ..strokeJoin = StrokeJoin.round,
      );
    }
  }

  Path _buildRegionPath(GeoRegion region, _MapProjection proj) {
    final path = Path()..fillType = PathFillType.evenOdd;
    for (final rings in region.polygons) {
      for (final ring in rings) {
        if (ring.isEmpty) continue;
        final first = proj.toScreen(ring.first.lng, ring.first.lat);
        path.moveTo(first.dx, first.dy);
        for (var i = 1; i < ring.length; i++) {
          final p = proj.toScreen(ring[i].lng, ring[i].lat);
          path.lineTo(p.dx, p.dy);
        }
        path.close();
      }
    }
    return path;
  }

  @override
  bool shouldRepaint(covariant _GeoMapPainter oldDelegate) =>
      oldDelegate.regions != regions ||
      oldDelegate.fills != fills ||
      oldDelegate.selectedRegionId != selectedRegionId ||
      oldDelegate.tokens != tokens;
}

/// Hilfsfunktion, um eine kompakte Übersichtskarte mit allen Bundesländern
/// im Profil/Fortschritt anzuzeigen (nutzt [SubdivisionProgress]).
class GermanyMiniSilhouette extends StatelessWidget {
  const GermanyMiniSilhouette({
    required this.geo,
    required this.stats,
    this.size = 112,
    super.key,
  });

  final GermanyGeoData geo;
  final LicensePlateStats stats;
  final double size;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final fills = <String, RegionFillInfo>{
      for (final state in geo.states)
        state.id: () {
          final p = stats.progressForSubdivision(state.name);
          return RegionFillInfo(
            name: state.name,
            caught: p?.caught ?? 0,
            total: p?.total ?? 0,
          );
        }(),
    };
    return SizedBox(
      width: size,
      height: size,
      child: Opacity(
        opacity: 0.42,
        child: CustomPaint(
          painter: _GeoMapPainter(
            regions: geo.states,
            bounds: geo.stateBounds,
            fills: fills,
            tokens: tokens,
            strokeWidth: 0.8,
            stripeSpacing: 6,
          ),
        ),
      ),
    );
  }
}
