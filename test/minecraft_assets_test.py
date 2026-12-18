#!/usr/bin/env python3
"""Unit-Tests für tool/minecraft_assets.py mit synthetischer Mini-client.jar.

Ausführen: python3 test/minecraft_assets_test.py
"""

import io
import json
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / 'tool'))

import minecraft_assets as ma  # noqa: E402


def _png_bytes(size: tuple[int, int], color: tuple[int, int, int, int]) -> bytes:
    img = Image.new('RGBA', size, color)
    buf = io.BytesIO()
    img.save(buf, format='PNG')
    return buf.getvalue()


class MinecraftAssetsBuilderTest(unittest.TestCase):
    def _create_mini_jar(self, jar_path: Path) -> None:
        with zipfile.ZipFile(jar_path, 'w') as zf:
            # 1. Standard-Blocktextur + vererbtes Stairs-Modell über Blockstate
            zf.writestr(
                'assets/minecraft/textures/block/oak_planks.png',
                _png_bytes((16, 16), (160, 120, 70, 255)),
            )
            zf.writestr(
                'assets/minecraft/blockstates/oak_stairs.json',
                json.dumps({'variants': {'': {'model': 'minecraft:block/oak_stairs'}}}),
            )
            zf.writestr(
                'assets/minecraft/models/block/stairs.json',
                json.dumps({'textures': {'particle': '#side'}}),
            )
            zf.writestr(
                'assets/minecraft/models/block/oak_stairs.json',
                json.dumps({
                    'parent': 'minecraft:block/stairs',
                    'textures': {
                        'bottom': 'minecraft:block/oak_planks',
                        'top': 'minecraft:block/oak_planks',
                        'side': 'minecraft:block/oak_planks',
                    },
                }),
            )

            # 2. Animierte Textur (16×48 = 3 Frames) + Graustufen-Blätter
            zf.writestr(
                'assets/minecraft/textures/block/water_still.png',
                _png_bytes((16, 48), (200, 200, 200, 255)),
            )
            zf.writestr(
                'assets/minecraft/textures/block/oak_leaves.png',
                _png_bytes((16, 16), (255, 255, 255, 255)),
            )

            # 3. Item über neue 1.21.4+-Item-Definition (assets/minecraft/items/)
            zf.writestr(
                'assets/minecraft/textures/item/clock_00.png',
                _png_bytes((16, 16), (240, 200, 40, 255)),
            )
            zf.writestr(
                'assets/minecraft/textures/item/diamond_sword.png',
                _png_bytes((16, 16), (50, 220, 230, 255)),
            )
            zf.writestr(
                'assets/minecraft/items/diamond_sword.json',
                json.dumps({
                    'model': {
                        'type': 'minecraft:model',
                        'model': 'minecraft:item/diamond_sword',
                    }
                }),
            )
            zf.writestr(
                'assets/minecraft/models/item/diamond_sword.json',
                json.dumps({'textures': {'layer0': 'minecraft:item/diamond_sword'}}),
            )

            # 4. Mob-Texturen: Creeper (64×32) + Enderman + leuchtende Augen
            creeper = Image.new('RGBA', (64, 32), (0, 0, 0, 0))
            for y in range(8, 16):
                for x in range(8, 16):
                    creeper.putpixel((x, y), (40, 180, 40, 255))
            cbuf = io.BytesIO()
            creeper.save(cbuf, format='PNG')
            zf.writestr('assets/minecraft/textures/entity/creeper/creeper.png', cbuf.getvalue())

            enderman = Image.new('RGBA', (64, 32), (10, 10, 10, 255))
            ebuf = io.BytesIO()
            enderman.save(ebuf, format='PNG')
            zf.writestr('assets/minecraft/textures/entity/enderman/enderman.png', ebuf.getvalue())

            eyes = Image.new('RGBA', (64, 32), (0, 0, 0, 0))
            eyes.putpixel((9, 12), (220, 80, 255, 255))
            eybuf = io.BytesIO()
            eyes.save(eybuf, format='PNG')
            zf.writestr('assets/minecraft/textures/entity/enderman/enderman_eyes.png', eybuf.getvalue())

    def test_extracts_blocks_items_and_mob_heads_with_manifest(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            jar_path = tmp_path / 'client.jar'
            out_dir = tmp_path / 'out'
            self._create_mini_jar(jar_path)

            report = ma.build_assets_from_jar(
                jar_path,
                out_dir,
                minecraft_version='1.21.test',
            )

            manifest_path = out_dir / 'manifest.json'
            self.assertTrue(manifest_path.is_file())
            manifest = json.loads(manifest_path.read_text(encoding='utf-8'))
            self.assertEqual(manifest['schema'], 1)
            self.assertEqual(manifest['minecraftVersion'], '1.21.test')

            # Blöcke: oak_stairs über Blockstate+Model-Chain, water animiert, oak_leaves getönt
            blocks = manifest['atlases']['blocks']
            self.assertIn('oak_stairs', blocks['tiles'])
            self.assertIn('water', blocks['tiles'])
            self.assertIn('oak_leaves', blocks['tiles'])
            blocks_img = Image.open(out_dir / blocks['file']).convert('RGBA')
            leaves_idx = blocks['tiles']['oak_leaves']
            lx = (leaves_idx % blocks['columns']) * blocks['tileSize']
            ly = (leaves_idx // blocks['columns']) * blocks['tileSize']
            # Graustufen-Blätter müssen grün getönt sein (G > R und G > B).
            r, g, b, a = blocks_img.getpixel((lx + 4, ly + 4))
            self.assertEqual(a, 255)
            self.assertGreater(g, r)
            self.assertGreater(g, b)

            # Items: clock → clock_00, diamond_sword via items/*.json
            items = manifest['atlases']['items']
            self.assertIn('clock', items['tiles'])
            self.assertIn('diamond_sword', items['tiles'])

            # Mobs: Creeper & Enderman (mit Augen-Overlay!)
            mobs = manifest['atlases']['mobs']
            self.assertIn('creeper', mobs['tiles'])
            self.assertIn('enderman', mobs['tiles'])
            self.assertEqual(mobs['tileSize'], 32)
            mobs_img = Image.open(out_dir / mobs['file']).convert('RGBA')
            creeper_idx = mobs['tiles']['creeper']
            cx = (creeper_idx % mobs['columns']) * 32
            cy = (creeper_idx // mobs['columns']) * 32
            self.assertEqual(mobs_img.getpixel((cx + 8, cy + 8)), (40, 180, 40, 255))

            enderman_idx = mobs['tiles']['enderman']
            ex = (enderman_idx % mobs['columns']) * 32
            ey = (enderman_idx // mobs['columns']) * 32
            # Auge (9,12) relativ zu (8,8) ist (1,4) -> bei 4×-Skalierung (4..7, 16..19)
            self.assertEqual(mobs_img.getpixel((ex + 5, ey + 17)), (220, 80, 255, 255))
            self.assertGreater(report['totalBytes'], 0)


if __name__ == '__main__':
    unittest.main()
