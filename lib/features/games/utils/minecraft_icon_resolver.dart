import 'minecraft_taxonomy.dart';

/// Priorisierte Atlas-Suche und ID-Normalisierung für Vanilla-Minecraft-Icons.
///
/// Nicht-Vanilla-IDs (Mods) liefern `null`, sodass die UI direkt das thematische
/// lokale Fallback-Icon zeigt.
class MinecraftIconResolver {
  const MinecraftIconResolver._();

  static final RegExp _validIdPattern = RegExp(r'^[a-z0-9_]+$');

  /// Normalisiert eine Vanilla-Minecraft-ID (`minecraft:diamond_ore` →
  /// `diamond_ore`). Liefert `null` für Mod-IDs, leere oder ungültige Keys.
  static String? normalizeVanillaId(String? rawId) {
    if (rawId == null || rawId.trim().isEmpty) return null;
    final trimmed = rawId.trim().toLowerCase();
    if (!isVanillaMinecraftKey(trimmed)) return null;

    final id = stripMinecraftNamespace(trimmed);
    if (id.isEmpty || !_validIdPattern.hasMatch(id)) return null;
    return id;
  }

  /// Liefert die Suchreihenfolge der Sprite-Atlanten (`mobs`, `blocks`, `items`)
  /// für eine Statistik-Kategorie.
  ///
  /// * `minecraft:killed` / `minecraft:killed_by` nutzen ausschließlich den
  ///   `mobs`-Atlas (Mob-Köpfe statt Drop-Items).
  /// * `minecraft:custom` nutzt thematische UI-Icons statt Spieltexturen.
  /// * `minecraft:mined` bevorzugt `blocks`, fällt aber auf `items` zurück
  ///   (z. B. Feldfrüchte, Türen, Laternen).
  /// * Alle übrigen Kategorien und Advancements bevorzugen `items` vor `blocks`.
  static List<String> atlasOrderForCategory(String? category) {
    if (category == 'minecraft:killed' || category == 'minecraft:killed_by') {
      return const <String>['mobs'];
    }
    if (category == 'minecraft:custom') {
      return const <String>[];
    }
    if (category == 'minecraft:mined') {
      return const <String>['blocks', 'items'];
    }
    return const <String>['items', 'blocks'];
  }
}
