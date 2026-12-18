#!/usr/bin/env python3
"""Prüft und aktualisiert die gebündelten Minecraft-Java-Advancement-Texte.

Die Daten stammen ausschließlich aus offiziellen Mojang-Quellen:
  * Version-Manifest (latest.release, Java Edition)
  * Client-JAR (en_us.json und Advancement-Definitionen)
  * Asset-Index (de_de.json)

Standardmäßig wird nur geprüft (--check). Mit --update werden
assets/games/minecraft_advancements_de.json und
assets/games/minecraft_advancements_en.json neu geschrieben.

Beispiele:
  python3 tool/minecraft_advancements.py
  python3 tool/minecraft_advancements.py --update
  python3 tool/minecraft_advancements.py --check --version 26.4
"""

import argparse
import hashlib
import json
import shutil
import sys
import tempfile
import urllib.request
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ASSETS_DIR = ROOT / 'assets' / 'games'
ASSET_FILES = {
    'de': ASSETS_DIR / 'minecraft_advancements_de.json',
    'en': ASSETS_DIR / 'minecraft_advancements_en.json',
}
MANIFEST_URL = 'https://piston-meta.mojang.com/mc/game/version_manifest_v2.json'
RESOURCE_URL = 'https://resources.download.minecraft.net'
USER_AGENT = 'SinclearBeyond-MinecraftAssets/1.0'
HTTP_TIMEOUT = 120


def _request(url):
    request = urllib.request.Request(url, headers={'User-Agent': USER_AGENT})
    return urllib.request.urlopen(request, timeout=HTTP_TIMEOUT)


def fetch_json(url):
    with _request(url) as response:
        return json.loads(response.read().decode('utf-8'))


def fetch_bytes(url):
    with _request(url) as response:
        return response.read()


def sha1_file(path):
    digest = hashlib.sha1()
    with open(path, 'rb') as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b''):
            digest.update(chunk)
    return digest.hexdigest()


def resolve_version(requested_version=None):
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


def download_client_jar(details, target_path):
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


def fetch_german_translations(details):
    asset_index_info = details.get('assetIndex') or {}
    index_url = asset_index_info.get('url')
    if not index_url:
        raise RuntimeError('Version-JSON enthält keinen Asset-Index.')

    raw_index = fetch_bytes(index_url)
    expected_index_sha1 = asset_index_info.get('sha1')
    if expected_index_sha1 and hashlib.sha1(raw_index).hexdigest() != expected_index_sha1:
        raise RuntimeError('Asset-Index-SHA1 stimmt nicht.')

    index = json.loads(raw_index.decode('utf-8'))
    entry = ((index.get('objects') or {}).get('minecraft/lang/de_de.json'))
    if not entry or not entry.get('hash'):
        raise RuntimeError('de_de.json fehlt im Asset-Index.')

    object_hash = entry['hash']
    url = f'{RESOURCE_URL}/{object_hash[:2]}/{object_hash}'
    raw_de = fetch_bytes(url)
    if hashlib.sha1(raw_de).hexdigest() != object_hash:
        raise RuntimeError('de_de.json-Hash stimmt nicht mit dem Asset-Index überein.')
    return json.loads(raw_de.decode('utf-8'))


def extract_from_client_jar(jar_path):
    with zipfile.ZipFile(jar_path) as archive:
        names = archive.namelist()
        en_us = json.loads(
            archive.read('assets/minecraft/lang/en_us.json').decode('utf-8')
        )

        keys = set()
        advancement_count = 0
        prefix = 'data/minecraft/advancement/'
        for name in names:
            if not (name.startswith(prefix) and name.endswith('.json')):
                continue
            if name.startswith(prefix + 'recipes/'):
                continue
            definition = json.loads(archive.read(name))
            display = definition.get('display')
            if not isinstance(display, dict):
                continue
            advancement_count += 1
            for field in ('title', 'description'):
                component = display.get(field)
                translate = None
                if isinstance(component, dict):
                    translate = component.get('translate')
                if not isinstance(translate, str) or not translate:
                    raise RuntimeError(
                        f'{name}: display.{field} hat keinen translate-Key.'
                    )
                keys.add(translate)

    return advancement_count, keys, en_us


def load_advancement_assets():
    maps = {}
    missing_files = []
    for language, path in ASSET_FILES.items():
        if not path.exists():
            missing_files.append(path)
            continue
        data = json.loads(path.read_text(encoding='utf-8'))
        if not isinstance(data, dict):
            raise RuntimeError(f'{path} enthält kein JSON-Objekt.')
        maps[language] = {
            str(key): str(value)
            for key, value in data.items()
            if isinstance(value, str)
        }
    return maps, missing_files


def write_asset(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    with open(path, 'w', encoding='utf-8') as handle:
        json.dump(data, handle, ensure_ascii=False, indent=1, sort_keys=True)
        handle.write('\n')


def describe_changes(existing, expected, label):
    missing = sorted(set(expected) - set(existing))
    extra = sorted(set(existing) - set(expected))
    changed = sorted(
        key
        for key in set(existing) & set(expected)
        if existing[key] != expected[key]
    )
    print(
        f'  {label}: {len(existing)} vorhanden, {len(expected)} erwartet '
        f'({len(missing)} fehlend, {len(changed)} geändert, {len(extra)} überzählig)'
    )
    for key in missing[:10]:
        print(f'    + {key} = {expected[key]!r}')
    if len(missing) > 10:
        print(f'    … und {len(missing) - 10} weitere fehlende Keys')
    for key in changed[:10]:
        print(f'    ~ {key}: {existing[key]!r} -> {expected[key]!r}')
    if len(changed) > 10:
        print(f'    … und {len(changed) - 10} weitere geänderte Keys')
    for key in extra[:10]:
        print(f'    - {key}')
    if len(extra) > 10:
        print(f'    … und {len(extra) - 10} weitere überzählige Keys')
    return bool(missing or extra or changed)


def build_expected(version, keys, en_us, de_de):
    expected = {}
    missing = []
    for key in sorted(keys):
        if key not in en_us:
            missing.append(f'en_us:{key}')
            continue
        if key not in de_de:
            missing.append(f'de_de:{key}')
            continue
        expected[key] = (de_de[key], en_us[key])

    if missing:
        raise RuntimeError(
            f'Folgende Advancement-Keys fehlen in der offiziellen Sprachdatei von '
            f'{version}: {", ".join(missing[:10])}'
        )
    de_map = {key: values[0] for key, values in expected.items()}
    en_map = {key: values[1] for key, values in expected.items()}
    return de_map, en_map


def main(argv=None):
    parser = argparse.ArgumentParser(
        description='Prüft/aktualisiert Minecraft-Java-Advancement-Texte aus offiziellen Mojang-Daten.'
    )
    parser.add_argument(
        '--update',
        action='store_true',
        help='Sprachdateien in assets/games/ schreiben',
    )
    parser.add_argument(
        '--check',
        action='store_true',
        help='Nur prüfen (Standard)',
    )
    parser.add_argument(
        '--version',
        help='Gezielte Minecraft-Java-Version statt latest.release',
    )
    parser.add_argument(
        '--jar',
        type=Path,
        help='Bereits lokal heruntergeladene client.jar wiederverwenden',
    )
    args = parser.parse_args(argv)
    if args.update and args.check:
        parser.error('--check und --update können nicht kombiniert werden.')

    try:
        version_entry = resolve_version(args.version)
        version = version_entry['id']
        print(f'Minecraft Java {version} ({version_entry.get("releaseTime", "?")})')

        details = fetch_json(version_entry['url'])
        de_de = fetch_german_translations(details)

        if args.jar:
            jar_path = args.jar.resolve()
            if not jar_path.is_file():
                raise RuntimeError(f'JAR nicht gefunden: {jar_path}')
            advancement_count, keys, en_us = extract_from_client_jar(jar_path)
        else:
            with tempfile.TemporaryDirectory(prefix='minecraft-advancements-') as tmp:
                jar_path = Path(tmp) / 'client.jar'
                print('  Lade Client-JAR von Mojang …')
                download_client_jar(details, jar_path)
                advancement_count, keys, en_us = extract_from_client_jar(jar_path)

        de_expected, en_expected = build_expected(version, keys, en_us, de_de)
        print(
            f'  {advancement_count} Advancements, {len(keys)} Translation-Keys '
            f'(DE: {len(de_expected)}, EN: {len(en_expected)})'
        )

        if args.update:
            changed = False
            for language, expected in (('de', de_expected), ('en', en_expected)):
                path = ASSET_FILES[language]
                existing = {}
                if path.exists():
                    existing = json.loads(path.read_text(encoding='utf-8'))
                changed = describe_changes(existing, expected, f'{language}.json') or changed
                write_asset(path, expected)
                print(f'  geschrieben: {path.relative_to(ROOT)}')
            if changed:
                print('  Assets wurden aktualisiert.')
            else:
                print('  Assets waren bereits aktuell.')
            return 0

        existing_maps, missing_files = load_advancement_assets()
        failed = False
        for path in missing_files:
            print(f'  Fehlende Asset-Datei: {path.relative_to(ROOT)}')
            failed = True
        for language, expected in (('de', de_expected), ('en', en_expected)):
            existing = existing_maps.get(language)
            if existing is None:
                continue
            failed = describe_changes(
                existing, expected, ASSET_FILES[language].name
            ) or failed

        if failed:
            print('  Prüfung fehlgeschlagen – bitte mit --update aktualisieren.')
            return 1
        print('  Assets sind aktuell.')
        return 0
    except Exception as exc:
        print(f'Fehler: {exc}', file=sys.stderr)
        return 2


if __name__ == '__main__':
    sys.exit(main())
