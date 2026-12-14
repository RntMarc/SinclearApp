import 'dart:convert';

import 'package:flutter/services.dart';

import '../models/minecraft_telemetry.dart';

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

String minecraftAdvancementFrameLabel(String frame) {
  return switch (frame) {
    'goal' => 'Ziel',
    'challenge' => 'Herausforderung',
    _ => 'Aufgabe',
  };
}

Future<Map<String, String>>? _cachedTranslations;

/// Lädt die gebündelten deutschen Advancement-Texte (Translation-Key → Text).
Future<Map<String, String>> loadMinecraftAdvancementTranslations() {
  return _cachedTranslations ??= _loadTranslations();
}

Future<Map<String, String>> _loadTranslations() async {
  try {
    final raw = await rootBundle.loadString(
      'assets/games/minecraft_advancements_de.json',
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
