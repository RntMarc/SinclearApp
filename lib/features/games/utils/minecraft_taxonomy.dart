/// Klassifizierung von Minecraft-Mobs, -Blöcken und allgemeinen Statistiken
/// für Filter, Gruppierungen und einheitenreine Diagramme.
library;

/// Verhaltens-Kategorie eines Minecraft-Mobs (für `minecraft:killed` /
/// `minecraft:killed_by`).
enum MinecraftMobCategory {
  hostile('Feindlich'),
  neutral('Neutral'),
  friendly('Friedlich'),
  boss('Bosse'),
  other('Sonstige');

  const MinecraftMobCategory(this.label);

  final String label;
}

/// Thematische Gruppe für abgebaute Blöcke (`minecraft:mined`).
enum MinecraftBlockCategory {
  ores('Erze'),
  wood('Holz'),
  stoneEarth('Stein & Erde'),
  nether('Nether'),
  end('End'),
  farmingNature('Natur & Farm'),
  other('Sonstige');

  const MinecraftBlockCategory(this.label);

  final String label;
}

/// Maßeinheit eines Minecraft-Statistik-Zählers.
///
/// Diagramme dürfen niemals Werte unterschiedlicher Einheiten auf derselben
/// Skala vergleichen (z. B. Zentimeter gegen Ticks oder Stückzahlen).
enum MinecraftStatUnit {
  time('Zeit'),
  distance('Distanz'),
  damage('Schaden'),
  count('Anzahl');

  const MinecraftStatUnit(this.label);

  final String label;
}

/// Thematische Untergruppe innerhalb von `minecraft:custom` („Allgemein“).
enum MinecraftCustomStatGroup {
  time('Zeit'),
  movement('Bewegung'),
  combat('Kampf'),
  interaction('Interaktion & Welt'),
  other('Sonstiges');

  const MinecraftCustomStatGroup(this.label);

  final String label;
}

/// Entfernt den `minecraft:`-Namespace (oder einen fremden Namespace).
String stripMinecraftNamespace(String key) {
  final colon = key.indexOf(':');
  return colon >= 0 ? key.substring(colon + 1) : key;
}

/// Ob der Schlüssel zum Vanilla-Namespace `minecraft:` gehört.
bool isVanillaMinecraftKey(String key) =>
    key.startsWith('minecraft:') || !key.contains(':');

const Set<String> _bossMobs = <String>{
  'ender_dragon',
  'wither',
  'elder_guardian',
  'warden',
};

const Set<String> _hostileMobs = <String>{
  'blaze',
  'bogged',
  'breeze',
  'creaking',
  'creeper',
  'drowned',
  'endermite',
  'evoker',
  'ghast',
  'giant',
  'guardian',
  'hoglin',
  'husk',
  'illusioner',
  'magma_cube',
  'phantom',
  'piglin_brute',
  'pillager',
  'ravager',
  'shulker',
  'silverfish',
  'skeleton',
  'slime',
  'stray',
  'vex',
  'vindicator',
  'witch',
  'wither_skeleton',
  'zoglin',
  'zombie',
  'zombie_villager',
};

const Set<String> _neutralMobs = <String>{
  'bee',
  'cave_spider',
  'dolphin',
  'enderman',
  'fox',
  'goat',
  'iron_golem',
  'llama',
  'panda',
  'piglin',
  'polar_bear',
  'pufferfish',
  'spider',
  'trader_llama',
  'wolf',
  'zombified_piglin',
};

const Set<String> _friendlyMobs = <String>{
  'allay',
  'armadillo',
  'axolotl',
  'bat',
  'camel',
  'cat',
  'chicken',
  'cod',
  'cow',
  'donkey',
  'frog',
  'glow_squid',
  'happy_ghast',
  'horse',
  'mooshroom',
  'mule',
  'ocelot',
  'parrot',
  'pig',
  'rabbit',
  'salmon',
  'sheep',
  'skeleton_horse',
  'sniffer',
  'snow_golem',
  'squid',
  'strider',
  'tadpole',
  'tropical_fish',
  'turtle',
  'villager',
  'wandering_trader',
  'zombie_horse',
};

/// Ordnet einen Mob-Schlüssel (z. B. `minecraft:creeper`) einer
/// Verhaltens-Kategorie zu.
MinecraftMobCategory classifyMinecraftMob(String statKey) {
  final id = stripMinecraftNamespace(statKey).toLowerCase();
  if (_bossMobs.contains(id)) return MinecraftMobCategory.boss;
  if (_hostileMobs.contains(id)) return MinecraftMobCategory.hostile;
  if (_neutralMobs.contains(id)) return MinecraftMobCategory.neutral;
  if (_friendlyMobs.contains(id)) return MinecraftMobCategory.friendly;
  return MinecraftMobCategory.other;
}

const Set<String> _stoneEarthExact = <String>{
  'stone',
  'cobblestone',
  'mossy_cobblestone',
  'smooth_stone',
  'deepslate',
  'cobbled_deepslate',
  'granite',
  'diorite',
  'andesite',
  'tuff',
  'calcite',
  'dripstone_block',
  'pointed_dripstone',
  'dirt',
  'coarse_dirt',
  'rooted_dirt',
  'grass_block',
  'podzol',
  'mycelium',
  'mud',
  'packed_mud',
  'clay',
  'gravel',
  'sand',
  'red_sand',
  'sandstone',
  'red_sandstone',
  'obsidian',
  'crying_obsidian',
  'bedrock',
  'terracotta',
  'snow',
  'snow_block',
  'ice',
  'packed_ice',
  'blue_ice',
  'amethyst_block',
  'budding_amethyst',
};

const Set<String> _woodTokens = <String>{
  'oak',
  'spruce',
  'birch',
  'jungle',
  'acacia',
  'dark_oak',
  'mangrove',
  'cherry',
  'pale_oak',
  'bamboo',
  'crimson',
  'warped',
};

const Set<String> _farmingExact = <String>{
  'wheat',
  'carrots',
  'potatoes',
  'beetroots',
  'melon',
  'pumpkin',
  'carved_pumpkin',
  'sugar_cane',
  'cactus',
  'cocoa',
  'sweet_berry_bush',
  'nether_wart',
  'kelp',
  'kelp_plant',
  'seagrass',
  'tall_seagrass',
  'short_grass',
  'tall_grass',
  'grass',
  'fern',
  'large_fern',
  'vine',
  'moss_block',
  'moss_carpet',
  'hay_block',
  'brown_mushroom',
  'red_mushroom',
  'brown_mushroom_block',
  'red_mushroom_block',
  'mushroom_stem',
  'sculk',
  'sculk_vein',
};

/// Ordnet einen Block-Schlüssel (z. B. `minecraft:diamond_ore`) einer Gruppe zu.
MinecraftBlockCategory classifyMinecraftBlock(String statKey) {
  final id = stripMinecraftNamespace(statKey).toLowerCase();

  if (id.endsWith('_ore') ||
      id == 'ancient_debris' ||
      id.startsWith('raw_') && id.endsWith('_block') ||
      id == 'gilded_blackstone') {
    return MinecraftBlockCategory.ores;
  }

  if (id.startsWith('end_') ||
      id.startsWith('purpur_') ||
      id.startsWith('chorus_') ||
      id == 'shulker_box' ||
      id.endsWith('_shulker_box') ||
      id == 'dragon_egg') {
    return MinecraftBlockCategory.end;
  }

  if (id == 'netherrack' ||
      id.startsWith('nether_') ||
      id.contains('blackstone') ||
      id.contains('basalt') ||
      id.startsWith('soul_') ||
      id == 'glowstone' ||
      id == 'magma_block' ||
      id == 'shroomlight' ||
      id == 'warped_wart_block' ||
      id == 'crimson_nylium' ||
      id == 'warped_nylium' ||
      id == 'quartz_block') {
    return MinecraftBlockCategory.nether;
  }

  if (id.endsWith('_log') ||
      id.endsWith('_wood') ||
      id.endsWith('_planks') ||
      id.endsWith('_stem') ||
      id.endsWith('_hyphae') ||
      id == 'bamboo_block' ||
      id == 'stripped_bamboo_block') {
    return MinecraftBlockCategory.wood;
  }

  if (id.endsWith('_leaves') ||
      id.endsWith('_sapling') ||
      id.endsWith('_flower') ||
      id.endsWith('_tulip') ||
      id.endsWith('_coral') ||
      id.endsWith('_coral_block') ||
      id.endsWith('_coral_fan') ||
      _farmingExact.contains(id)) {
    return MinecraftBlockCategory.farmingNature;
  }

  if (_stoneEarthExact.contains(id) ||
      id.endsWith('_terracotta') ||
      id.endsWith('_concrete') ||
      id.endsWith('_concrete_powder') ||
      id.endsWith('_sandstone') ||
      id.endsWith('_stone') ||
      id.endsWith('_deepslate') ||
      id.endsWith('_tuff') ||
      id.endsWith('_bricks') ||
      id.endsWith('_prismarine')) {
    return MinecraftBlockCategory.stoneEarth;
  }

  for (final wood in _woodTokens) {
    if (id.startsWith('${wood}_') &&
        (id.endsWith('_slab') ||
            id.endsWith('_stairs') ||
            id.endsWith('_fence') ||
            id.endsWith('_fence_gate') ||
            id.endsWith('_door') ||
            id.endsWith('_trapdoor') ||
            id.endsWith('_sign'))) {
      return MinecraftBlockCategory.wood;
    }
  }

  return MinecraftBlockCategory.other;
}

const Set<String> _timeCustomStats = <String>{
  'play_time',
  'total_world_time',
  'sneak_time',
};

const Set<String> _combatCustomStats = <String>{
  'deaths',
  'mob_kills',
  'player_kills',
  'damage_dealt',
  'damage_dealt_absorbed',
  'damage_dealt_resisted',
  'damage_taken',
  'damage_absorbed',
  'damage_resisted',
  'damage_blocked_by_shield',
  'raid_trigger',
  'raid_win',
  'target_hit',
};

const List<String> _interactionPrefixes = <String>[
  'interact_with_',
  'inspect_',
  'open_',
  'clean_',
  'fill_',
  'use_',
  'play_',
  'tune_',
  'pot_',
  'eat_',
];

const Set<String> _interactionExact = <String>{
  'talked_to_villager',
  'traded_with_villager',
  'enchant_item',
  'fish_caught',
  'animals_bred',
  'sleep_in_bed',
  'bell_ring',
  'trigger_trapped_chest',
  'drop',
  'leave_game',
};

/// Bestimmt die Maßeinheit eines Minecraft-Zählers.
MinecraftStatUnit minecraftStatUnit(String category, String stat) {
  final id = stripMinecraftNamespace(stat).toLowerCase();
  if (id.endsWith('_one_cm')) return MinecraftStatUnit.distance;
  if (_timeCustomStats.contains(id) || id.startsWith('time_since_')) {
    return MinecraftStatUnit.time;
  }
  if (id.startsWith('damage_')) return MinecraftStatUnit.damage;
  return MinecraftStatUnit.count;
}

/// Ordnet einen Zähler aus `minecraft:custom` einer thematischen Untergruppe zu.
MinecraftCustomStatGroup classifyMinecraftCustomStat(String statKey) {
  final id = stripMinecraftNamespace(statKey).toLowerCase();
  if (_timeCustomStats.contains(id) || id.startsWith('time_since_')) {
    return MinecraftCustomStatGroup.time;
  }
  if (id.endsWith('_one_cm') || id == 'jump') {
    return MinecraftCustomStatGroup.movement;
  }
  if (_combatCustomStats.contains(id)) {
    return MinecraftCustomStatGroup.combat;
  }
  if (_interactionExact.contains(id)) {
    return MinecraftCustomStatGroup.interaction;
  }
  for (final prefix in _interactionPrefixes) {
    if (id.startsWith(prefix)) return MinecraftCustomStatGroup.interaction;
  }
  return MinecraftCustomStatGroup.other;
}
