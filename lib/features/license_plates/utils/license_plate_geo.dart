import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';

/// Rechteckige Bounding-Box in Geo-Koordinaten (lng/lat).
class GeoBounds {
  const GeoBounds({
    required this.minLng,
    required this.maxLng,
    required this.minLat,
    required this.maxLat,
  });

  final double minLng;
  final double maxLng;
  final double minLat;
  final double maxLat;

  double get width => maxLng - minLng;
  double get height => maxLat - minLat;

  static GeoBounds unionOf(Iterable<GeoBounds> all) {
    var minLng = double.infinity;
    var maxLng = -double.infinity;
    var minLat = double.infinity;
    var maxLat = -double.infinity;
    for (final b in all) {
      if (b.minLng < minLng) minLng = b.minLng;
      if (b.maxLng > maxLng) maxLng = b.maxLng;
      if (b.minLat < minLat) minLat = b.minLat;
      if (b.maxLat > maxLat) maxLat = b.maxLat;
    }
    return GeoBounds(
      minLng: minLng.isFinite ? minLng : 5.8,
      maxLng: maxLng.isFinite ? maxLng : 15.1,
      minLat: minLat.isFinite ? minLat : 47.2,
      maxLat: maxLat.isFinite ? maxLat : 55.1,
    );
  }
}

/// Ein Ring aus `[lng, lat]`-Punkten (außen oder Loch).
typedef GeoRing = List<OffsetPoint>;

/// Leichtgewichtiger, `dart:ui`-freier Koordinatenpunkt für reine Tests.
class OffsetPoint {
  const OffsetPoint(this.lng, this.lat);

  final double lng;
  final double lat;
}

/// Eine geometrische Region (Bundesland oder Landkreis/Kreisfreie Stadt).
class GeoRegion {
  const GeoRegion({
    required this.id,
    required this.name,
    required this.type,
    required this.state,
    required this.polygons,
    required this.bounds,
    required this.normalizedName,
  });

  final String id;
  final String name;
  final String type;
  final String state;
  final List<List<GeoRing>> polygons;
  final GeoBounds bounds;
  final String normalizedName;

  bool get isCity => type == 'Kreisfreie Stadt' || type == 'Stadtkreis';

  /// Prüft per Ray-Casting, ob `(lng, lat)` innerhalb dieser Region liegt.
  bool containsPoint(double lng, double lat) {
    if (lng < bounds.minLng ||
        lng > bounds.maxLng ||
        lat < bounds.minLat ||
        lat > bounds.maxLat) {
      return false;
    }
    for (final rings in polygons) {
      if (rings.isEmpty) continue;
      if (!_ringContains(rings.first, lng, lat)) continue;
      var inHole = false;
      for (var i = 1; i < rings.length; i++) {
        if (_ringContains(rings[i], lng, lat)) {
          inHole = true;
          break;
        }
      }
      if (!inHole) return true;
    }
    return false;
  }

  static bool _ringContains(GeoRing ring, double x, double y) {
    var inside = false;
    for (var i = 0, j = ring.length - 1; i < ring.length; j = i++) {
      final xi = ring[i].lng;
      final yi = ring[i].lat;
      final xj = ring[j].lng;
      final yj = ring[j].lat;
      final intersects =
          ((yi > y) != (yj > y)) &&
          (x <
              (xj - xi) * (y - yi) / ((yj - yi) == 0 ? 1e-12 : (yj - yi)) + xi);
      if (intersects) inside = !inside;
    }
    return inside;
  }
}

/// Geladene Deutschland-Geometrien (BKG VG2500, dl-de/by-2-0).
class GermanyGeoData {
  GermanyGeoData({
    required this.states,
    required this.districts,
    required this.attribution,
  }) : stateBounds = GeoBounds.unionOf(states.map((s) => s.bounds)),
       _statesByName = <String, GeoRegion>{for (final s in states) s.name: s},
       _districtsByState = _groupByState(districts);

  final List<GeoRegion> states;
  final List<GeoRegion> districts;
  final String attribution;
  final GeoBounds stateBounds;
  final Map<String, GeoRegion> _statesByName;
  final Map<String, List<GeoRegion>> _districtsByState;

  GeoRegion? stateByName(String name) => _statesByName[name];

  List<GeoRegion> districtsForState(String stateName) =>
      _districtsByState[stateName] ?? const <GeoRegion>[];

  static Map<String, List<GeoRegion>> _groupByState(List<GeoRegion> all) {
    final map = <String, List<GeoRegion>>{};
    for (final d in all) {
      map.putIfAbsent(d.state, () => <GeoRegion>[]).add(d);
    }
    return map;
  }

  static GermanyGeoData? _cached;
  static Future<GermanyGeoData>? _loading;

  /// Lädt die gebündelten GeoJSON-Assets einmalig und hält sie im Speicher.
  static Future<GermanyGeoData> load() {
    if (_cached != null) return Future<GermanyGeoData>.value(_cached!);
    return _loading ??= _loadInternal();
  }

  static Future<GermanyGeoData> _loadInternal() async {
    final results = await Future.wait<String>(<Future<String>>[
      rootBundle.loadString('assets/geo/de_bundeslaender.json'),
      rootBundle.loadString('assets/geo/de_landkreise.json'),
    ]);
    final statesJson = jsonDecode(results[0]) as Map<String, dynamic>;
    final districtsJson = jsonDecode(results[1]) as Map<String, dynamic>;

    final states = _parseFeatures(
      statesJson['features'] as List<dynamic>? ?? const <dynamic>[],
      defaultType: 'Land',
    );
    final districts = _parseFeatures(
      districtsJson['features'] as List<dynamic>? ?? const <dynamic>[],
      defaultType: 'Landkreis',
    );
    final attribution =
        statesJson['attribution'] as String? ??
        '© GeoBasis-DE / BKG (dl-de/by-2-0)';

    final data = GermanyGeoData(
      states: states,
      districts: districts,
      attribution: attribution,
    );
    _cached = data;
    return data;
  }

  static List<GeoRegion> _parseFeatures(
    List<dynamic> rawFeatures, {
    required String defaultType,
  }) {
    final out = <GeoRegion>[];
    for (final raw in rawFeatures) {
      final f = raw as Map<String, dynamic>;
      final name = f['name'] as String? ?? '';
      final state = f['state'] as String? ?? name;
      final type = f['type'] as String? ?? defaultType;
      final rawPolys = f['polygons'] as List<dynamic>? ?? const <dynamic>[];

      final polygons = <List<GeoRing>>[];
      var minLng = double.infinity;
      var maxLng = -double.infinity;
      var minLat = double.infinity;
      var maxLat = -double.infinity;

      for (final rawPoly in rawPolys) {
        final rings = <GeoRing>[];
        for (final rawRing in rawPoly as List<dynamic>) {
          final ring = <OffsetPoint>[];
          for (final rawPt in rawRing as List<dynamic>) {
            final pt = rawPt as List<dynamic>;
            final lng = (pt[0] as num).toDouble();
            final lat = (pt[1] as num).toDouble();
            ring.add(OffsetPoint(lng, lat));
            if (lng < minLng) minLng = lng;
            if (lng > maxLng) maxLng = lng;
            if (lat < minLat) minLat = lat;
            if (lat > maxLat) maxLat = lat;
          }
          if (ring.length >= 3) rings.add(ring);
        }
        if (rings.isNotEmpty) polygons.add(rings);
      }

      if (polygons.isEmpty) continue;
      out.add(
        GeoRegion(
          id: f['id'] as String? ?? name,
          name: name,
          type: type,
          state: state,
          polygons: polygons,
          bounds: GeoBounds(
            minLng: minLng,
            maxLng: maxLng,
            minLat: minLat,
            maxLat: maxLat,
          ),
          normalizedName: normalizeGeoRegionName(name),
        ),
      );
    }
    return out;
  }

  /// Ermittelt zu jedem Landkreis in [stateName] die zugehörigen Kennzeichen
  /// sowie den Fang-Fortschritt (`caught`, `total`).
  Map<String, DistrictPlateProgress> computeDistrictProgress({
    required String stateName,
    required List<dynamic> items,
    required String Function(dynamic) idOf,
    required String Function(dynamic) regionNameOf,
    required String Function(dynamic) subdivisionOf,
    required Set<String> caughtPlateIds,
  }) {
    final candidates = districtsForState(stateName);
    if (candidates.isEmpty) return const <String, DistrictPlateProgress>{};

    final platesByDistrict = <String, List<String>>{
      for (final d in candidates) d.id: <String>[],
    };

    for (final item in items) {
      if (subdivisionOf(item) != stateName) continue;
      final plateId = idOf(item);
      final matched = matchRegionToDistricts(regionNameOf(item), candidates);
      for (final dId in matched) {
        platesByDistrict[dId]?.add(plateId);
      }
    }

    return <String, DistrictPlateProgress>{
      for (final d in candidates)
        d.id: DistrictPlateProgress(
          region: d,
          plateIds: platesByDistrict[d.id] ?? const <String>[],
          caughtCount: (platesByDistrict[d.id] ?? const <String>[])
              .where(caughtPlateIds.contains)
              .length,
        ),
    };
  }
}

/// Fortschritt eines einzelnen Landkreises / einer kreisfreien Stadt.
class DistrictPlateProgress {
  const DistrictPlateProgress({
    required this.region,
    required this.plateIds,
    required this.caughtCount,
  });

  final GeoRegion region;
  final List<String> plateIds;
  final int caughtCount;

  int get totalCount => plateIds.length;
  double get fraction =>
      totalCount > 0 ? (caughtCount / totalCount).clamp(0.0, 1.0) : 0.0;
  bool get isComplete => totalCount > 0 && caughtCount >= totalCount;
  bool get isStarted => caughtCount > 0;
}

/// Normalisiert deutsche Orts-/Landkreisnamen für zuverlässiges Matching.
String normalizeGeoRegionName(String raw) {
  var s = raw.toLowerCase();
  s = s.replaceAll(RegExp(r'\s*\(.*?\)\s*'), ' ');
  s = s.replaceAll(RegExp(r'\bohne\s+die\s+stadt\s+.*$'), '');
  s = s.replaceAll(RegExp(r'\s*\*.*$'), '');
  s = s.replaceAll(
    RegExp(
      r'^(stadt|landkreis|kreis|kreisfreie stadt|stadtkreis|städteregion|'
      r'regionalverband|region|hansestadt|universitätsstadt|landeshauptstadt|'
      r'kreisstadt|gemeinde)\s+',
    ),
    '',
  );
  s = s.replaceAll(RegExp(r'\s+(städte|kreis|landkreis)$'), '');
  s = s
      .replaceAll('ä', 'ae')
      .replaceAll('ö', 'oe')
      .replaceAll('ü', 'ue')
      .replaceAll('ß', 'ss')
      .replaceAll('sankt', 'st')
      .replaceAll('in der oberpfalz', '')
      .replaceAll('i.d.opf.', '')
      .replaceAll('i. d. opf.', '')
      .replaceAll('a.d.', '')
      .replaceAll('a. d.', '')
      .replaceAll('i.d.', '')
      .replaceAll('i. d.', '')
      .replaceAll('i.', '')
      .replaceAll('a.', '')
      .replaceAll('in der ', '')
      .replaceAll('an der ', '')
      .replaceAll('am ', '')
      .replaceAll('im ', '');
  s = s.replaceAll(RegExp(r'[^a-z0-9]'), '');
  return s;
}

/// Ordnet eine `regionName`-Angabe (inkl. `/`-Kombinationen und Sonderfällen)
/// einer oder mehreren Landkreis-IDs innerhalb desselben Bundeslands zu.
List<String> matchRegionToDistricts(
  String regionName,
  List<GeoRegion> candidates,
) {
  if (candidates.isEmpty) return const <String>[];
  final parts = regionName.split(RegExp(r'\s*/\s*'));
  final matched = <String>{};

  for (var part in parts) {
    part = part.trim();
    if (part.isEmpty) continue;
    final low = part.toLowerCase();
    var wantCity =
        low.startsWith('stadt ') ||
        low.startsWith('hansestadt ') ||
        low.startsWith('universitätsstadt ') ||
        low.startsWith('landeshauptstadt ');
    var wantDist =
        low.startsWith('landkreis ') ||
        low.startsWith('kreis ') ||
        low.startsWith('städteregion ') ||
        low.startsWith('regionalverband ') ||
        low.startsWith('region ');

    // Sonderfall: Mittelstadt / Gemeinde / Exklave „im Landkreis X“
    final inDistMatch = RegExp(
      r'\bim\s+(?:landkreis\s+|kreis\s+)?([A-Za-zÄÖÜäöüß\-]+(?:\s+[A-Za-zÄÖÜäöüß\-]+)*?)(?:,|;|\)|$)',
      caseSensitive: false,
    ).firstMatch(part);
    if (inDistMatch != null &&
        (low.contains('mittelstadt im ') ||
            low.contains('kreisangehörige stadt im ') ||
            low.contains('gemeinde im '))) {
      part = inDistMatch.group(1)!.trim();
      wantCity = false;
      wantDist = true;
    }

    final np = normalizeGeoRegionName(part);
    if (np.isEmpty) continue;

    String? hit;
    for (final c in candidates) {
      if (c.normalizedName == np &&
          ((wantCity && c.isCity) || (wantDist && !c.isCity))) {
        hit = c.id;
        break;
      }
    }
    if (hit == null) {
      for (final c in candidates) {
        if (c.normalizedName == np) {
          hit = c.id;
          break;
        }
      }
    }
    if (hit == null && np.length >= 4) {
      for (final c in candidates) {
        if ((c.normalizedName.contains(np) || np.contains(c.normalizedName)) &&
            ((wantCity && c.isCity) || (wantDist && !c.isCity))) {
          hit = c.id;
          break;
        }
      }
    }
    if (hit == null && np.length >= 4) {
      for (final c in candidates) {
        if (c.normalizedName.contains(np) || np.contains(c.normalizedName)) {
          hit = c.id;
          break;
        }
      }
    }
    if (hit != null) matched.add(hit);
  }

  return matched.toList();
}

/// Mercator-Hilfsprojektion in Grad (passend zu `lng` in Grad) für unverzerrte
/// Deutschland-Darstellung.
double mercatorY(double latDeg) {
  final rad = latDeg.clamp(-85.0, 85.0) * math.pi / 180.0;
  return math.log(math.tan(math.pi / 4.0 + rad / 2.0)) * 180.0 / math.pi;
}
