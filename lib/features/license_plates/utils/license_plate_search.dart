import '../models/license_plate_models.dart';

/// Berechnet die Sortier-Priorität eines Suchtreffers.
///
/// Kennzeichen-Kürzel haben immer Vorrang vor Regions-, Herkunfts- oder
/// Bundeslandnamen:
/// 0 = exaktes Kürzel, 1 = Kürzel beginnt mit Suche, 2 = Kürzel enthält Suche,
/// 3 = Region beginnt mit Suche, 4 = Wortanfang in Region, 5 = Region enthält
/// Suche, 6 = historischer Name (Altkennzeichen) enthält Suche,
/// 7 = Bundesland enthält Suche, -1 = kein Treffer.
int licensePlateSearchRank({
  required String code,
  required String regionName,
  required String subdivision,
  required String query,
  String? originName,
}) {
  final q = query.trim().toUpperCase().replaceAll(RegExp(r'\s+'), '');
  if (q.isEmpty) return 0;

  final c = code.trim().toUpperCase();
  final r = regionName.toUpperCase();
  final o = originName?.toUpperCase() ?? '';
  final s = subdivision.toUpperCase();

  if (c == q) return 0;
  if (c.startsWith(q)) return 1;
  if (c.contains(q)) return 2;

  final qRaw = query.trim().toUpperCase();
  if (r.startsWith(qRaw)) return 3;
  final words = r.split(RegExp(r'[\s\-/,()]+'));
  if (words.any((w) => w.startsWith(qRaw))) return 4;
  if (r.contains(qRaw)) return 5;
  if (o.isNotEmpty && o.contains(qRaw)) return 6;
  if (s.contains(qRaw)) return 7;
  return -1;
}

/// Filtert und sortiert [items] nach der Kennzeichen-Prioritätsregel.
List<LicensePlateCatalogItem> filterAndSortLicensePlates(
  List<LicensePlateCatalogItem> items,
  String query,
) {
  return filterAndSortByPlate(
    items,
    query: query,
    codeOf: (i) => i.code,
    regionOf: (i) => i.regionName,
    subdivisionOf: (i) => i.subdivision,
    originOf: (i) => i.originName,
  );
}

/// Generischer Filter + Ranking-Sortierer für Katalogeinträge und Fundlisten.
List<T> filterAndSortByPlate<T>(
  List<T> items, {
  required String query,
  required String Function(T item) codeOf,
  required String Function(T item) regionOf,
  required String Function(T item) subdivisionOf,
  String? Function(T item)? originOf,
}) {
  final trimmed = query.trim();
  if (trimmed.isEmpty) {
    final copy = List<T>.from(items);
    copy.sort((a, b) {
      final codeCmp = codeOf(a).compareTo(codeOf(b));
      if (codeCmp != 0) return codeCmp;
      return regionOf(a).compareTo(regionOf(b));
    });
    return copy;
  }

  final ranked = <(int rank, int codeLen, String code, T item)>[];
  for (final item in items) {
    final code = codeOf(item);
    final rank = licensePlateSearchRank(
      code: code,
      regionName: regionOf(item),
      subdivision: subdivisionOf(item),
      originName: originOf?.call(item),
      query: trimmed,
    );
    if (rank >= 0) {
      ranked.add((rank, code.length, code, item));
    }
  }

  ranked.sort((a, b) {
    final rankCmp = a.$1.compareTo(b.$1);
    if (rankCmp != 0) return rankCmp;
    final lenCmp = a.$2.compareTo(b.$2);
    if (lenCmp != 0) return lenCmp;
    return a.$3.compareTo(b.$3);
  });

  return <T>[for (final entry in ranked) entry.$4];
}
