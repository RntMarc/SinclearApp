#!/usr/bin/env python3
"""Extrahiert Vanilla-Minecraft-Icons (Blöcke, Items & Mob-Köpfe) aus der
offiziellen Mojang client.jar und packt sie in 3 kompakte Sprite-Atlanten +
manifest.json für die Auslieferung über den API-Server.

Ausgabe (4 Dateien, typischerweise ~350–450 KB insgesamt):
  * blocks.<hash>.png  (16×16-Kacheln, alle Block-Texturen inkl. Model-Auflösung)
  * items.<hash>.png   (16×16-Kacheln, alle Item-Texturen inkl. Model-Auflösung)
  * mobs.<hash>.png    (32×32-Kacheln, zugeschnittene Mob-Köpfe aus Entity-Texturen)
  * manifest.json      (Lookup-Tabellen ID → Kachelindex + Atlas-Metadaten)

Beispiele:
  python3 tool/minecraft_assets.py --build
  python3 tool/minecraft_assets.py --build --jar /pfad/zu/client.jar
  python3 tool/minecraft_assets.py --build --upload --env release
  python3 tool/minecraft_assets.py --build --upload --env preview
"""

from __future__ import annotations

import argparse
import ftplib
import hashlib
import io
import json
import math
import re
import shutil
import sys
import tempfile
import urllib.request
import zipfile
from dataclasses import dataclass
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

try:
    from PIL import Image
except ImportError as exc:  # pragma: no cover
    raise SystemExit(
        'Pillow (PIL) wird benötigt. Installiere es mit: pip install pillow'
    ) from exc

ROOT = Path(__file__).resolve().parent.parent
DEFAULT_OUTPUT_DIR = ROOT / '.minecraft-assets'
ENV_FILE = ROOT / '.env'
MANIFEST_URL = 'https://piston-meta.mojang.com/mc/game/version_manifest_v2.json'
USER_AGENT = 'SinclearBeyond-MinecraftAssets/2.0'
HTTP_TIMEOUT = 120

REMOTE_SUBDIR = 'api/public/minecraft-assets'
ATLAS_FILE_PATTERN = re.compile(r'^(blocks|items|mobs)\.[0-9a-f]{8}\.png$')

BLOCK_TILE_SIZE = 16
BLOCK_COLUMNS = 32
ITEM_TILE_SIZE = 16
ITEM_COLUMNS = 32
MOB_TILE_SIZE = 32
MOB_COLUMNS = 12

# Standard-Tönungen für Graustufen-Texturen (Blätter, Gras, Wasser, Leder).
TINT_GRASS = (124, 189, 107)
TINT_FOLIAGE = (106, 173, 81)
TINT_SPRUCE = (97, 153, 97)
TINT_BIRCH = (128, 167, 85)
TINT_WATER = (63, 118, 228)
TINT_LEATHER = (160, 101, 64)
TINT_POTION = (56, 93, 198)

TINT_OVERRIDES: dict[str, tuple[int, int, int]] = {
    'block/grass_block_top': TINT_GRASS,
    'block/short_grass': TINT_GRASS,
    'block/grass': TINT_GRASS,
    'block/tall_grass_top': TINT_GRASS,
    'block/tall_grass_bottom': TINT_GRASS,
    'block/fern': TINT_GRASS,
    'block/large_fern_top': TINT_GRASS,
    'block/large_fern_bottom': TINT_GRASS,
    'block/sugar_cane': TINT_GRASS,
    'block/oak_leaves': TINT_FOLIAGE,
    'block/jungle_leaves': TINT_FOLIAGE,
    'block/acacia_leaves': TINT_FOLIAGE,
    'block/dark_oak_leaves': TINT_FOLIAGE,
    'block/mangrove_leaves': TINT_FOLIAGE,
    'block/vine': TINT_FOLIAGE,
    'block/lily_pad': TINT_FOLIAGE,
    'block/spruce_leaves': TINT_SPRUCE,
    'block/birch_leaves': TINT_BIRCH,
    'block/water_still': TINT_WATER,
    'block/water_flow': TINT_WATER,
    'item/leather_helmet': TINT_LEATHER,
    'item/leather_chestplate': TINT_LEATHER,
    'item/leather_leggings': TINT_LEATHER,
    'item/leather_boots': TINT_LEATHER,
    'item/leather_horse_armor': TINT_LEATHER,
    'item/potion_overlay': TINT_POTION,
}

# Repräsentative Front-/Seiten-Texturen für Blöcke mit mehreren Seiten.
BLOCK_TEXTURE_OVERRIDES: dict[str, str] = {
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
    'barrel': 'block/barrel_side',
    'bee_nest': 'block/bee_nest_front',
    'beehive': 'block/beehive_front',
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
    'crafter': 'block/crafter_north',
    'trial_spawner': 'block/trial_spawner_side_inactive',
    'vault': 'block/vault_front_off',
    'snow': 'block/snow',
    'snow_block': 'block/snow',
    'water': 'block/water_still',
    'lava': 'block/lava_still',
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
    'bell': 'item/bell',
    'campfire': 'item/campfire',
    'soul_campfire': 'item/soul_campfire',
    'lantern': 'item/lantern',
    'soul_lantern': 'item/soul_lantern',
    'chain': 'item/chain',
    'brewing_stand': 'item/brewing_stand',
    'cauldron': 'item/cauldron',
    'flower_pot': 'item/flower_pot',
    'cake': 'item/cake',
    'candle': 'item/candle',
    'hopper': 'item/hopper',
    'repeater': 'item/repeater',
    'comparator': 'item/comparator',
    'redstone_wire': 'item/redstone',
    'tripwire': 'item/string',
    'iron_door': 'item/iron_door',
    'oak_door': 'item/oak_door',
    'spruce_door': 'item/spruce_door',
    'birch_door': 'item/birch_door',
    'jungle_door': 'item/jungle_door',
    'acacia_door': 'item/acacia_door',
    'dark_oak_door': 'item/dark_oak_door',
    'mangrove_door': 'item/mangrove_door',
    'cherry_door': 'item/cherry_door',
    'bamboo_door': 'item/bamboo_door',
    'crimson_door': 'item/crimson_door',
    'warped_door': 'item/warped_door',
    'pale_oak_door': 'item/pale_oak_door',
    'copper_door': 'item/copper_door',
    'exposed_copper_door': 'item/exposed_copper_door',
    'weathered_copper_door': 'item/weathered_copper_door',
    'oxidized_copper_door': 'item/oxidized_copper_door',
    'waxed_copper_door': 'item/copper_door',
    'waxed_exposed_copper_door': 'item/exposed_copper_door',
    'waxed_weathered_copper_door': 'item/weathered_copper_door',
    'waxed_oxidized_copper_door': 'item/oxidized_copper_door',
}

ITEM_TEXTURE_OVERRIDES: dict[str, str] = {
    'clock': 'item/clock_00',
    'compass': 'item/compass_16',
    'recovery_compass': 'item/recovery_compass_16',
    'crossbow': 'item/crossbow_standby',
    'bow': 'item/bow',
    'fishing_rod': 'item/fishing_rod',
    'spyglass': 'item/spyglass',
    'trident': 'item/trident',
    'potion': 'item/potion',
    'splash_potion': 'item/splash_potion',
    'lingering_potion': 'item/lingering_potion',
    'tipped_arrow': 'item/tipped_arrow_base',
    'filled_map': 'item/filled_map',
    'bundle': 'item/bundle',
    'decorated_pot': 'block/bricks',
}

WOOD_TYPES = (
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
)

DYE_COLORS = (
    'white',
    'orange',
    'magenta',
    'light_blue',
    'yellow',
    'lime',
    'pink',
    'gray',
    'light_gray',
    'cyan',
    'purple',
    'blue',
    'brown',
    'green',
    'red',
    'black',
)

MODEL_TEXTURE_PRIORITY = (
    'front',
    'north',
    'side',
    'all',
    'layer0',
    'texture',
    'top',
    'up',
    'cross',
    'plant',
    'crop',
    'wall',
    'planks',
    'wool',
    'pane',
    'end',
    'bottom',
    'fan',
    'rail',
    'fire',
    'pattern',
    'particle',
)


@dataclass(frozen=True)
class MobOverlay:
    """Zusätzlicher Layer (z. B. Hut, leuchtende Augen, Nase, Fell) über dem Kopf."""

    textures: tuple[str, ...]
    box: tuple[int, int, int, int]
    dest: tuple[int, int, int, int] | None = None
    ref_size: tuple[int, int] | None = None


@dataclass(frozen=True)
class MobHeadSpec:
    """UV-Zuschnitt-Definition für einen Vanilla-Mob-Kopf aus entity-Texturen."""

    textures: tuple[str, ...]
    box: tuple[int, int, int, int]
    ref_size: tuple[int, int] = (64, 64)
    overlays: tuple[MobOverlay, ...] = ()


def _humanoid(
    *textures: str,
    hat: bool = True,
    ref_size: tuple[int, int] = (64, 64),
    extra_overlays: tuple[MobOverlay, ...] = (),
) -> MobHeadSpec:
    overlays = list(extra_overlays)
    if hat:
        overlays.insert(
            0,
            MobOverlay(textures=textures, box=(40, 8, 48, 16), ref_size=ref_size),
        )
    return MobHeadSpec(
        textures=textures,
        box=(8, 8, 16, 16),
        ref_size=ref_size,
        overlays=tuple(overlays),
    )


def _illager_or_villager(
    *textures: str,
    ref_size: tuple[int, int] = (64, 64),
    hat: bool = False,
) -> MobHeadSpec:
    # Villager/Illager-Kopf ist 8×10 bei (8, 8, 16, 18), Nase bei (26, 2, 28, 6).
    overlays = [
        MobOverlay(
            textures=textures,
            box=(26, 2, 28, 6),
            dest=(3, 7, 5, 11),
            ref_size=ref_size,
        ),
    ]
    if hat:
        overlays.append(
            MobOverlay(textures=textures, box=(40, 8, 48, 18), ref_size=ref_size)
        )
    return MobHeadSpec(
        textures=textures,
        box=(8, 8, 16, 18),
        ref_size=ref_size,
        overlays=tuple(overlays),
    )


# Vollständige UV-Tabelle für Vanilla-Mob-Köpfe (alle 84+ Vanilla-Mobs aus
# minecraft_taxonomy.dart + player). Mehrere Textur-Kandidaten je Mob decken
# sowohl 1.21.4 als auch neuere Mojang-Umbenennungen (z. B. temperate_cow) ab.
MOB_HEAD_SPECS: dict[str, MobHeadSpec] = {
    # ── Bosse ────────────────────────────────────────────────────────────────
    'ender_dragon': MobHeadSpec(
        textures=('entity/enderdragon/dragon',),
        box=(128, 46, 144, 62),
        ref_size=(256, 256),
        overlays=(
            MobOverlay(
                textures=('entity/enderdragon/dragon_eyes',),
                box=(128, 46, 144, 62),
                ref_size=(256, 256),
            ),
        ),
    ),
    'wither': MobHeadSpec(
        textures=('entity/wither/wither',),
        box=(8, 8, 16, 16),
        ref_size=(64, 64),
    ),
    'elder_guardian': MobHeadSpec(
        textures=('entity/guardian_elder',),
        box=(16, 16, 28, 28),
        ref_size=(64, 64),
    ),
    'warden': MobHeadSpec(
        textures=('entity/warden/warden',),
        box=(16, 48, 32, 64),
        ref_size=(128, 128),
        overlays=(
            MobOverlay(
                textures=('entity/warden/warden_bioluminescent_layer',),
                box=(16, 48, 32, 64),
                ref_size=(128, 128),
            ),
        ),
    ),
    # ── Feindliche Mobs ──────────────────────────────────────────────────────
    'blaze': _humanoid('entity/blaze', hat=False, ref_size=(64, 32)),
    'bogged': _humanoid(
        'entity/skeleton/bogged',
        hat=False,
        ref_size=(64, 32),
        extra_overlays=(
            MobOverlay(
                textures=('entity/skeleton/bogged_overlay',),
                box=(8, 8, 16, 16),
                ref_size=(64, 32),
            ),
        ),
    ),
    'breeze': _humanoid(
        'entity/breeze/breeze',
        hat=False,
        ref_size=(32, 32),
        extra_overlays=(
            MobOverlay(
                textures=('entity/breeze/breeze_eyes',),
                box=(8, 8, 16, 16),
                ref_size=(32, 32),
            ),
        ),
    ),
    'creaking': MobHeadSpec(
        textures=('entity/creaking/creaking',),
        box=(8, 8, 14, 18),
        ref_size=(64, 64),
        overlays=(
            MobOverlay(
                textures=('entity/creaking/creaking_eyes',),
                box=(8, 8, 14, 18),
                ref_size=(64, 64),
            ),
        ),
    ),
    'creeper': _humanoid('entity/creeper/creeper', hat=False, ref_size=(64, 32)),
    'drowned': _humanoid(
        'entity/zombie/drowned',
        hat=True,
        extra_overlays=(
            MobOverlay(
                textures=('entity/zombie/drowned_outer_layer',),
                box=(8, 8, 16, 16),
                ref_size=(64, 64),
            ),
        ),
    ),
    'endermite': MobHeadSpec(
        textures=('entity/endermite',),
        box=(3, 3, 7, 6),
        ref_size=(64, 32),
    ),
    'evoker': _illager_or_villager('entity/illager/evoker'),
    'ghast': MobHeadSpec(
        textures=('entity/ghast/ghast',),
        box=(16, 16, 32, 32),
        ref_size=(64, 32),
    ),
    'giant': _humanoid('entity/zombie/zombie', hat=True),
    'guardian': MobHeadSpec(
        textures=('entity/guardian',),
        box=(16, 16, 28, 28),
        ref_size=(64, 64),
    ),
    'hoglin': MobHeadSpec(
        textures=('entity/hoglin/hoglin',),
        box=(79, 19, 95, 25),
        ref_size=(128, 64),
    ),
    'husk': _humanoid('entity/zombie/husk', hat=True),
    'illusioner': _illager_or_villager('entity/illager/illusioner', hat=True),
    'magma_cube': MobHeadSpec(
        textures=('entity/slime/magmacube',),
        box=(8, 8, 16, 16),
        ref_size=(64, 32),
    ),
    'phantom': MobHeadSpec(
        textures=('entity/phantom',),
        box=(5, 5, 12, 8),
        ref_size=(64, 64),
        overlays=(
            MobOverlay(
                textures=('entity/phantom_eyes',),
                box=(5, 5, 12, 8),
                ref_size=(64, 64),
            ),
        ),
    ),
    'piglin_brute': _humanoid(
        'entity/piglin/piglin_brute',
        hat=True,
        extra_overlays=(
            MobOverlay(
                textures=('entity/piglin/piglin_brute',),
                box=(32, 2, 36, 6),
                dest=(2, 4, 6, 8),
                ref_size=(64, 64),
            ),
        ),
    ),
    'pillager': _illager_or_villager('entity/illager/pillager'),
    'ravager': MobHeadSpec(
        textures=('entity/illager/ravager',),
        box=(16, 16, 32, 36),
        ref_size=(128, 128),
    ),
    'shulker': MobHeadSpec(
        textures=('entity/shulker/shulker', 'entity/shulker/shulker_purple'),
        box=(6, 58, 12, 64),
        ref_size=(64, 64),
    ),
    'silverfish': MobHeadSpec(
        textures=('entity/silverfish',),
        box=(2, 2, 5, 4),
        ref_size=(64, 32),
    ),
    'skeleton': _humanoid('entity/skeleton/skeleton', hat=False, ref_size=(64, 32)),
    'slime': MobHeadSpec(
        textures=('entity/slime/slime',),
        box=(8, 24, 16, 32),
        ref_size=(64, 32),
        overlays=(
            MobOverlay(
                textures=('entity/slime/slime',),
                box=(8, 8, 16, 16),
                ref_size=(64, 32),
            ),
        ),
    ),
    'stray': _humanoid(
        'entity/skeleton/stray',
        hat=False,
        ref_size=(64, 32),
        extra_overlays=(
            MobOverlay(
                textures=('entity/skeleton/stray_overlay',),
                box=(8, 8, 16, 16),
                ref_size=(64, 32),
            ),
        ),
    ),
    'vex': MobHeadSpec(
        textures=('entity/illager/vex',),
        box=(5, 5, 10, 10),
        ref_size=(32, 32),
    ),
    'vindicator': _illager_or_villager('entity/illager/vindicator'),
    'witch': _illager_or_villager('entity/witch', ref_size=(64, 128)),
    'wither_skeleton': _humanoid(
        'entity/skeleton/wither_skeleton',
        hat=False,
        ref_size=(64, 32),
    ),
    'zoglin': MobHeadSpec(
        textures=('entity/hoglin/zoglin',),
        box=(79, 19, 95, 25),
        ref_size=(128, 64),
    ),
    'zombie': _humanoid('entity/zombie/zombie', hat=True),
    'zombie_villager': _illager_or_villager(
        'entity/zombie_villager/zombie_villager',
        hat=True,
    ),
    # ── Neutrale Mobs ────────────────────────────────────────────────────────
    'bee': MobHeadSpec(
        textures=('entity/bee/bee',),
        box=(10, 10, 17, 17),
        ref_size=(64, 64),
    ),
    'cave_spider': MobHeadSpec(
        textures=('entity/spider/cave_spider',),
        box=(40, 12, 48, 20),
        ref_size=(64, 32),
        overlays=(
            MobOverlay(
                textures=('entity/spider_eyes',),
                box=(40, 12, 48, 20),
                ref_size=(64, 32),
            ),
        ),
    ),
    'dolphin': MobHeadSpec(
        textures=('entity/dolphin',),
        box=(6, 6, 14, 13),
        ref_size=(64, 64),
    ),
    'enderman': _humanoid(
        'entity/enderman/enderman',
        hat=False,
        ref_size=(64, 32),
        extra_overlays=(
            MobOverlay(
                textures=('entity/enderman/enderman_eyes',),
                box=(8, 8, 16, 16),
                ref_size=(64, 32),
            ),
        ),
    ),
    'fox': MobHeadSpec(
        textures=('entity/fox/fox',),
        box=(7, 11, 15, 17),
        ref_size=(48, 32),
    ),
    'goat': MobHeadSpec(
        textures=('entity/goat/goat',),
        box=(10, 10, 15, 17),
        ref_size=(64, 64),
    ),
    'iron_golem': MobHeadSpec(
        textures=('entity/iron_golem/iron_golem',),
        box=(8, 8, 16, 18),
        ref_size=(128, 128),
    ),
    'llama': MobHeadSpec(
        textures=('entity/llama/creamy', 'entity/llama/white', 'entity/llama/brown'),
        box=(6, 20, 14, 30),
        ref_size=(128, 64),
    ),
    'panda': MobHeadSpec(
        textures=('entity/panda/panda',),
        box=(9, 15, 22, 25),
        ref_size=(64, 64),
    ),
    'piglin': _humanoid(
        'entity/piglin/piglin',
        hat=True,
        extra_overlays=(
            MobOverlay(
                textures=('entity/piglin/piglin',),
                box=(32, 2, 36, 6),
                dest=(2, 4, 6, 8),
                ref_size=(64, 64),
            ),
        ),
    ),
    'polar_bear': MobHeadSpec(
        textures=('entity/bear/polarbear',),
        box=(7, 7, 14, 14),
        ref_size=(128, 64),
    ),
    'pufferfish': MobHeadSpec(
        textures=('entity/fish/pufferfish',),
        box=(8, 8, 16, 16),
        ref_size=(32, 32),
    ),
    'spider': MobHeadSpec(
        textures=('entity/spider/spider',),
        box=(40, 12, 48, 20),
        ref_size=(64, 32),
        overlays=(
            MobOverlay(
                textures=('entity/spider_eyes',),
                box=(40, 12, 48, 20),
                ref_size=(64, 32),
            ),
        ),
    ),
    'trader_llama': MobHeadSpec(
        textures=('entity/llama/brown', 'entity/llama/creamy'),
        box=(6, 20, 14, 30),
        ref_size=(128, 64),
    ),
    'wolf': MobHeadSpec(
        textures=('entity/wolf/wolf', 'entity/wolf/wolf_pale'),
        box=(4, 4, 10, 10),
        ref_size=(64, 32),
    ),
    'zombified_piglin': _humanoid('entity/piglin/zombified_piglin', hat=True),
    # ── Friedliche Mobs ──────────────────────────────────────────────────────
    'allay': MobHeadSpec(
        textures=('entity/allay/allay',),
        box=(5, 5, 10, 10),
        ref_size=(32, 32),
    ),
    'armadillo': MobHeadSpec(
        textures=('entity/armadillo',),
        box=(45, 18, 48, 23),
        ref_size=(64, 64),
    ),
    'axolotl': MobHeadSpec(
        textures=('entity/axolotl/axolotl_lucy', 'entity/axolotl/axolotl_wild'),
        box=(5, 6, 13, 11),
        ref_size=(64, 64),
    ),
    'bat': MobHeadSpec(
        textures=('entity/bat',),
        box=(3, 10, 7, 13),
        ref_size=(32, 32),
    ),
    'camel': MobHeadSpec(
        textures=('entity/camel/camel',),
        box=(28, 7, 35, 14),
        ref_size=(128, 128),
    ),
    'cat': MobHeadSpec(
        textures=('entity/cat/tabby', 'entity/cat/calico', 'entity/cat/siamese'),
        box=(5, 4, 10, 8),
        ref_size=(64, 32),
    ),
    'chicken': MobHeadSpec(
        textures=('entity/chicken/temperate_chicken', 'entity/chicken'),
        box=(3, 3, 7, 9),
        ref_size=(64, 32),
    ),
    'cod': MobHeadSpec(
        textures=('entity/fish/cod',),
        box=(14, 3, 16, 7),
        ref_size=(32, 32),
    ),
    'cow': MobHeadSpec(
        textures=('entity/cow/temperate_cow', 'entity/cow/cow'),
        box=(6, 6, 14, 14),
        ref_size=(64, 32),
    ),
    'donkey': MobHeadSpec(
        textures=('entity/horse/donkey',),
        box=(7, 20, 14, 25),
        ref_size=(64, 64),
    ),
    'frog': MobHeadSpec(
        textures=('entity/frog/temperate_frog',),
        box=(30, 8, 37, 11),
        ref_size=(48, 48),
    ),
    'glow_squid': MobHeadSpec(
        textures=('entity/squid/glow_squid',),
        box=(12, 12, 24, 28),
        ref_size=(64, 32),
    ),
    'happy_ghast': MobHeadSpec(
        textures=('entity/ghast/happy_ghast',),
        box=(16, 16, 32, 32),
        ref_size=(64, 64),
    ),
    'horse': MobHeadSpec(
        textures=('entity/horse/horse_chestnut', 'entity/horse/horse_brown'),
        box=(7, 20, 14, 25),
        ref_size=(64, 64),
    ),
    'mooshroom': MobHeadSpec(
        textures=('entity/cow/red_mooshroom',),
        box=(6, 6, 14, 14),
        ref_size=(64, 32),
    ),
    'mule': MobHeadSpec(
        textures=('entity/horse/mule',),
        box=(7, 20, 14, 25),
        ref_size=(64, 64),
    ),
    'ocelot': MobHeadSpec(
        textures=('entity/cat/ocelot',),
        box=(5, 4, 10, 8),
        ref_size=(64, 32),
    ),
    'parrot': MobHeadSpec(
        textures=('entity/parrot/parrot_red_blue', 'entity/parrot/parrot_green'),
        box=(4, 4, 6, 7),
        ref_size=(32, 32),
    ),
    'pig': MobHeadSpec(
        textures=('entity/pig/temperate_pig', 'entity/pig/pig'),
        box=(8, 8, 16, 16),
        ref_size=(64, 32),
        overlays=(
            MobOverlay(
                textures=('entity/pig/temperate_pig', 'entity/pig/pig'),
                box=(17, 17, 21, 20),
                dest=(2, 4, 6, 7),
                ref_size=(64, 32),
            ),
        ),
    ),
    'rabbit': MobHeadSpec(
        textures=('entity/rabbit/brown', 'entity/rabbit/white'),
        box=(37, 5, 42, 9),
        ref_size=(64, 32),
    ),
    'salmon': MobHeadSpec(
        textures=('entity/fish/salmon',),
        box=(25, 3, 27, 7),
        ref_size=(32, 32),
    ),
    'sheep': MobHeadSpec(
        textures=('entity/sheep/sheep',),
        box=(8, 8, 14, 14),
        ref_size=(64, 32),
        overlays=(
            MobOverlay(
                textures=('entity/sheep/sheep_fur', 'entity/sheep/sheep_wool'),
                box=(6, 6, 12, 12),
                ref_size=(64, 32),
            ),
        ),
    ),
    'skeleton_horse': MobHeadSpec(
        textures=('entity/horse/horse_skeleton',),
        box=(7, 20, 14, 25),
        ref_size=(64, 64),
    ),
    'sniffer': MobHeadSpec(
        textures=('entity/sniffer/sniffer',),
        box=(21, 15, 34, 27),
        ref_size=(192, 192),
    ),
    'snow_golem': MobHeadSpec(
        textures=('block/carved_pumpkin',),
        box=(0, 0, 16, 16),
        ref_size=(16, 16),
    ),
    'squid': MobHeadSpec(
        textures=('entity/squid/squid',),
        box=(12, 12, 24, 28),
        ref_size=(64, 32),
    ),
    'strider': MobHeadSpec(
        textures=('entity/strider/strider',),
        box=(16, 16, 32, 30),
        ref_size=(64, 128),
    ),
    'tadpole': MobHeadSpec(
        textures=('entity/tadpole/tadpole',),
        box=(3, 3, 6, 5),
        ref_size=(16, 16),
    ),
    'tropical_fish': MobHeadSpec(
        textures=('entity/fish/tropical_a',),
        box=(2, 2, 8, 5),
        ref_size=(32, 32),
    ),
    'turtle': MobHeadSpec(
        textures=('entity/turtle/big_sea_turtle',),
        box=(8, 5, 14, 10),
        ref_size=(128, 64),
    ),
    'villager': _illager_or_villager('entity/villager/villager'),
    'wandering_trader': _illager_or_villager('entity/wandering_trader', hat=True),
    'zombie_horse': MobHeadSpec(
        textures=('entity/horse/horse_zombie',),
        box=(7, 20, 14, 25),
        ref_size=(64, 64),
    ),
    'player': _humanoid('entity/player/wide/steve', 'entity/steve', hat=True),
}


# ══════════════════════════════════════════════════════════════════════════
#  MOJANG DOWNLOAD HELPER
# ══════════════════════════════════════════════════════════════════════════


def _request(url: str):
    req = urllib.request.Request(url, headers={'User-Agent': USER_AGENT})
    return urllib.request.urlopen(req, timeout=HTTP_TIMEOUT)


def fetch_json(url: str) -> dict[str, Any]:
    with _request(url) as response:
        return json.loads(response.read().decode('utf-8'))


def sha1_file(path: Path) -> str:
    digest = hashlib.sha1()
    with open(path, 'rb') as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b''):
            digest.update(chunk)
    return digest.hexdigest()


def resolve_version(requested_version: str | None = None) -> dict[str, Any]:
    manifest = fetch_json(MANIFEST_URL)
    if requested_version:
        for entry in manifest.get('versions', []):
            if entry.get('id') == requested_version:
                return entry
        raise RuntimeError(
            f'Minecraft-Java-Version {requested_version!r} nicht im Manifest gefunden.'
        )

    release = (manifest.get('latest') or {}).get('release')
    if not release:
        raise RuntimeError('Manifest enthält kein latest.release.')

    for entry in manifest.get('versions', []):
        if entry.get('id') == release:
            return entry
    raise RuntimeError(
        f'Latest-Release {release!r} nicht in der Versionsliste gefunden.'
    )


def download_client_jar(version_entry: dict[str, Any], target_path: Path) -> None:
    details = fetch_json(version_entry['url'])
    client = (details.get('downloads') or {}).get('client') or {}
    url = client.get('url')
    expected_sha1 = client.get('sha1')
    if not url or not expected_sha1:
        raise RuntimeError('Version-JSON enthält keine Client-Download-URL.')

    with _request(url) as response, open(target_path, 'wb') as target:
        shutil.copyfileobj(response, target)

    actual_sha1 = sha1_file(target_path)
    if actual_sha1 != expected_sha1:
        raise RuntimeError(
            f'Client-JAR-SHA1 stimmt nicht: {actual_sha1} != {expected_sha1}'
        )


# ══════════════════════════════════════════════════════════════════════════
#  JAR MODEL & TEXTURE RESOLVER
# ══════════════════════════════════════════════════════════════════════════


def _strip_mc_namespace(value: str) -> str:
    return value[10:] if value.startswith('minecraft:') else value


class JarAssetReader:
    """Liest Modelle, Blockstates und Texturen aus einer Minecraft client.jar."""

    def __init__(self, archive: zipfile.ZipFile) -> None:
        self.archive = archive
        self.names = set(archive.namelist())
        self._model_cache: dict[str, dict[str, Any] | None] = {}
        self._texture_cache: dict[str, Image.Image | None] = {}

    def has_texture(self, texture_ref: str) -> bool:
        path = f'assets/minecraft/textures/{_strip_mc_namespace(texture_ref)}.png'
        return path in self.names

    def load_image(self, texture_ref: str) -> Image.Image | None:
        key = _strip_mc_namespace(texture_ref)
        if key in self._texture_cache:
            cached = self._texture_cache[key]
            return cached.copy() if cached is not None else None

        path = f'assets/minecraft/textures/{key}.png'
        if path not in self.names:
            self._texture_cache[key] = None
            return None

        try:
            raw = self.archive.read(path)
            image = Image.open(io.BytesIO(raw)).convert('RGBA')
        except Exception:
            self._texture_cache[key] = None
            return None

        self._texture_cache[key] = image
        return image.copy()

    def load_tile_16(self, texture_ref: str) -> Image.Image | None:
        key = _strip_mc_namespace(texture_ref)
        img = self.load_image(key)
        if img is None:
            return None

        w, h = img.size
        # Animierte Textur-Streifen (z. B. Wasser, Lava, Prismarin):
        # ersten quadratischen Frame ausschneiden.
        if w > 0 and h > w and h % w == 0:
            img = img.crop((0, 0, w, w))
            w, h = img.size

        if (w, h) != (16, 16):
            img = img.resize((16, 16), Image.Resampling.NEAREST)

        tint = TINT_OVERRIDES.get(key)
        if tint is not None:
            img = _apply_tint(img, tint)
        return img

    def load_model(self, model_ref: str) -> dict[str, Any] | None:
        key = _strip_mc_namespace(model_ref)
        if key in self._model_cache:
            return self._model_cache[key]

        path = f'assets/minecraft/models/{key}.json'
        if path not in self.names:
            self._model_cache[key] = None
            return None

        try:
            data = json.loads(self.archive.read(path).decode('utf-8'))
            if not isinstance(data, dict):
                data = None
        except Exception:
            data = None
        self._model_cache[key] = data
        return data

    def resolve_model_textures(
        self,
        model_ref: str,
        _depth: int = 0,
    ) -> dict[str, str]:
        if _depth > 16:
            return {}
        data = self.load_model(model_ref)
        if not data:
            return {}

        merged: dict[str, str] = {}
        parent = data.get('parent')
        if isinstance(parent, str) and parent:
            merged.update(self.resolve_model_textures(parent, _depth + 1))

        textures = data.get('textures')
        if isinstance(textures, dict):
            for k, v in textures.items():
                if isinstance(k, str) and isinstance(v, str):
                    merged[k] = v

        # Textur-Referenzen (#side -> #all -> block/stone) auflösen.
        resolved: dict[str, str] = {}
        for k, v in merged.items():
            cur = v
            seen: set[str] = set()
            while cur.startswith('#') and cur not in seen:
                seen.add(cur)
                nxt = merged.get(cur[1:])
                if not nxt:
                    break
                cur = nxt
            if not cur.startswith('#'):
                resolved[k] = _strip_mc_namespace(cur)
        return resolved

    def pick_texture_from_model(self, model_ref: str) -> str | None:
        textures = self.resolve_model_textures(model_ref)
        if not textures:
            return None

        for key in MODEL_TEXTURE_PRIORITY:
            ref = textures.get(key)
            if ref and self.has_texture(ref):
                return ref
        for ref in textures.values():
            if ref and self.has_texture(ref):
                return ref
        return None

    def first_model_from_blockstate(self, block_id: str) -> str | None:
        path = f'assets/minecraft/blockstates/{block_id}.json'
        if path not in self.names:
            return None
        try:
            data = json.loads(self.archive.read(path).decode('utf-8'))
        except Exception:
            return None
        if not isinstance(data, dict):
            return None

        variants = data.get('variants')
        if isinstance(variants, dict):
            # Bevorzuge Default-Variante "" wenn vorhanden.
            preferred_keys = sorted(
                variants.keys(),
                key=lambda k: (0 if k == '' else 1, k),
            )
            for key in preferred_keys:
                model = _extract_model_ref(variants[key])
                if model:
                    return model

        multipart = data.get('multipart')
        if isinstance(multipart, list):
            for part in multipart:
                if isinstance(part, dict):
                    model = _extract_model_ref(part.get('apply'))
                    if model:
                        return model
        return None

    def first_model_from_item_definition(self, item_id: str) -> str | None:
        path = f'assets/minecraft/items/{item_id}.json'
        if path not in self.names:
            return None
        try:
            data = json.loads(self.archive.read(path).decode('utf-8'))
        except Exception:
            return None
        return _extract_item_def_model(data)


def _extract_model_ref(node: Any) -> str | None:
    if isinstance(node, dict):
        model = node.get('model')
        if isinstance(model, str) and model:
            return _strip_mc_namespace(model)
    elif isinstance(node, list):
        for item in node:
            found = _extract_model_ref(item)
            if found:
                return found
    return None


def _extract_item_def_model(node: Any) -> str | None:
    if isinstance(node, dict):
        model = node.get('model')
        if isinstance(model, str) and model:
            return _strip_mc_namespace(model)
        if isinstance(model, dict):
            found = _extract_item_def_model(model)
            if found:
                return found
        for key in ('fallback', 'on_false', 'on_true', 'base'):
            if key in node:
                found = _extract_item_def_model(node[key])
                if found:
                    return found
        for key in ('cases', 'entries', 'models'):
            val = node.get(key)
            if isinstance(val, list):
                for entry in val:
                    found = _extract_item_def_model(entry)
                    if found:
                        return found
    elif isinstance(node, list):
        for entry in node:
            found = _extract_item_def_model(entry)
            if found:
                return found
    return None


def _apply_tint(image: Image.Image, tint: tuple[int, int, int]) -> Image.Image:
    tr, tg, tb = tint
    out = image.copy()
    pixels = out.load()
    w, h = out.size
    for y in range(h):
        for x in range(w):
            r, g, b, a = pixels[x, y]
            if a == 0:
                continue
            pixels[x, y] = (
                (r * tr) // 255,
                (g * tg) // 255,
                (b * tb) // 255,
                a,
            )
    return out


# ══════════════════════════════════════════════════════════════════════════
#  FALLBACK-HEURISTIKEN FÜR SPEZIELLE BLÖCKE & ITEMS
# ══════════════════════════════════════════════════════════════════════════


def _heuristic_block_texture(reader: JarAssetReader, block_id: str) -> str | None:
    # Gefärbte Blöcke ohne eigene Block-Textur (Betten, Banner, Teppiche, Shulker)
    for color in DYE_COLORS:
        if block_id in (
            f'{color}_bed',
            f'{color}_banner',
            f'{color}_wall_banner',
            f'{color}_carpet',
        ):
            ref = f'block/{color}_wool'
            if reader.has_texture(ref):
                return ref
        if block_id == f'{color}_shulker_box':
            for candidate in (f'block/{color}_shulker_box', f'block/{color}_concrete'):
                if reader.has_texture(candidate):
                    return candidate

    # Holz-Schilder & Hängeschilder → jeweilige Planken
    for wood in WOOD_TYPES:
        if block_id in (
            f'{wood}_sign',
            f'{wood}_wall_sign',
            f'{wood}_hanging_sign',
            f'{wood}_wall_hanging_sign',
        ):
            for candidate in (f'item/{wood}_sign', f'block/{wood}_planks'):
                if reader.has_texture(candidate):
                    return candidate

    # Eingetopfte Pflanzen → Textur der Pflanze
    if block_id.startswith('potted_'):
        plant = block_id[len('potted_'):]
        for candidate in (f'block/{plant}', f'item/{plant}'):
            if reader.has_texture(candidate):
                return candidate

    # Wand-Fackeln / Wand-Köpfe / Wand-Fächer
    if '_wall_' in block_id:
        base = block_id.replace('_wall_', '_')
        for candidate in (f'block/{base}', f'item/{base}'):
            if reader.has_texture(candidate):
                return candidate
    if block_id.startswith('wall_'):
        base = block_id[len('wall_'):]
        for candidate in (f'block/{base}', f'item/{base}'):
            if reader.has_texture(candidate):
                return candidate

    return None


def resolve_block_texture(reader: JarAssetReader, block_id: str) -> str | None:
    override = BLOCK_TEXTURE_OVERRIDES.get(block_id)
    if override and reader.has_texture(override):
        return override

    model = reader.first_model_from_blockstate(block_id)
    if model:
        tex = reader.pick_texture_from_model(model)
        if tex:
            return tex

    tex = reader.pick_texture_from_model(f'block/{block_id}')
    if tex:
        return tex

    if reader.has_texture(f'block/{block_id}'):
        return f'block/{block_id}'
    if reader.has_texture(f'item/{block_id}'):
        return f'item/{block_id}'

    return _heuristic_block_texture(reader, block_id)


def resolve_item_texture(reader: JarAssetReader, item_id: str) -> str | None:
    override = ITEM_TEXTURE_OVERRIDES.get(item_id)
    if override and reader.has_texture(override):
        return override

    item_model = reader.first_model_from_item_definition(item_id)
    if item_model:
        tex = reader.pick_texture_from_model(item_model)
        if tex:
            return tex

    tex = reader.pick_texture_from_model(f'item/{item_id}')
    if tex:
        return tex

    if reader.has_texture(f'item/{item_id}'):
        return f'item/{item_id}'

    # Viele Items repräsentieren Blöcke (z. B. stone, oak_stairs).
    return resolve_block_texture(reader, item_id)


# ══════════════════════════════════════════════════════════════════════════
#  MOB-KOPF-EXTRAKTION
# ══════════════════════════════════════════════════════════════════════════


def _scaled_box(
    img_size: tuple[int, int],
    ref_size: tuple[int, int],
    box: tuple[int, int, int, int],
) -> tuple[int, int, int, int]:
    iw, ih = img_size
    rw, rh = ref_size
    sx = iw / rw
    sy = ih / rh
    x0 = max(0, min(iw, int(round(box[0] * sx))))
    y0 = max(0, min(ih, int(round(box[1] * sy))))
    x1 = max(x0 + 1, min(iw, int(round(box[2] * sx))))
    y1 = max(y0 + 1, min(ih, int(round(box[3] * sy))))
    return (x0, y0, x1, y1)


def _load_first_texture(
    reader: JarAssetReader,
    candidates: tuple[str, ...],
) -> Image.Image | None:
    for ref in candidates:
        img = reader.load_image(ref)
        if img is not None:
            return img
    return None


def _fit_tile(img: Image.Image, tile_size: int) -> Image.Image:
    """Skaliert ein Mob-Gesicht pixel-scharf und zentriert es in tile_size×tile_size."""
    w, h = img.size
    if w <= 0 or h <= 0:
        return Image.new('RGBA', (tile_size, tile_size), (0, 0, 0, 0))
    if w == h:
        return img.resize((tile_size, tile_size), Image.Resampling.NEAREST)

    scale = min(tile_size / w, tile_size / h)
    nw = max(1, int(round(w * scale)))
    nh = max(1, int(round(h * scale)))
    resized = img.resize((nw, nh), Image.Resampling.NEAREST)
    canvas = Image.new('RGBA', (tile_size, tile_size), (0, 0, 0, 0))
    ox = (tile_size - nw) // 2
    oy = (tile_size - nh) // 2
    canvas.paste(resized, (ox, oy), resized)
    return canvas


def render_mob_head(
    reader: JarAssetReader,
    spec: MobHeadSpec,
    tile_size: int = MOB_TILE_SIZE,
) -> Image.Image | None:
    base_img = _load_first_texture(reader, spec.textures)
    if base_img is None:
        return None

    crop_box = _scaled_box(base_img.size, spec.ref_size, spec.box)
    face = base_img.crop(crop_box).convert('RGBA')
    bw, bh = face.size

    # Manche Overlays (z. B. Villager-Nase) reichen leicht über die Grundbox hinaus.
    max_w = bw
    max_h = bh
    scaled_overlays: list[tuple[Image.Image, tuple[int, int, int, int]]] = []
    for overlay in spec.overlays:
        ov_src = _load_first_texture(reader, overlay.textures)
        if ov_src is None:
            continue
        ov_ref = overlay.ref_size or spec.ref_size
        ov_box = _scaled_box(ov_src.size, ov_ref, overlay.box)
        ov_crop = ov_src.crop(ov_box).convert('RGBA')
        if overlay.dest is None:
            if ov_crop.size != (bw, bh):
                ov_crop = ov_crop.resize((bw, bh), Image.Resampling.NEAREST)
            dest = (0, 0, bw, bh)
        else:
            sx = bw / max(1, spec.box[2] - spec.box[0])
            sy = bh / max(1, spec.box[3] - spec.box[1])
            dx0 = int(round(overlay.dest[0] * sx))
            dy0 = int(round(overlay.dest[1] * sy))
            dx1 = max(dx0 + 1, int(round(overlay.dest[2] * sx)))
            dy1 = max(dy0 + 1, int(round(overlay.dest[3] * sy)))
            ov_crop = ov_crop.resize(
                (dx1 - dx0, dy1 - dy0),
                Image.Resampling.NEAREST,
            )
            dest = (dx0, dy0, dx1, dy1)
            max_w = max(max_w, dx1)
            max_h = max(max_h, dy1)
        scaled_overlays.append((ov_crop, dest))

    composite = Image.new('RGBA', (max_w, max_h), (0, 0, 0, 0))
    composite.alpha_composite(face, (0, 0))
    for ov_img, dest in scaled_overlays:
        composite.alpha_composite(ov_img, (dest[0], dest[1]))

    return _fit_tile(composite, tile_size)


# ══════════════════════════════════════════════════════════════════════════
#  ATLAS PACKER
# ══════════════════════════════════════════════════════════════════════════


def pack_atlas(
    tiles_by_id: dict[str, Image.Image],
    *,
    name: str,
    tile_size: int,
    columns: int,
    output_dir: Path,
) -> dict[str, Any]:
    """Packt geordnete Kacheln in ein gehashtes PNG und liefert Manifest-Metadaten."""
    sorted_ids = sorted(tiles_by_id.keys())
    count = len(sorted_ids)
    actual_cols = min(columns, max(1, count))
    rows = max(1, math.ceil(count / actual_cols))

    atlas = Image.new(
        'RGBA',
        (actual_cols * tile_size, rows * tile_size),
        (0, 0, 0, 0),
    )
    index_map: dict[str, int] = {}
    for idx, entry_id in enumerate(sorted_ids):
        col = idx % actual_cols
        row = idx // actual_cols
        tile = tiles_by_id[entry_id]
        if tile.size != (tile_size, tile_size):
            tile = tile.resize((tile_size, tile_size), Image.Resampling.NEAREST)
        atlas.paste(tile, (col * tile_size, row * tile_size))
        index_map[entry_id] = idx

    buf = io.BytesIO()
    atlas.save(buf, format='PNG', optimize=True)
    raw = buf.getvalue()
    content_hash = hashlib.sha256(raw).hexdigest()[:8]
    filename = f'{name}.{content_hash}.png'
    (output_dir / filename).write_bytes(raw)

    return {
        'file': filename,
        'hash': content_hash,
        'bytes': len(raw),
        'tileSize': tile_size,
        'columns': actual_cols,
        'rows': rows,
        'count': count,
        'tiles': index_map,
    }


def collect_block_ids(reader: JarAssetReader) -> set[str]:
    ids: set[str] = set()
    bs_prefix = 'assets/minecraft/blockstates/'
    tex_prefix = 'assets/minecraft/textures/block/'
    for name in reader.names:
        if name.startswith(bs_prefix) and name.endswith('.json'):
            stem = name[len(bs_prefix):-5]
            if '/' not in stem:
                ids.add(stem)
        elif name.startswith(tex_prefix) and name.endswith('.png'):
            stem = name[len(tex_prefix):-4]
            if '/' not in stem:
                ids.add(stem)
    ids.update(BLOCK_TEXTURE_OVERRIDES.keys())
    return ids


def collect_item_ids(reader: JarAssetReader) -> set[str]:
    ids: set[str] = set()
    prefixes = (
        ('assets/minecraft/items/', '.json'),
        ('assets/minecraft/models/item/', '.json'),
        ('assets/minecraft/textures/item/', '.png'),
    )
    for name in reader.names:
        for prefix, suffix in prefixes:
            if name.startswith(prefix) and name.endswith(suffix):
                stem = name[len(prefix):-len(suffix)]
                if '/' not in stem:
                    ids.add(stem)
                break
    ids.update(ITEM_TEXTURE_OVERRIDES.keys())
    return ids


def build_assets_from_jar(
    jar_path: Path,
    output_dir: Path,
    *,
    minecraft_version: str,
) -> dict[str, Any]:
    """Extrahiert Blöcke, Items & Mob-Köpfe aus `jar_path` nach `output_dir`."""
    if output_dir.exists():
        shutil.rmtree(output_dir)
    output_dir.mkdir(parents=True, exist_ok=True)

    with zipfile.ZipFile(jar_path) as archive:
        reader = JarAssetReader(archive)

        # 1. Blöcke
        block_tiles: dict[str, Image.Image] = {}
        missing_blocks: list[str] = []
        for block_id in sorted(collect_block_ids(reader)):
            tex = resolve_block_texture(reader, block_id)
            if not tex:
                missing_blocks.append(block_id)
                continue
            tile = reader.load_tile_16(tex)
            if tile is not None:
                block_tiles[block_id] = tile
            else:
                missing_blocks.append(block_id)

        # 2. Items
        item_tiles: dict[str, Image.Image] = {}
        missing_items: list[str] = []
        for item_id in sorted(collect_item_ids(reader)):
            tex = resolve_item_texture(reader, item_id)
            if not tex:
                missing_items.append(item_id)
                continue
            tile = reader.load_tile_16(tex)
            if tile is not None:
                item_tiles[item_id] = tile
            else:
                missing_items.append(item_id)

        # 3. Mob-Köpfe
        mob_tiles: dict[str, Image.Image] = {}
        missing_mobs: list[str] = []
        for mob_id, spec in sorted(MOB_HEAD_SPECS.items()):
            head = render_mob_head(reader, spec, tile_size=MOB_TILE_SIZE)
            if head is not None:
                mob_tiles[mob_id] = head
            else:
                missing_mobs.append(mob_id)

    blocks_meta = pack_atlas(
        block_tiles,
        name='blocks',
        tile_size=BLOCK_TILE_SIZE,
        columns=BLOCK_COLUMNS,
        output_dir=output_dir,
    )
    items_meta = pack_atlas(
        item_tiles,
        name='items',
        tile_size=ITEM_TILE_SIZE,
        columns=ITEM_COLUMNS,
        output_dir=output_dir,
    )
    mobs_meta = pack_atlas(
        mob_tiles,
        name='mobs',
        tile_size=MOB_TILE_SIZE,
        columns=MOB_COLUMNS,
        output_dir=output_dir,
    )

    manifest = {
        'schema': 1,
        'minecraftVersion': minecraft_version,
        'generatedAt': datetime.now(timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ'),
        'atlases': {
            'blocks': {
                'file': blocks_meta['file'],
                'tileSize': blocks_meta['tileSize'],
                'columns': blocks_meta['columns'],
                'tiles': blocks_meta['tiles'],
            },
            'items': {
                'file': items_meta['file'],
                'tileSize': items_meta['tileSize'],
                'columns': items_meta['columns'],
                'tiles': items_meta['tiles'],
            },
            'mobs': {
                'file': mobs_meta['file'],
                'tileSize': mobs_meta['tileSize'],
                'columns': mobs_meta['columns'],
                'tiles': mobs_meta['tiles'],
            },
        },
    }

    manifest_path = output_dir / 'manifest.json'
    manifest_bytes = json.dumps(
        manifest,
        ensure_ascii=False,
        separators=(',', ':'),
    ).encode('utf-8')
    manifest_path.write_bytes(manifest_bytes)

    total_bytes = (
        blocks_meta['bytes']
        + items_meta['bytes']
        + mobs_meta['bytes']
        + len(manifest_bytes)
    )
    return {
        'manifest': manifest,
        'blocks': blocks_meta,
        'items': items_meta,
        'mobs': mobs_meta,
        'manifestBytes': len(manifest_bytes),
        'totalBytes': total_bytes,
        'missingBlocks': missing_blocks,
        'missingItems': missing_items,
        'missingMobs': missing_mobs,
    }


# ══════════════════════════════════════════════════════════════════════════
#  FTP-UPLOAD (GENUTZT VON STANDALONE-CLI & deploy.py)
# ══════════════════════════════════════════════════════════════════════════


def _ftp_ensure_dir(ftp: ftplib.FTP_TLS, remote_dir: str) -> None:
    parts = [p for p in remote_dir.strip('/').split('/') if p]
    current = ''
    for part in parts:
        current = f'{current}/{part}' if current else part
        try:
            ftp.mkd(current)
        except ftplib.error_perm:
            pass


def _ftp_list_files(ftp: ftplib.FTP_TLS, remote_dir: str) -> set[str]:
    lines: list[str] = []
    try:
        ftp.dir(remote_dir, lines.append)
    except ftplib.error_perm:
        return set()
    files: set[str] = set()
    for line in lines:
        parts = line.split(None, 8)
        if len(parts) < 9:
            continue
        name = parts[-1]
        if name in ('.', '..') or parts[0].startswith('d'):
            continue
        files.add(name)
    return files


def upload_assets_ftp(
    ftp: ftplib.FTP_TLS | None,
    build_dir: Path,
    *,
    remote_dir: str = REMOTE_SUBDIR,
    cleanup_stale: bool = True,
) -> list[str]:
    """Lädt die gehashten Sprite-Atlanten + manifest.json atomar via FTP hoch.

    Gehashte PNGs werden zuerst hochgeladen (bereits vorhandene Hashes werden
    übersprungen), anschließend wird `manifest.json` aktualisiert.
    """
    manifest_path = build_dir / 'manifest.json'
    if not manifest_path.is_file():
        raise RuntimeError(f'manifest.json nicht gefunden in {build_dir}')

    manifest = json.loads(manifest_path.read_text(encoding='utf-8'))
    atlas_files = [
        info['file']
        for info in (manifest.get('atlases') or {}).values()
        if isinstance(info, dict) and isinstance(info.get('file'), str)
    ]

    uploaded: list[str] = []
    if ftp is None:
        return atlas_files + ['manifest.json']

    _ftp_ensure_dir(ftp, remote_dir)
    existing = _ftp_list_files(ftp, remote_dir)

    # 1. Gehashte PNGs zuerst (unveränderte Hashes überspringen).
    for fname in atlas_files:
        local_file = build_dir / fname
        if not local_file.is_file():
            raise RuntimeError(f'Atlas-Datei fehlt: {local_file}')
        if fname in existing:
            print(f'    ↪  {remote_dir}/{fname} bereits vorhanden (übersprungen)')
            continue
        print(f'    📄  {remote_dir}/{fname} ({local_file.stat().st_size // 1024} KB)')
        with open(local_file, 'rb') as fh:
            ftp.storbinary(f'STOR {remote_dir}/{fname}', fh)
        uploaded.append(fname)

    # 2. manifest.json atomar zum Schluss.
    print(
        f'    📄  {remote_dir}/manifest.json '
        f'({manifest_path.stat().st_size // 1024} KB)'
    )
    with open(manifest_path, 'rb') as fh:
        ftp.storbinary(f'STOR {remote_dir}/manifest.json', fh)
    uploaded.append('manifest.json')

    # 3. Veraltete Atlas-PNGs aufräumen, die nicht mehr im manifest.json stehen.
    if cleanup_stale:
        active = set(atlas_files)
        for remote_name in sorted(existing):
            if remote_name in active:
                continue
            if not ATLAS_FILE_PATTERN.match(remote_name):
                continue
            try:
                ftp.delete(f'{remote_dir}/{remote_name}')
                print(f'    🗑  {remote_dir}/{remote_name} (veralteter Atlas)')
            except ftplib.error_perm:
                pass

    return uploaded


def _load_env_file() -> dict[str, str]:
    if not ENV_FILE.is_file():
        raise RuntimeError(f'.env nicht gefunden ({ENV_FILE}).')
    env: dict[str, str] = {}
    for line in ENV_FILE.read_text(encoding='utf-8').splitlines():
        line = line.strip()
        if not line or line.startswith('#') or '=' not in line:
            continue
        key, _, val = line.partition('=')
        env[key.strip()] = val.strip().strip('"\'')
    return env


def _connect_ftp(env: dict[str, str], target_env: str) -> ftplib.FTP_TLS:
    root_key = (
        'PREVIEW_FTP_PROJECT_ROOT_PATH'
        if target_env == 'preview'
        else 'FTP_PROJECT_ROOT_PATH'
    )
    remote_root = env.get(root_key, '').rstrip('/')
    ftp = ftplib.FTP_TLS()
    ftp.connect(env['FTP_HOST'], 21)
    ftp.auth()
    ftp.login(env['FTP_USER'], env['FTP_PASS'])
    ftp.prot_p()
    if remote_root:
        ftp.cwd(remote_root)
    return ftp


def _print_summary(report: dict[str, Any], output_dir: Path) -> None:
    b = report['blocks']
    i = report['items']
    m = report['mobs']
    print(
        f'  Blöcke: {b["count"]} Kacheln → {b["file"]} ({b["bytes"] / 1024:.1f} KB)'
    )
    print(
        f'  Items:  {i["count"]} Kacheln → {i["file"]} ({i["bytes"] / 1024:.1f} KB)'
    )
    print(
        f'  Mobs:   {m["count"]}/{len(MOB_HEAD_SPECS)} Köpfe → '
        f'{m["file"]} ({m["bytes"] / 1024:.1f} KB)'
    )
    print(
        f'  Gesamt: {report["totalBytes"] / 1024:.1f} KB '
        f'(inkl. manifest.json: {report["manifestBytes"] / 1024:.1f} KB) '
        f'in {output_dir}'
    )
    if report['missingMobs']:
        print(
            f'  ⚠ Fehlende Mob-Texturen ({len(report["missingMobs"])}): '
            f'{", ".join(report["missingMobs"][:12])}'
        )


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description='Extrahiert Minecraft-Icon-Atlanten (Blöcke, Items, Mob-Köpfe) aus der offiziellen client.jar.'
    )
    parser.add_argument(
        '--build',
        action='store_true',
        help='Sprite-Atlanten und manifest.json erzeugen',
    )
    parser.add_argument(
        '--upload',
        action='store_true',
        help='Erzeugte Atlanten per FTPS nach api/public/minecraft-assets/ hochladen',
    )
    parser.add_argument(
        '--env',
        choices=('release', 'preview'),
        default='release',
        help='FTP-Zielumgebung für --upload (Standard: release)',
    )
    parser.add_argument(
        '--version',
        help='Gezielte Minecraft-Java-Version statt latest.release',
    )
    parser.add_argument(
        '--jar',
        type=Path,
        help='Bereits lokal vorhandene client.jar verwenden (kein Download)',
    )
    parser.add_argument(
        '--output',
        type=Path,
        default=DEFAULT_OUTPUT_DIR,
        help=f'Ausgabeverzeichnis (Standard: {DEFAULT_OUTPUT_DIR})',
    )
    args = parser.parse_args(argv)
    if not args.build and not args.upload:
        args.build = True

    try:
        if args.build:
            if args.jar:
                jar_path = args.jar.resolve()
                if not jar_path.is_file():
                    raise RuntimeError(f'JAR nicht gefunden: {jar_path}')
                mc_version = args.version or jar_path.stem
                print(f'Verwende lokale JAR: {jar_path} (Version {mc_version})')
                report = build_assets_from_jar(
                    jar_path,
                    args.output,
                    minecraft_version=mc_version,
                )
            else:
                version_entry = resolve_version(args.version)
                mc_version = version_entry['id']
                print(
                    f'Minecraft Java {mc_version} '
                    f'({version_entry.get("releaseTime", "?")})'
                )
                with tempfile.TemporaryDirectory(prefix='mc-assets-') as tmp:
                    jar_path = Path(tmp) / 'client.jar'
                    print('  Lade Client-JAR von Mojang …')
                    download_client_jar(version_entry, jar_path)
                    report = build_assets_from_jar(
                        jar_path,
                        args.output,
                        minecraft_version=mc_version,
                    )
            _print_summary(report, args.output)

        if args.upload:
            env = _load_env_file()
            print(f'Lade Minecraft-Icon-Atlanten nach {args.env.upper()} hoch …')
            ftp = _connect_ftp(env, args.env)
            try:
                upload_assets_ftp(ftp, args.output)
            finally:
                ftp.quit()
            print('✔ Upload abgeschlossen.')
        return 0
    except Exception as exc:
        print(f'Fehler: {exc}', file=sys.stderr)
        return 2


if __name__ == '__main__':
    sys.exit(main())
