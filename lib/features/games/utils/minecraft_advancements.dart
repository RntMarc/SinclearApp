import 'dart:convert';

import 'package:flutter/services.dart';

import '../../settings/models/minecraft_preferences.dart';
import '../models/minecraft_telemetry.dart';

/// Sortiermodus für die Minecraft-Advancements-Liste.
enum MinecraftAdvancementSort {
  tree('Fortschritt (Baum)'),
  completedDate('Datum erfüllt'),
  alphabetical('Alphabetisch'),
  frame('Typ');

  const MinecraftAdvancementSort(this.label);

  final String label;
}

/// Filter für den Abschluss-Status eines Advancements.
enum MinecraftAdvancementStatusFilter {
  all('Alle'),
  missing('Fehlend'),
  done('Erledigt');

  const MinecraftAdvancementStatusFilter(this.label);

  final String label;
}

/// Filter für den Advancement-Typ (`task` / `goal` / `challenge`).
enum MinecraftAdvancementFrameFilter {
  all('Alle Typen'),
  task('Aufgabe'),
  goal('Ziel'),
  challenge('Herausforderung');

  const MinecraftAdvancementFrameFilter(this.label);

  final String label;

  bool matches(String frame) => switch (this) {
    MinecraftAdvancementFrameFilter.all => true,
    MinecraftAdvancementFrameFilter.task =>
      frame != 'goal' && frame != 'challenge',
    MinecraftAdvancementFrameFilter.goal => frame == 'goal',
    MinecraftAdvancementFrameFilter.challenge => frame == 'challenge',
  };
}

/// Advancement inklusive berechneter Baumtiefe (0 = Wurzel) für die
/// Fortschritts-Darstellung.
class MinecraftAdvancementNode {
  const MinecraftAdvancementNode({
    required this.advancement,
    required this.depth,
  });

  final MinecraftAdvancement advancement;
  final int depth;
}

const List<String> minecraftAdvancementCategoryOrder = <String>[
  'story',
  'nether',
  'end',
  'adventure',
  'husbandry',
];

const Map<String, String> _advancementCategoryLabels = <String, String>{
  'story': 'Story',
  'nether': 'Nether',
  'end': 'End',
  'adventure': 'Abenteuer',
  'husbandry': 'Landwirtschaft',
  'other': 'Sonstige',
};

String minecraftAdvancementCategoryLabel(String categoryKey) {
  return _advancementCategoryLabels[categoryKey] ??
      (categoryKey.isEmpty
          ? 'Sonstige'
          : categoryKey[0].toUpperCase() + categoryKey.substring(1));
}

int minecraftAdvancementCategoryRank(String category) {
  final index = minecraftAdvancementCategoryOrder.indexOf(category);
  return index >= 0 ? index : minecraftAdvancementCategoryOrder.length;
}

String minecraftAdvancementFrameLabel(String frame) {
  return switch (frame) {
    'goal' => 'Ziel',
    'challenge' => 'Herausforderung',
    _ => 'Aufgabe',
  };
}

int minecraftAdvancementFrameRank(String frame) {
  return switch (frame) {
    'challenge' => 0,
    'goal' => 1,
    _ => 2,
  };
}

final Map<MinecraftLanguage, Future<Map<String, String>>> _cachedTranslations =
    <MinecraftLanguage, Future<Map<String, String>>>{};

/// Lädt die gebündelten Advancement-Texte der gewählten Sprache
/// (Translation-Key → Text).
Future<Map<String, String>> loadMinecraftAdvancementTranslations([
  MinecraftLanguage language = MinecraftLanguage.de,
]) {
  return _cachedTranslations.putIfAbsent(
    language,
    () => _loadTranslations(language),
  );
}

Future<Map<String, String>> _loadTranslations(
  MinecraftLanguage language,
) async {
  try {
    final raw = await rootBundle.loadString(
      'assets/games/minecraft_advancements_${language.name}.json',
    );
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) return const <String, String>{};
    return <String, String>{
      for (final entry in decoded.entries)
        if (entry.value is String) entry.key: entry.value as String,
    };
  } catch (_) {
    return const <String, String>{};
  }
}

/// Wandelt Text in die Standard-Galactic-Alphabet-Glyphen von Monocraft um,
/// damit verborgene Erfolge wie ein Minecraft-Verzauberungstext aussehen.
String minecraftEnchantmentText(String input) {
  const firstGlyph = 0xEB40;
  final buffer = StringBuffer();
  for (final rune in input.runes) {
    final char = String.fromCharCode(rune);
    final lower = char.toLowerCase();
    if (rune >= 0x41 && rune <= 0x5A) {
      buffer.writeCharCode(firstGlyph + rune - 0x41);
    } else if (rune >= 0x61 && rune <= 0x7A) {
      buffer.writeCharCode(firstGlyph + rune - 0x61);
    } else if (lower == 'ä') {
      buffer.writeCharCode(firstGlyph);
    } else if (lower == 'ö') {
      buffer.writeCharCode(
        firstGlyph + ('o'.codeUnitAt(0) - 'a'.codeUnitAt(0)),
      );
    } else if (lower == 'ü') {
      buffer.writeCharCode(
        firstGlyph + ('u'.codeUnitAt(0) - 'a'.codeUnitAt(0)),
      );
    } else if (lower == 'ß') {
      buffer.writeCharCode(
        firstGlyph + ('s'.codeUnitAt(0) - 'a'.codeUnitAt(0)),
      );
    } else {
      buffer.writeCharCode(rune);
    }
  }
  return buffer.toString();
}

/// Zählt erledigte/fehlende Erfolge je Kategorie für Filter-Chips.
Map<String, MinecraftAdvancementProgress> advancementProgressByCategory(
  List<MinecraftAdvancement> advancements,
) {
  final result = <String, MinecraftAdvancementProgress>{};
  for (final advancement in advancements) {
    final category = advancement.categoryKey;
    final current = result[category];
    result[category] = MinecraftAdvancementProgress(
      completed: (current?.completed ?? 0) + (advancement.done ? 1 : 0),
      total: (current?.total ?? 0) + 1,
    );
  }
  return result;
}

/// Baut die vollständige Parent→Child-Baumreihenfolge (DFS Pre-Order) inklusive
/// Tiefe je Eintrag. Zyklen oder fehlende Eltern werden sauber als Wurzeln
/// behandelt.
List<MinecraftAdvancementNode> buildAdvancementTreeOrder(
  List<MinecraftAdvancement> advancements,
  Map<String, String> translations,
) {
  final byKey = <String, MinecraftAdvancement>{
    for (final item in advancements) item.key: item,
  };
  final children = <String, List<MinecraftAdvancement>>{};
  final roots = <MinecraftAdvancement>[];

  for (final item in advancements) {
    final parent = item.parent;
    if (parent != null && parent != item.key && byKey.containsKey(parent)) {
      children.putIfAbsent(parent, () => <MinecraftAdvancement>[]).add(item);
    } else {
      roots.add(item);
    }
  }

  int compareNodes(MinecraftAdvancement a, MinecraftAdvancement b) {
    final byCat = minecraftAdvancementCategoryRank(
      a.categoryKey,
    ).compareTo(minecraftAdvancementCategoryRank(b.categoryKey));
    if (byCat != 0) return byCat;
    final aIsRoot = a.parent == null ? 0 : 1;
    final bIsRoot = b.parent == null ? 0 : 1;
    if (aIsRoot != bIsRoot) return aIsRoot.compareTo(bIsRoot);
    return a
        .displayTitle(translations)
        .toLowerCase()
        .compareTo(b.displayTitle(translations).toLowerCase());
  }

  roots.sort(compareNodes);
  for (final list in children.values) {
    list.sort(compareNodes);
  }

  final ordered = <MinecraftAdvancementNode>[];
  final visited = <String>{};

  void visit(MinecraftAdvancement item, int depth) {
    if (!visited.add(item.key)) return;
    ordered.add(MinecraftAdvancementNode(advancement: item, depth: depth));
    final kids = children[item.key];
    if (kids == null) return;
    for (final child in kids) {
      visit(child, depth + 1);
    }
  }

  for (final root in roots) {
    visit(root, 0);
  }
  // Falls Zyklen vorhanden waren, verbleibende Einträge stabil anhängen.
  for (final item in advancements) {
    if (!visited.contains(item.key)) {
      visit(item, 0);
    }
  }

  return ordered;
}

/// Filtert und sortiert Advancements unter Berücksichtigung von Kategorie,
/// Status, Typ, Spoiler-sicherer Suche und Sortiermodus.
List<MinecraftAdvancementNode> filterAndSortAdvancements({
  required List<MinecraftAdvancement> advancements,
  required Map<String, String> translations,
  String? category,
  MinecraftAdvancementStatusFilter status =
      MinecraftAdvancementStatusFilter.all,
  MinecraftAdvancementFrameFilter frame = MinecraftAdvancementFrameFilter.all,
  MinecraftAdvancementSort sort = MinecraftAdvancementSort.tree,
  String query = '',
  bool hideHidden = true,
}) {
  final needle = query.trim().toLowerCase();

  bool matches(MinecraftAdvancement item) {
    if (category != null && item.categoryKey != category) return false;
    final statusOk = switch (status) {
      MinecraftAdvancementStatusFilter.all => true,
      MinecraftAdvancementStatusFilter.missing => !item.done,
      MinecraftAdvancementStatusFilter.done => item.done,
    };
    if (!statusOk) return false;
    if (!frame.matches(item.frame)) return false;

    if (needle.isNotEmpty) {
      // Spoiler-Schutz: geheime, noch nicht erledigte Erfolge nicht über die
      // Suche verraten.
      if (item.hidden && hideHidden && !item.done) return false;
      final title = item.displayTitle(translations).toLowerCase();
      final desc = (item.displayDescription(translations) ?? '').toLowerCase();
      if (!title.contains(needle) &&
          !desc.contains(needle) &&
          !item.key.toLowerCase().contains(needle)) {
        return false;
      }
    }
    return true;
  }

  if (sort == MinecraftAdvancementSort.tree) {
    // Baumreihenfolge und Tiefen aus dem Gesamtkatalog berechnen, damit
    // Einrückungen auch bei Status- oder Typ-Filtern sinnvoll erhalten bleiben.
    return buildAdvancementTreeOrder(
      advancements,
      translations,
    ).where((node) => matches(node.advancement)).toList(growable: false);
  }

  final filtered = advancements.where(matches).toList();
  int byTitle(MinecraftAdvancement a, MinecraftAdvancement b) => a
      .displayTitle(translations)
      .toLowerCase()
      .compareTo(b.displayTitle(translations).toLowerCase());

  switch (sort) {
    case MinecraftAdvancementSort.tree:
      break;
    case MinecraftAdvancementSort.completedDate:
      filtered.sort((a, b) {
        if (a.done != b.done) return a.done ? -1 : 1;
        final aDate = a.completedAt;
        final bDate = b.completedAt;
        if (aDate != null && bDate != null) {
          final cmp = bDate.compareTo(aDate);
          if (cmp != 0) return cmp;
        } else if (aDate != null || bDate != null) {
          return aDate != null ? -1 : 1;
        }
        return byTitle(a, b);
      });
    case MinecraftAdvancementSort.alphabetical:
      filtered.sort(byTitle);
    case MinecraftAdvancementSort.frame:
      filtered.sort((a, b) {
        final byFrame = minecraftAdvancementFrameRank(
          a.frame,
        ).compareTo(minecraftAdvancementFrameRank(b.frame));
        if (byFrame != 0) return byFrame;
        if (a.done != b.done) return a.done ? -1 : 1;
        return byTitle(a, b);
      });
  }

  return <MinecraftAdvancementNode>[
    for (final item in filtered)
      MinecraftAdvancementNode(advancement: item, depth: 0),
  ];
}
