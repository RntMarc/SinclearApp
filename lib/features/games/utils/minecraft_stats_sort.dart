import '../models/game_models.dart';
import 'game_format.dart';

/// Sortiermodus für die lange Liste aller Minecraft-Zähler.
///
/// `grouped` ist das bisherige Verhalten (Kategorie, dann Statistik). Die
/// übrigen Modi sortieren global über alle Kategorien.
enum MinecraftStatSort { grouped, name, valueDesc, valueAsc }

extension MinecraftStatSortLabel on MinecraftStatSort {
  String get label => switch (this) {
    MinecraftStatSort.grouped => 'Gruppiert',
    MinecraftStatSort.name => 'Name',
    MinecraftStatSort.valueDesc => 'Wert ↓',
    MinecraftStatSort.valueAsc => 'Wert ↑',
  };

  bool get isGrouped => this == MinecraftStatSort.grouped;
}

/// Sortiert Zähler nach [sort] und lässt die Eingabe unverändert.
List<MinecraftStatEntry> sortedMinecraftStats(
  List<MinecraftStatEntry> entries,
  MinecraftStatSort sort,
) {
  final sorted = List<MinecraftStatEntry>.of(entries);
  switch (sort) {
    case MinecraftStatSort.grouped:
      sorted.sort(_compareByCategoryAndStat);
    case MinecraftStatSort.name:
      sorted.sort(_compareByName);
    case MinecraftStatSort.valueDesc:
      sorted.sort((a, b) => _compareByValue(a, b, descending: true));
    case MinecraftStatSort.valueAsc:
      sorted.sort((a, b) => _compareByValue(a, b, descending: false));
  }
  return sorted;
}

/// Ob ein Zähler zur Suche passt (Label, Schlüssel oder Kategorie).
bool matchesMinecraftStatQuery(MinecraftStatEntry entry, String query) =>
    matchesMinecraftStat(entry.category, entry.stat, query);

/// Ob Kategorie/Statistik zur Suche passen (Label oder Schlüssel).
bool matchesMinecraftStat(String category, String stat, String query) {
  final needle = query.trim().toLowerCase();
  if (needle.isEmpty) return true;
  return minecraftStatLabel(stat).toLowerCase().contains(needle) ||
      stat.toLowerCase().contains(needle) ||
      minecraftCategoryLabel(category).toLowerCase().contains(needle) ||
      category.toLowerCase().contains(needle);
}

/// Ein Zähler im direkten Vergleich zweier Spieler.
class MinecraftStatComparison {
  const MinecraftStatComparison({
    required this.category,
    required this.stat,
    required this.left,
    required this.right,
  });

  final String category;
  final String stat;
  final int left;
  final int right;

  /// Höherer der beiden Werte – Grundlage der Wert-Sortierung.
  int get maxValue => left > right ? left : right;
}

/// Vereinigung aller Zähler beider Spieler, gruppiert nach Kategorie/Statistik.
List<MinecraftStatComparison> compareMinecraftStats(
  MinecraftStats left,
  MinecraftStats right,
) {
  final merged = <String, MinecraftStatComparison>{};

  void add(MinecraftStatEntry entry, {required bool isLeft}) {
    final key = '${entry.category}\u0000${entry.stat}';
    final existing = merged[key];
    merged[key] = MinecraftStatComparison(
      category: entry.category,
      stat: entry.stat,
      left: isLeft ? entry.value : (existing?.left ?? 0),
      right: isLeft ? (existing?.right ?? 0) : entry.value,
    );
  }

  for (final entry in left.allEntries) {
    add(entry, isLeft: true);
  }
  for (final entry in right.allEntries) {
    add(entry, isLeft: false);
  }

  return merged.values.toList()..sort(_compareComparisonByCategoryAndStat);
}

/// Sortiert Vergleichszeilen; `valueDesc`/`valueAsc` nutzen den höheren Wert
/// beider Spieler.
List<MinecraftStatComparison> sortedMinecraftComparisons(
  List<MinecraftStatComparison> rows,
  MinecraftStatSort sort,
) {
  final sorted = List<MinecraftStatComparison>.of(rows);
  switch (sort) {
    case MinecraftStatSort.grouped:
      sorted.sort(_compareComparisonByCategoryAndStat);
    case MinecraftStatSort.name:
      sorted.sort(_compareComparisonByName);
    case MinecraftStatSort.valueDesc:
      sorted.sort((a, b) => _compareComparisonByValue(a, b, descending: true));
    case MinecraftStatSort.valueAsc:
      sorted.sort((a, b) => _compareComparisonByValue(a, b, descending: false));
  }
  return sorted;
}

int _compareByCategoryAndStat(MinecraftStatEntry a, MinecraftStatEntry b) {
  final byCategory = a.category.compareTo(b.category);
  return byCategory != 0 ? byCategory : a.stat.compareTo(b.stat);
}

int _compareByName(MinecraftStatEntry a, MinecraftStatEntry b) {
  final byLabel = minecraftStatLabel(
    a.stat,
  ).toLowerCase().compareTo(minecraftStatLabel(b.stat).toLowerCase());
  return byLabel != 0 ? byLabel : _compareByCategoryAndStat(a, b);
}

int _compareByValue(
  MinecraftStatEntry a,
  MinecraftStatEntry b, {
  required bool descending,
}) {
  final byValue = descending
      ? b.value.compareTo(a.value)
      : a.value.compareTo(b.value);
  return byValue != 0 ? byValue : _compareByCategoryAndStat(a, b);
}

int _compareComparisonByCategoryAndStat(
  MinecraftStatComparison a,
  MinecraftStatComparison b,
) {
  final byCategory = a.category.compareTo(b.category);
  return byCategory != 0 ? byCategory : a.stat.compareTo(b.stat);
}

int _compareComparisonByName(
  MinecraftStatComparison a,
  MinecraftStatComparison b,
) {
  final byLabel = minecraftStatLabel(
    a.stat,
  ).toLowerCase().compareTo(minecraftStatLabel(b.stat).toLowerCase());
  return byLabel != 0 ? byLabel : _compareComparisonByCategoryAndStat(a, b);
}

int _compareComparisonByValue(
  MinecraftStatComparison a,
  MinecraftStatComparison b, {
  required bool descending,
}) {
  final byValue = descending
      ? b.maxValue.compareTo(a.maxValue)
      : a.maxValue.compareTo(b.maxValue);
  return byValue != 0 ? byValue : _compareComparisonByCategoryAndStat(a, b);
}
