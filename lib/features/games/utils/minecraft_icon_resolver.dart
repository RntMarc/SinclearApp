import 'minecraft_taxonomy.dart';

/// Bildet Vanilla-Minecraft-IDs (`minecraft:diamond_ore`,
/// `minecraft:wooden_pickaxe`, `minecraft:creeper`) auf CORS-fähige
/// Asset-CDN-URLs (jsDelivr / `InventivetalentDev/minecraft-assets`) ab.
///
/// Nicht-Vanilla-IDs (Mods) liefern eine leere Liste, sodass die UI direkt ein
/// lokales Fallback-Icon zeigt statt unnötige 404-Requests abzusetzen.
class MinecraftIconResolver {
  const MinecraftIconResolver._();

  /// Gepinnte Vanilla-Asset-Version auf jsDelivr (CORS-fähig, ohne Rate-Limit).
  static const String assetVersion = '1.21.4';
  static const String _baseUrl =
      'https://cdn.jsdelivr.net/gh/InventivetalentDev/minecraft-assets@$assetVersion/assets/minecraft/textures';

  /// Blöcke, deren Textur nicht einfach `<id>.png` heißt, sondern eine
  /// Seiten-/Vorderseiten-Textur nutzt.
  static const Map<String, String> _blockTextureOverrides = <String, String>{
    'grass_block': 'block/grass_block_side',
    'podzol': 'block/podzol_side',
    'mycelium': 'block/mycelium_side',
    'crimson_nylium': 'block/crimson_nylium_side',
    'warped_nylium': 'block/warped_nylium_side',
    'crafting_table': 'block/crafting_table_front',
    'furnace': 'block/furnace_front',
    'blast_furnace': 'block/blast_furnace_front',
    'smoker': 'block/smoker_front',
    'dispenser': 'block/dispenser_front',
    'dropper': 'block/dropper_front',
    'observer': 'block/observer_front',
    'piston': 'block/piston_side',
    'sticky_piston': 'block/piston_top_sticky',
    'tnt': 'block/tnt_side',
    'pumpkin': 'block/pumpkin_side',
    'carved_pumpkin': 'block/carved_pumpkin',
    'jack_o_lantern': 'block/jack_o_lantern',
    'melon': 'block/melon_side',
    'hay_block': 'block/hay_block_side',
    'bone_block': 'block/bone_block_side',
    'basalt': 'block/basalt_side',
    'polished_basalt': 'block/polished_basalt_side',
    'ancient_debris': 'block/ancient_debris_side',
    'quartz_block': 'block/quartz_block_side',
    'sandstone': 'block/sandstone',
    'red_sandstone': 'block/red_sandstone',
    'barrel': 'block/barrel_side',
    'bee_nest': 'block/bee_nest_front',
    'beehive': 'block/beehive_front',
    'bookshelf': 'block/bookshelf',
    'chiseled_bookshelf': 'block/chiseled_bookshelf_occupied',
    'cartography_table': 'block/cartography_table_side1',
    'fletching_table': 'block/fletching_table_front',
    'loom': 'block/loom_front',
    'smithing_table': 'block/smithing_table_front',
    'stonecutter': 'block/stonecutter_side',
    'jukebox': 'block/jukebox_side',
    'enchanting_table': 'block/enchanting_table_side',
    'lectern': 'block/lectern_front',
    'composter': 'block/composter_side',
    'respawn_anchor': 'block/respawn_anchor_side0',
    'lodestone': 'block/lodestone_side',
    'dried_kelp_block': 'block/dried_kelp_side',
    'snow': 'block/snow',
    'snow_block': 'block/snow',
    'wheat': 'item/wheat',
    'carrots': 'item/carrot',
    'potatoes': 'item/potato',
    'beetroots': 'item/beetroot',
    'sweet_berry_bush': 'item/sweet_berries',
    'cocoa': 'item/cocoa_beans',
    'sugar_cane': 'item/sugar_cane',
    'kelp': 'item/kelp',
    'kelp_plant': 'item/kelp',
    'bamboo': 'item/bamboo',
    'chest': 'block/oak_planks',
    'trapped_chest': 'block/oak_planks',
    'ender_chest': 'block/obsidian',
  };

  /// Repräsentative Item-Icons für bekannte Mobs (Spawn-Eggs sind in Vanilla
  /// graustufen-maskiert, daher nutzen wir charakteristische Drops/Items).
  static const Map<String, String> _mobIconOverrides = <String, String>{
    'creeper': 'item/gunpowder',
    'zombie': 'item/rotten_flesh',
    'husk': 'item/rotten_flesh',
    'drowned': 'item/trident',
    'zombie_villager': 'item/rotten_flesh',
    'skeleton': 'item/bone',
    'stray': 'item/tipped_arrow_base',
    'bogged': 'item/bone',
    'wither_skeleton': 'item/coal',
    'spider': 'item/spider_eye',
    'cave_spider': 'item/fermented_spider_eye',
    'enderman': 'item/ender_pearl',
    'blaze': 'item/blaze_rod',
    'ghast': 'item/ghast_tear',
    'slime': 'item/slime_ball',
    'magma_cube': 'item/magma_cream',
    'phantom': 'item/phantom_membrane',
    'witch': 'item/glass_bottle',
    'shulker': 'item/shulker_shell',
    'guardian': 'item/prismarine_shard',
    'elder_guardian': 'item/prismarine_crystals',
    'ender_dragon': 'item/dragon_breath',
    'wither': 'item/nether_star',
    'warden': 'block/sculk_catalyst_top',
    'breeze': 'item/breeze_rod',
    'piglin': 'item/gold_ingot',
    'piglin_brute': 'item/golden_axe',
    'zombified_piglin': 'item/gold_nugget',
    'hoglin': 'item/porkchop',
    'pillager': 'item/crossbow_standby',
    'vindicator': 'item/iron_axe',
    'evoker': 'item/totem_of_undying',
    'ravager': 'item/saddle',
    'cow': 'item/beef',
    'mooshroom': 'block/red_mushroom',
    'pig': 'item/porkchop',
    'sheep': 'block/white_wool',
    'chicken': 'item/feather',
    'rabbit': 'item/rabbit_foot',
    'horse': 'item/saddle',
    'villager': 'item/emerald',
    'iron_golem': 'item/iron_ingot',
    'snow_golem': 'item/snowball',
    'squid': 'item/ink_sac',
    'glow_squid': 'item/glow_ink_sac',
    'cod': 'item/cod',
    'salmon': 'item/salmon',
    'tropical_fish': 'item/tropical_fish',
    'pufferfish': 'item/pufferfish',
    'turtle': 'item/turtle_scute',
    'bee': 'item/honeycomb',
    'wolf': 'item/bone',
    'cat': 'item/cod',
    'fox': 'item/sweet_berries',
    'axolotl': 'item/axolotl_bucket',
    'frog': 'item/slime_ball',
    'goat': 'item/goat_horn',
    'armadillo': 'item/armadillo_scute',
    'sniffer': 'item/torchflower_seeds',
    'strider': 'item/warped_fungus_on_a_stick',
    'parrot': 'item/feather',
    'bat': 'item/coal',
  };

  /// Liefert priorisierte Kandidaten-URLs für eine Minecraft-ID.
  ///
  /// [category] steuert die Suchreihenfolge (`minecraft:mined` bevorzugt
  /// `block/`, `minecraft:killed`/`minecraft:killed_by` nutzt Mob-Icons,
  /// Advancements und übrige Kategorien bevorzugen `item/` mit `block/`-Fallback).
  static List<String> candidateUrls(String? rawId, {String? category}) {
    if (rawId == null || rawId.trim().isEmpty) return const <String>[];
    final trimmed = rawId.trim().toLowerCase();
    if (!isVanillaMinecraftKey(trimmed)) return const <String>[];

    final id = stripMinecraftNamespace(trimmed);
    if (id.isEmpty || !RegExp(r'^[a-z0-9_]+$').hasMatch(id)) {
      return const <String>[];
    }

    if (category == 'minecraft:killed' || category == 'minecraft:killed_by') {
      final mobPath = _mobIconOverrides[id];
      if (mobPath == null) return const <String>[];
      return <String>['$_baseUrl/$mobPath.png'];
    }

    if (category == 'minecraft:custom') {
      return const <String>[];
    }

    final urls = <String>[];
    void add(String path) {
      final url = '$_baseUrl/$path.png';
      if (!urls.contains(url)) urls.add(url);
    }

    final override = _blockTextureOverrides[id];
    final preferBlock = category == 'minecraft:mined';

    if (preferBlock) {
      if (override != null) add(override);
      add('block/$id');
      add('item/$id');
    } else {
      add('item/$id');
      if (override != null) add(override);
      add('block/$id');
    }

    return urls;
  }
}
