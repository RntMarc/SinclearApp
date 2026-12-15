import 'dart:convert';

import 'package:flutter/services.dart';

import '../../settings/models/minecraft_preferences.dart';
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
///
/// Umlaute und ß werden auf ihre Grundbuchstaben abgebildet; Leer- und
/// Satzzeichen bleiben unverändert, damit die Zeilenstruktur erhalten bleibt.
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
