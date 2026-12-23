import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../../../core/config/osm_config.dart';
import '../../theme/design_theme.dart';
import 'design_map_attribution.dart';
import '../foundation/design_text.dart';
import '../primitives/design_card.dart';

/// Standard composite widget for map preview and interactive map cards across the app.
class DesignMapCard extends StatelessWidget {
  final LatLng? center;
  final double initialZoom;
  final List<Marker> markers;

  /// Fixed height of the map card. Pass `null` when inside an `Expanded`
  /// or bounded parent to fill the available space.
  final double? height;
  final EdgeInsetsGeometry? margin;
  final bool interactive;
  final VoidCallback? onTap;

  /// Optional callback invoked when the user taps a coordinate on the map.
  final void Function(TapPosition, LatLng)? onMapTap;

  /// Optional controller for programmatic camera movement.
  final MapController? mapController;
  final String emptyMessage;

  const DesignMapCard({
    super.key,
    this.center,
    this.initialZoom = 13.0,
    this.markers = const [],
    this.height = 200.0,
    this.margin = EdgeInsets.zero,
    this.interactive = true,
    this.onTap,
    this.onMapTap,
    this.mapController,
    this.emptyMessage = 'Keine Koordinaten verfügbar',
  });

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);

    LatLng? effectiveCenter = center;
    if (effectiveCenter == null && markers.isNotEmpty) {
      effectiveCenter = markers.first.point;
    }

    if (effectiveCenter == null) {
      return DesignCard(
        useGlass: false,
        margin: margin,
        child: SizedBox(
          height: height,
          child: Center(
            child: DesignText(
              emptyMessage,
              style: DesignTextStyle.label,
              color: tokens.textLow,
            ),
          ),
        ),
      );
    }

    final mapWidget = FlutterMap(
      mapController: mapController,
      options: MapOptions(
        initialCenter: effectiveCenter,
        initialZoom: initialZoom,
        onTap: onMapTap,
        interactionOptions: InteractionOptions(
          flags: interactive
              ? (InteractiveFlag.all & ~InteractiveFlag.rotate)
              : InteractiveFlag.none,
        ),
      ),
      children: [
        TileLayer(
          urlTemplate: OsmConfig.tileUrlTemplate,
          userAgentPackageName: OsmConfig.tileUserAgent,
          tileProvider: osmTileProvider(),
        ),
        if (markers.isNotEmpty) MarkerLayer(markers: markers),
        const DesignMapAttribution(),
      ],
    );

    final content = ClipRRect(
      borderRadius: BorderRadius.circular(tokens.radiusLg),
      child: onTap != null
          ? GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              child: interactive
                  ? mapWidget
                  : AbsorbPointer(child: mapWidget),
            )
          : mapWidget,
    );

    return DesignCard(
      useGlass: false,
      margin: margin,
      padding: EdgeInsets.zero,
      child: height != null
          ? SizedBox(height: height, child: content)
          : content,
    );
  }
}
