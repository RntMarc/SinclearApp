import 'dart:async' show unawaited;

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Sprache der Minecraft-Erfolgstexte (nur Titel und Beschreibungen).
///
/// Die Auswahl gilt ausschließlich für Minecraft-Inhalte und ist bewusst
/// unabhängig von der App-Sprache bzw. `UserPreferences.language`.
enum MinecraftLanguage { de, en }

extension MinecraftLanguageX on MinecraftLanguage {
  String get label => switch (this) {
    MinecraftLanguage.de => 'Deutsch',
    MinecraftLanguage.en => 'English',
  };

  String get description => switch (this) {
    MinecraftLanguage.de => 'Deutsche Namen und Beschreibungen',
    MinecraftLanguage.en => 'Englische Namen und Beschreibungen',
  };
}

/// Lokale Persistenz der Minecraft-Sprache.
class MinecraftLanguagePreference {
  const MinecraftLanguagePreference._();

  static const String _key = 'beyond.minecraft_language';

  static Future<MinecraftLanguage> load() async {
    final prefs = await SharedPreferences.getInstance();
    final name = prefs.getString(_key);
    return MinecraftLanguage.values.asNameMap()[name] ?? MinecraftLanguage.de;
  }

  static Future<void> save(MinecraftLanguage value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, value.name);
  }
}

/// Ein [ValueNotifier], der jede Änderung der Minecraft-Sprache persistiert.
class MinecraftLanguageController extends ValueNotifier<MinecraftLanguage> {
  MinecraftLanguageController(super.value);

  @override
  set value(MinecraftLanguage newValue) {
    if (newValue == value) return;
    super.value = newValue;
    unawaited(MinecraftLanguagePreference.save(newValue));
  }
}

/// Lokale Persistenz für den Spoiler-Modus versteckter Erfolge.
///
/// `true` (Standard) zeigt verborgene Erfolge in der Enchantment-Schrift,
/// `false` zeigt sie direkt in normaler Schrift.
class MinecraftHiddenAdvancementsPreference {
  const MinecraftHiddenAdvancementsPreference._();

  static const String _key = 'beyond.minecraft_hide_hidden';

  static Future<bool> load() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_key) ?? true;
  }

  static Future<void> save(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, value);
  }
}

/// Ein [ValueNotifier], der jede Änderung des Spoiler-Modus persistiert.
class MinecraftHiddenAdvancementsController extends ValueNotifier<bool> {
  MinecraftHiddenAdvancementsController(super.value);

  @override
  set value(bool newValue) {
    if (newValue == value) return;
    super.value = newValue;
    unawaited(MinecraftHiddenAdvancementsPreference.save(newValue));
  }
}
