#!/usr/bin/env python3
"""
Sinclear Build & Deploy Tool

Automatisiert den gesamten Deployment-Prozess:
  1. Optional:  Minecraft-Advancements aus offiziellen Java-Daten aktualisieren
  2. Build  (flutter clean → pub get → build web (--wasm --web-content-hash) → build apk (arm64))
  3. Post-Process  (Inhalts-gehashte Web-Struktur + /canvaskit/{engineRevision}/)
  4. FTP-Upload  (Additiv: Engine + Hashes zuerst, index.html atomar zuletzt + APK)
  5. app_version.json aktualisieren
  6. Optional:  flutter run --debug starten

Content-gehashte Web-Verzeichnisstruktur:
  /
  ├── index.html                    (no-cache, inline Bootstrap, <base href="/">)
  ├── version.json                  (no-cache)
  ├── sw.js                         (no-cache, Web Push)
  ├── manifest.json                 (no-cache)
  ├── .htaccess                     (zweistufiges Caching + Brotli/Deflate)
  ├── main.dart.<hash>.wasm/.mjs/.js (1 Jahr immutable)
  ├── assets/**.<hash>.*            (1 Jahr immutable, unveraenderte Assets bleiben im Cache)
  └── canvaskit/{engineRevision}/   (1 Jahr immutable, versionsuebergreifend geteilt)

Usage:
  python deploy.py            # Vollautomatischer Durchlauf (fragt Ziel)
  python deploy.py --dry-run  # Nur Simulation, keine Änderungen

Umgebungsvariablen in .env (siehe .env.example):
  API_BASE_URL, PREVIEW_API_BASE_URL,
  FIREBASE_API_KEY, FIREBASE_APP_ID,
  FIREBASE_MESSAGING_SENDER_ID, FIREBASE_PROJECT_ID,
  FTP_HOST, FTP_USER, FTP_PASS,
  FTP_PROJECT_ROOT_PATH, PREVIEW_FTP_PROJECT_ROOT_PATH
"""

import ftplib
import io
import json
import os
import re
import shlex
import shutil
import subprocess
import sys
from datetime import datetime, timedelta, timezone
from pathlib import Path

# ── Pfade ──────────────────────────────────────────────────────────────────
ROOT = Path(__file__).resolve().parent
ENV_FILE = ROOT / '.env'
ENV_EXAMPLE = ROOT / '.env.example'

# Werden nur für den Android-Build als --dart-define übergeben; die Werte
# bleiben in der lokalen, gitignorierten .env.
FIREBASE_ENV_KEYS = (
    'FIREBASE_API_KEY',
    'FIREBASE_APP_ID',
    'FIREBASE_MESSAGING_SENDER_ID',
    'FIREBASE_PROJECT_ID',
)

# Das Google-Services-Gradle-Plugin übersetzt diese Datei in native
# Firebase-Ressourcen (values.xml, FirebaseInitProvider). Sie ist gitignored
# und wird vor dem APK-Build aus der `.env` neu erzeugt, damit native
# Konfiguration und Dart-FirebaseOptions niemals auseinanderlaufen — sonst
# wirft `Firebase.initializeApp` `[core/duplicate-app]` oder Firebase
# Installations authentifiziert sich mit einem veralteten API-Key.
GOOGLE_SERVICES = ROOT / 'android' / 'app' / 'google-services.json'
DEFAULT_PACKAGE_NAME = 'de.sinclear.beyond'
PUBSPEC = ROOT / 'pubspec.yaml'
BUILD_WEB = ROOT / 'build' / 'web'
BUILD_APK = ROOT / 'build' / 'app' / 'outputs' / 'flutter-apk' / 'app-release.apk'
DIST = ROOT / 'dist'
MINECRAFT_ADVANCEMENTS_SCRIPT = ROOT / 'tool' / 'minecraft_advancements.py'
MINECRAFT_ASSETS_SCRIPT = ROOT / 'tool' / 'minecraft_assets.py'
MINECRAFT_ASSETS_BUILD_DIR = ROOT / '.minecraft-assets'

# ── ANSI-Farben ────────────────────────────────────────────────────────────
R = '\033[0m'
B = '\033[1m'
G = '\033[92m'
Y = '\033[93m'
C = '\033[96m'
RE = '\033[91m'
GR = '\033[90m'
BL = '\033[94m'

DRY_RUN = '--dry-run' in sys.argv


# ══════════════════════════════════════════════════════════════════════════
#  HELFER
# ══════════════════════════════════════════════════════════════════════════

def print_header():
    print()
    print(f'  {BL}{"=" * 50}{R}')
    print(f'  {BL}   Sinclear Build & Deploy Tool   v3.0{R}')
    print(f'  {BL}   (Content-Hash & Wasm Web-Deployment){R}')
    print(f'  {BL}{"=" * 50}{R}')
    if DRY_RUN:
        print(f'  {Y}   ⚠  DRY RUN – keine Änderungen{R}')
        print(f'  {Y}   Nur Simulation der geplanten Aktionen{R}')
    print()


def step(msg):
    print(f'\n  {B}{msg}{R}')


def ok(msg=''):
    if DRY_RUN:
        print(f'  {GR}{msg or "✔"}{R}')
    else:
        print(f'  {G}{msg or "✔"}{R}')


def fail(msg):
    print(f'\n  {RE}✖  {msg}{R}')
    sys.exit(1)


def run_cmd(cmdline):
    print(f'  {GR}$ {cmdline}{R}')
    if DRY_RUN:
        return
    r = subprocess.run(cmdline, shell=True, cwd=ROOT)
    if r.returncode != 0:
        fail(f'Kommando fehlgeschlagen: {cmdline}')


# ══════════════════════════════════════════════════════════════════════════
#  KONFIGURATION
# ══════════════════════════════════════════════════════════════════════════

def load_env():
    """Liest .env und validiert alle Keys, die .env.example vorgibt."""
    if not ENV_FILE.exists():
        fail(f'.env nicht gefunden ({ENV_FILE}).\n'
             f'  Kopiere .env.example nach .env und trage deine Zugangsdaten ein.')

    expected = set()
    with open(ENV_EXAMPLE) as f:
        for line in f:
            line = line.strip()
            if line and not line.startswith('#') and '=' in line:
                expected.add(line.split('=', 1)[0].strip())

    env = {}
    with open(ENV_FILE) as f:
        for line in f:
            line = line.strip()
            if not line or line.startswith('#'):
                continue
            if '=' not in line:
                continue
            key, _, val = line.partition('=')
            env[key.strip()] = val.strip().strip('"\'')

    missing = expected - env.keys()
    if missing:
        fail(f'Fehlende Variablen in .env: {", ".join(sorted(missing))}')

    return env


def sync_google_services(env):
    """Schreibt `android/app/google-services.json` aus der `.env`.

    Die `.env` ist die einzige Quelle der FCM-Client-Konfiguration; die Datei
    ist gitignored und wird vor jedem APK-Build neu erzeugt. So nutzen das
    native SDK und der Dart-Code garantiert denselben (ggf. rotierten)
    API-Key. `--dart-define` bekommt danach exakt dieselben Werte.
    """
    values = {
        key: env.get(key, '').strip() for key in FIREBASE_ENV_KEYS
    }
    missing = [key for key, value in values.items() if not value]
    if missing:
        fail(
            'Fehlende Firebase-Werte in .env: '
            + ', '.join(sorted(missing))
        )

    # Paketname aus der bestehenden Datei übernehmen, damit ein abweichend
    # konfigurierter Client nicht stillschweigend überschrieben wird.
    package_name = DEFAULT_PACKAGE_NAME
    if GOOGLE_SERVICES.exists():
        try:
            existing = json.loads(
                GOOGLE_SERVICES.read_text(encoding='utf-8')
            )
            package_name = (
                existing['client'][0]['client_info']
                ['android_client_info']['package_name']
            )
        except (OSError, ValueError, KeyError, IndexError, TypeError):
            pass

    project_id = values['FIREBASE_PROJECT_ID']
    data = {
        'project_info': {
            'project_number': values['FIREBASE_MESSAGING_SENDER_ID'],
            'project_id': project_id,
            'storage_bucket': f'{project_id}.firebasestorage.app',
        },
        'client': [
            {
                'client_info': {
                    'mobilesdk_app_id': values['FIREBASE_APP_ID'],
                    'android_client_info': {'package_name': package_name},
                },
                'oauth_client': [],
                'api_key': [{'current_key': values['FIREBASE_API_KEY']}],
                'services': {
                    'appinvite_service': {'other_platform_oauth_client': []},
                },
                'configuration_version': '1',
            }
        ],
    }

    if DRY_RUN:
        print(
            f'    {GR}→ {GOOGLE_SERVICES.relative_to(ROOT)} '
            f'aus .env erzeugen{R}'
        )
        return

    GOOGLE_SERVICES.parent.mkdir(parents=True, exist_ok=True)
    GOOGLE_SERVICES.write_text(
        json.dumps(data, indent=2, ensure_ascii=False) + '\n',
        encoding='utf-8',
    )
    print(f'    {G}✔  Firebase-Konfiguration aus .env geschrieben{R}')


def prompt_environment():
    """Fragt, ob ein RELEASE- oder PREVIEW-Deploy durchgeführt wird."""
    print(f'  {B}Deploy-Ziel:{R}')
    print(f'    {B}[1]{R} RELEASE  – Produktiv-Instanz')
    print(f'    {B}[2]{R} PREVIEW  – Preview-Instanz (experimentell)')
    while True:
        try:
            answer = input(f'  Auswahl [{B}1{R}/2]: ').strip().lower()
        except (EOFError, KeyboardInterrupt):
            print()
            sys.exit(130)
        if answer in ('', '1', 'r', 'release'):
            return 'release'
        if answer in ('2', 'p', 'preview'):
            return 'preview'
        print(f'  {Y}⚠  Bitte 1 (RELEASE) oder 2 (PREVIEW) eingeben.{R}')


def prompt_update_minecraft_assets():
    """Fragt, ob Minecraft-Advancements und Icon-Atlanten aus client.jar
    aktualisiert werden sollen.
    """
    print(f'  {B}Minecraft-Assets (Advancements & Icon-Atlanten) vor dem Build aktualisieren?{R}')
    print(
        f'    {GR}Lädt einmalig die offizielle Java client.jar von Mojang (~42 MB), '
        f'aktualisiert die gebündelten Advancement-Texte und erzeugt die '
        f'Sprite-Atlanten (Blöcke, Items & Mob-Köpfe) für api/public/minecraft-assets/.{R}'
    )
    while True:
        try:
            answer = input(
                f'  {B}Minecraft-Assets aktualisieren?{R} '
                f'[{B}j{R}/N]: '
            ).strip().lower()
        except (EOFError, KeyboardInterrupt):
            print()
            sys.exit(130)
        if answer in ('', 'n', 'nein', 'no'):
            return False
        if answer in ('j', 'ja', 'y', 'yes'):
            return True
        print(f'  {Y}⚠  Bitte j oder N eingeben.{R}')


def update_minecraft_assets():
    """Aktualisiert Advancement-Sprachdateien und erzeugt die Icon-Atlanten
    aus einem einzigen Mojang client.jar-Download.
    """
    if not MINECRAFT_ADVANCEMENTS_SCRIPT.is_file():
        fail(f'Minecraft-Update-Skript nicht gefunden: {MINECRAFT_ADVANCEMENTS_SCRIPT}')
    if not MINECRAFT_ASSETS_SCRIPT.is_file():
        fail(f'Minecraft-Assets-Skript nicht gefunden: {MINECRAFT_ASSETS_SCRIPT}')

    if DRY_RUN:
        print(f'    {GR}→ Lade Mojang client.jar (einmalig) und aktualisiere Advancements + Icon-Atlanten{R}')
        return True

    import importlib.util
    import tempfile

    spec = importlib.util.spec_from_file_location('minecraft_assets', MINECRAFT_ASSETS_SCRIPT)
    if spec is None or spec.loader is None:
        fail(f'Konnte {MINECRAFT_ASSETS_SCRIPT} nicht laden.')
    mc_assets = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mc_assets)

    version_entry = mc_assets.resolve_version()
    mc_version = version_entry['id']
    print(f'    Minecraft Java {mc_version} ({version_entry.get("releaseTime", "?")})')

    with tempfile.TemporaryDirectory(prefix='sinclear-mc-jar-') as tmp:
        jar_path = Path(tmp) / 'client.jar'
        print(f'    {GR}Lade Client-JAR von Mojang …{R}')
        mc_assets.download_client_jar(version_entry, jar_path)

        # 1. Advancements (DE/EN) mit bereits geladener JAR aktualisieren.
        cmd_adv = (
            f'{shlex.quote(sys.executable)} '
            f'{shlex.quote(str(MINECRAFT_ADVANCEMENTS_SCRIPT))} '
            f'--update --version {shlex.quote(mc_version)} '
            f'--jar {shlex.quote(str(jar_path))}'
        )
        run_cmd(cmd_adv)

        # 2. Sprite-Atlanten (Blöcke, Items, Mob-Köpfe) erzeugen.
        cmd_icons = (
            f'{shlex.quote(sys.executable)} '
            f'{shlex.quote(str(MINECRAFT_ASSETS_SCRIPT))} '
            f'--build --version {shlex.quote(mc_version)} '
            f'--jar {shlex.quote(str(jar_path))} '
            f'--output {shlex.quote(str(MINECRAFT_ASSETS_BUILD_DIR))}'
        )
        run_cmd(cmd_icons)

    return True


def upload_minecraft_assets_ftp(ftp):
    """Lädt zuvor gebaute Minecraft-Icon-Atlanten nach api/public/minecraft-assets/ hoch."""
    if not (MINECRAFT_ASSETS_BUILD_DIR / 'manifest.json').is_file():
        return
    import importlib.util

    spec = importlib.util.spec_from_file_location('minecraft_assets', MINECRAFT_ASSETS_SCRIPT)
    if spec is None or spec.loader is None:
        fail(f'Konnte {MINECRAFT_ASSETS_SCRIPT} nicht laden.')
    mc_assets = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mc_assets)
    mc_assets.upload_assets_ftp(ftp, MINECRAFT_ASSETS_BUILD_DIR)


def parse_version():
    """Extrahiert Version aus pubspec.yaml und den versionCode.

    Version "0.5.8+5801" → ver="0.5.8", vc=5801
    """
    if not PUBSPEC.exists():
        fail(f'pubspec.yaml nicht gefunden ({PUBSPEC})')

    with open(PUBSPEC) as f:
        for line in f:
            m = re.match(r'^version:\s*(\S+)', line)
            if m:
                full_version = m.group(1)
                # Versuche versionCode aus dem Teil nach dem '+' zu lesen
                if '+' in full_version:
                    ver, build = full_version.split('+', 1)
                    try:
                        vc = int(build)
                        return ver, vc
                    except ValueError:
                        pass

                # Fallback: Berechne versionCode aus der Version (z.B. 0.5.8 -> 58)
                raw = re.split(r'[+-]', full_version)[0]
                parts = raw.split('.')
                if len(parts) >= 3:
                    major, minor, patch = parts[:3]
                    ver = f'{major}.{minor}.{patch}'
                    vc = int(f'{major}{minor}{patch}')
                    return ver, vc

    fail('Keine Version in pubspec.yaml (z. B. "version: 0.5.8+5801")')


# ══════════════════════════════════════════════════════════════════════════
#  CHANGELOG
# ══════════════════════════════════════════════════════════════════════════

def prompt_changelog(old_data):
    """Zeigt ggf. die alte Version und fragt den neuen Changelog ab."""
    if old_data:
        print(f'  {GR}Aktuelle Version auf dem Server:{R}')
        print(f'    Version:      {old_data.get("version", "?")}')
        print(f'    VersionCode:  {old_data.get("versionCode", "?")}')
        if old_data.get('changelog'):
            print(f'    Changelog:')
            for e in old_data['changelog']:
                print(f'      • {e}')
        print()

    print(f'  {B}Changelog für das neue Update (leere Zeile = fertig):{R}')
    lines = []
    n = 1
    while True:
        try:
            line = input(f'  {n}. ')
        except (EOFError, KeyboardInterrupt):
            print()
            break
        if not line.strip():
            break
        lines.append(line.strip())
        n += 1

    if not lines:
        print(f'  {Y}⚠  Keine Changelog-Einträge eingegeben.{R}')
    else:
        s = '' if len(lines) == 1 else 'e'
        print(f'  {GR}→ {len(lines)} Eintrag{s} erfasst{R}')

    return lines


MAX_CHANGELOG_HISTORY = 50


def merge_changelog_history(
    history_data,
    version,
    version_code,
    changelog,
    old_version_data=None,
    released_at=None,
    max_entries=MAX_CHANGELOG_HISTORY,
):
    """Führt den neuen Release-Eintrag in `changelog_history.json` ein.

    - Akzeptiert `{"entries": [...]}` oder eine rohe Liste (bzw. `None`).
    - Übernimmt beim allerersten Umstieg optional `old_version_data` als Start.
    - Ersetzt bestehende Einträge mit gleichem `versionCode` (idempotent).
    - Sortiert absteigend nach `versionCode` und begrenzt auf `max_entries`.
    """
    existing = []
    if isinstance(history_data, dict) and isinstance(history_data.get('entries'), list):
        existing = list(history_data['entries'])
    elif isinstance(history_data, list):
        existing = list(history_data)
    elif isinstance(old_version_data, dict):
        old_lines = [
            line.strip()
            for line in (old_version_data.get('changelog') or [])
            if isinstance(line, str) and line.strip()
        ]
        old_ver = old_version_data.get('version')
        old_code = old_version_data.get('versionCode')
        if old_lines and isinstance(old_ver, str) and isinstance(old_code, int):
            existing.append({
                'version': old_ver.strip(),
                'versionCode': old_code,
                'releasedAt': None,
                'changelog': old_lines,
            })

    by_code = {}
    for item in existing:
        if not isinstance(item, dict):
            continue
        ver = item.get('version')
        code = item.get('versionCode')
        lines = [
            line.strip()
            for line in (item.get('changelog') or [])
            if isinstance(line, str) and line.strip()
        ]
        if not isinstance(ver, str) or not ver.strip() or not isinstance(code, int) or not lines:
            continue
        by_code[code] = {
            'version': ver.strip(),
            'versionCode': code,
            'releasedAt': item.get('releasedAt'),
            'changelog': lines,
        }

    new_lines = [
        line.strip()
        for line in (changelog or [])
        if isinstance(line, str) and line.strip()
    ]
    if new_lines:
        timestamp = released_at or (
            datetime.now(timezone.utc)
            .replace(microsecond=0)
            .isoformat()
            .replace('+00:00', 'Z')
        )
        by_code[int(version_code)] = {
            'version': str(version).strip(),
            'versionCode': int(version_code),
            'releasedAt': timestamp,
            'changelog': new_lines,
        }

    entries = sorted(
        by_code.values(),
        key=lambda e: e['versionCode'],
        reverse=True,
    )[:max_entries]

    return {'entries': entries}


# ══════════════════════════════════════════════════════════════════════════
#  FTP-HELFER
# ══════════════════════════════════════════════════════════════════════════

def ftp_connect(env, remote_root):
    """Verbindet per FTPS (TLS) zum Server und wechselt ins Projektverzeichnis."""
    if DRY_RUN:
        return None
    ftp = ftplib.FTP_TLS()
    ftp.connect(env['FTP_HOST'], 21)
    ftp.auth()
    ftp.login(env['FTP_USER'], env['FTP_PASS'])
    ftp.prot_p()
    root = remote_root.rstrip('/')
    if root:
        try:
            ftp.cwd(root)
        except ftplib.error_perm as e:
            fail(f'FTP: Kann nicht nach {root} wechseln ({e})')
    return ftp


def ftp_fetch_json(ftp, path):
    """Liest eine JSON-Datei via FTP."""
    if ftp is None:
        return None
    try:
        buf = io.BytesIO()
        ftp.retrbinary(f'RETR {path}', buf.write)
        buf.seek(0)
        return json.loads(buf.read())
    except Exception:
        return None


def ftp_list(ftp, path):
    """Löst ein FTP-LIST aus und liefert (dirs, files)."""
    items: list[str] = []
    ftp.dir(path, items.append)
    dirs, files = [], []
    for line in items:
        parts = line.split(None, 8)
        if len(parts) < 9:
            continue
        name = parts[-1]
        if name in ('.', '..'):
            continue
        (dirs if parts[0].startswith('d') else files).append(name)
    return dirs, files


CONTENT_HASH_PATTERN = re.compile(r'\.[0-9a-f]{8}(?:\.[A-Za-z0-9_]+)*$')
ENGINE_REV_DIR_PATTERN = re.compile(r'^[0-9a-f]{7,64}$')
ATOMIC_SWITCH_FILES = (
    '.htaccess',
    'sw.js',
    'manifest.json',
    'version.json',
    'index.html',
)


def ftp_clean_versioned_dirs(
    ftp,
    keep_recent=0,
    min_age_days=30,
    skip=frozenset({'api', 'downloads', 'assets', 'canvaskit', 'pwa-icons'}),
):
    """Löscht veraltete, nicht mehr referenzierte Legacy-Versionsordner (0.x.y/)."""
    if ftp is None:
        return

    dirs, _ = ftp_list(ftp, '.')
    version_pattern = re.compile(r'^(\d+)\.(\d+)\.(\d+)$')
    root_references = _ftp_collect_root_version_references(ftp)
    cutoff = datetime.now(timezone.utc) - timedelta(days=min_age_days)
    versions = []

    for d in dirs:
        if d in skip:
            continue
        m = version_pattern.match(d)
        if m:
            parts = (int(m.group(1)), int(m.group(2)), int(m.group(3)))
            modified_at = _ftp_entry_modified_at(ftp, '.', d)
            versions.append((parts, d, modified_at))

    # Sortiere absteigend (neueste zuerst).
    versions.sort(key=lambda x: x[0], reverse=True)

    for index, (_, name, modified_at) in enumerate(versions):
        if index < keep_recent:
            continue
        if name in root_references:
            print(f'    ↪  {name}/ behalten (noch in Root-Dateien referenziert)')
            continue
        if modified_at is None:
            print(f'    ↪  {name}/ behalten (Alter konnte nicht geprüft werden)')
            continue
        if modified_at > cutoff:
            print(f'    ↪  {name}/ behalten (jünger als {min_age_days} Tage)')
            continue

        print(f'    🗑  {name}/ (Legacy-Version älter als {min_age_days} Tage)')
        _ftp_rmtree(ftp, name)
        try:
            ftp.delete(f'{name}/.htaccess')
        except ftplib.error_perm:
            pass
        try:
            ftp.rmd(name)
        except ftplib.error_perm:
            pass


def _ftp_list_modified_map(ftp, parent_dir='.'):
    """Liefert {name: datetime_utc} via FTP MLSD für ein Verzeichnis."""
    result = {}
    try:
        for name, facts in ftp.mlsd(parent_dir, facts=['modify']):
            if name in ('.', '..'):
                continue
            mod = facts.get('modify')
            if mod:
                try:
                    result[name] = datetime.strptime(
                        mod, '%Y%m%d%H%M%S'
                    ).replace(tzinfo=timezone.utc)
                except ValueError:
                    pass
    except (AttributeError, ftplib.error_perm, OSError):
        pass
    return result


def _ftp_entry_modified_at(ftp, parent_dir, entry_name):
    """Liefert das Änderungsdatum eines FTP-Eintrags als UTC-Zeit."""
    return _ftp_list_modified_map(ftp, parent_dir).get(entry_name)


def _collect_local_rel_files(base_dir):
    """Liefert die Menge aller relativen Dateipfade (POSIX) unter base_dir."""
    if not base_dir.is_dir():
        return set()
    return {
        p.relative_to(base_dir).as_posix()
        for p in base_dir.rglob('*')
        if p.is_file()
    }


def ftp_clean_stale_hashed_files(
    ftp,
    active_rel_files,
    active_engine_revision,
    min_age_days=30,
):
    """Entfernt nicht mehr aktive Content-Hash-Dateien und alte Engine-Ordner,
    sobald sie älter als `min_age_days` Tage sind (Schutz für offene Tabs).
    """
    if ftp is None:
        return

    cutoff = datetime.now(timezone.utc) - timedelta(days=min_age_days)

    def _clean_hashed_in_dir(remote_dir):
        try:
            dirs, files = ftp_list(ftp, remote_dir)
        except ftplib.error_perm:
            return
        mod_map = _ftp_list_modified_map(ftp, remote_dir)
        for fname in files:
            if not CONTENT_HASH_PATTERN.search(fname):
                continue
            rel = fname if remote_dir in ('', '.') else f'{remote_dir}/{fname}'
            if rel in active_rel_files:
                continue
            modified_at = mod_map.get(fname)
            if modified_at is None or modified_at > cutoff:
                continue
            try:
                ftp.delete(rel)
                print(f'    🗑  {rel} (alter Hash > {min_age_days} Tage)')
            except ftplib.error_perm:
                pass

        if remote_dir not in ('', '.'):
            for sub in dirs:
                _clean_hashed_in_dir(f'{remote_dir}/{sub}')

    _clean_hashed_in_dir('.')
    _clean_hashed_in_dir('assets')

    # Alte /canvaskit/<engineRevision>/-Verzeichnisse bereinigen.
    try:
        ck_dirs, _ = ftp_list(ftp, 'canvaskit')
    except ftplib.error_perm:
        ck_dirs = []
    ck_mod_map = _ftp_list_modified_map(ftp, 'canvaskit')
    for rev_dir in ck_dirs:
        if rev_dir == active_engine_revision:
            continue
        if not ENGINE_REV_DIR_PATTERN.match(rev_dir):
            continue
        modified_at = ck_mod_map.get(rev_dir)
        if modified_at is None or modified_at > cutoff:
            continue
        print(f'    🗑  canvaskit/{rev_dir}/ (alte Engine > {min_age_days} Tage)')
        _ftp_rmtree(ftp, f'canvaskit/{rev_dir}')
        try:
            ftp.rmd(f'canvaskit/{rev_dir}')
        except ftplib.error_perm:
            pass


def _ftp_collect_root_version_references(ftp):
    """Findet Versionsordner, die noch in Root- oder Manifest-Dateien stehen."""
    _, files = ftp_list(ftp, '.')
    checked_suffixes = ('.html', '.js', '.json', '.webmanifest', '.txt')
    references = set()
    version_pattern = re.compile(r'(?<![\d.])(\d+\.\d+\.\d+)(?:/|["\'])')

    for filename in files:
        if filename.startswith('.') and filename != '.htaccess':
            continue
        if CONTENT_HASH_PATTERN.search(filename):
            continue
        if filename != '.htaccess' and not filename.endswith(checked_suffixes):
            continue

        try:
            buf = io.BytesIO()
            ftp.retrbinary(f'RETR {filename}', buf.write)
        except (ftplib.error_perm, OSError):
            continue

        content = buf.getvalue()[:1024 * 1024].decode('utf-8', errors='ignore')
        references.update(
            match.group(1) for match in version_pattern.finditer(content)
        )

    return references


def _ftp_rmtree(ftp, path):
    """Löscht ein Verzeichnis rekursiv via FTP."""
    dirs, files = ftp_list(ftp, path)

    for f in files:
        try:
            ftp.delete(f'{path}/{f}')
        except ftplib.error_perm:
            pass

    for d in dirs:
        _ftp_rmtree(ftp, f'{path}/{d}')
        try:
            ftp.rmd(f'{path}/{d}')
        except ftplib.error_perm:
            pass


def ftp_clean_root_files(ftp):
    """Löscht Dateien im Root (außer api/, downloads/, versionierten Verzeichnissen)."""
    if ftp is None:
        return

    _, files = ftp_list(ftp, '.')
    for f in files:
        if f in ('api', 'downloads'):
            continue
        try:
            ftp.delete(f)
            print(f'    🗑  {f}')
        except ftplib.error_perm as e:
            print(f'    {Y}⚠  {f} konnte nicht gelöscht werden: {e}{R}')


def ftp_upload_dir(ftp, local, remote, skip_existing_hashed=False):
    """Lädt ein lokales Verzeichnis rekursiv auf den FTP-Server hoch.

    Bei `skip_existing_hashed=True` werden Content-Hash-Dateien übersprungen,
    die mit identischem Hash-Dateinamen bereits auf dem Server liegen.
    """
    if ftp is None:
        return

    existing_files = set()
    if skip_existing_hashed:
        try:
            _, files = ftp_list(ftp, remote or '.')
            existing_files = set(files)
        except ftplib.error_perm:
            existing_files = set()

    for entry in sorted(os.scandir(local), key=lambda e: e.name):
        rpath = f'{remote}/{entry.name}' if remote and remote != '.' else entry.name

        if entry.is_dir():
            try:
                ftp.mkd(rpath)
                print(f'    📁  {rpath}/')
            except ftplib.error_perm:
                pass
            ftp_upload_dir(
                ftp,
                entry.path,
                rpath,
                skip_existing_hashed=skip_existing_hashed,
            )
        else:
            if (
                skip_existing_hashed
                and entry.name in existing_files
                and CONTENT_HASH_PATTERN.search(entry.name)
            ):
                continue
            print(f'    📄  {rpath}')
            with open(entry.path, 'rb') as fh:
                ftp.storbinary(f'STOR {rpath}', fh)


def extract_engine_revision(build_web_dir=None):
    """Liest die Flutter `engineRevision` aus `index.html` oder `flutter_bootstrap.js`."""
    web_dir = build_web_dir or BUILD_WEB
    for candidate in (web_dir / 'index.html', web_dir / 'flutter_bootstrap.js'):
        if not candidate.is_file():
            continue
        text = candidate.read_text(encoding='utf-8', errors='ignore')
        match = re.search(r'"engineRevision"\s*:\s*"([0-9a-f]{7,64})"', text)
        if match:
            return match.group(1)
    return None


def collect_required_web_files(engine_revision, dist_dir=None):
    """Liefert Dateien, die VOR dem atomaren index.html-Switch auf dem Server
    existieren müssen (gehashte Einstiegspunkte + aktive Engine).
    """
    target_dist = dist_dir or DIST
    required = []
    if engine_revision:
        required.append(f'canvaskit/{engine_revision}/canvaskit.js')

    if target_dist.is_dir():
        entrypoints = sorted(
            path.relative_to(target_dist).as_posix()
            for path in target_dist.iterdir()
            if path.is_file()
            and path.name.startswith('main.dart.')
            and path.suffix in ('.js', '.wasm', '.mjs')
        )
        required.extend(entrypoints)

    return required


def ftp_file_exists(ftp, path):
    """Prüft, ob eine Remote-Datei per FTP abrufbar ist."""
    if ftp is None:
        return True
    try:
        ftp.size(path)
        return True
    except (ftplib.error_perm, ftplib.error_reply, OSError):
        try:
            ftp.retrbinary(f'RETR {path}', lambda _: None, blocksize=1)
            return True
        except (ftplib.error_perm, ftplib.error_reply, OSError):
            return False


def ftp_verify_files(ftp, paths):
    """Bricht ab, wenn eine erwartete Remote-Datei fehlt."""
    missing = [path for path in paths if not ftp_file_exists(ftp, path)]
    if missing:
        fail('FTP-Upload unvollständig. Fehlende Dateien:\n' +
             '\n'.join(f'  - {path}' for path in missing))
    print(f'    {G}✔  {len(paths)} Dateien auf dem Server verifiziert{R}')


def ftp_upload_file(ftp, local_path, remote_path, label=''):
    """Lädt eine einzelne Datei hoch."""
    if ftp is None:
        return
    print(f'    📄  {label or remote_path}')
    with open(local_path, 'rb') as fh:
        ftp.storbinary(f'STOR {remote_path}', fh)


def ftp_write_json(ftp, path, data):
    """Schreibt ein Python-Dict als JSON-Datei auf den FTP-Server."""
    raw = json.dumps(data, indent=4, ensure_ascii=False).encode('utf-8')
    print(f'    📄  {path}  ({len(raw)} Bytes)')
    if ftp is not None:
        ftp.storbinary(f'STOR {path}', io.BytesIO(raw))


def ftp_mkdir(ftp, path):
    """Erstellt ein FTP-Verzeichnis (ignoriert Fehler, wenn es existiert)."""
    if ftp is None:
        return
    try:
        ftp.mkd(path)
    except ftplib.error_perm:
        pass


# ══════════════════════════════════════════════════════════════════════════
#  POST-PROCESSING (Python-Integration)
# ══════════════════════════════════════════════════════════════════════════

def post_process_web(version, version_code):
    """Erstellt die Content-gehashte Dist-Struktur aus build/web/ und liefert
    die erkannte `engineRevision` zurück.
    """
    if DRY_RUN:
        return 'dry-run-engine-revision'

    if not BUILD_WEB.is_dir():
        fail(f'Build-Verzeichnis nicht gefunden: {BUILD_WEB}\n'
             f'  Der Web-Build war vermutlich nicht erfolgreich.')
    if not (BUILD_WEB / 'version.json').exists():
        fail('build/web/version.json nicht gefunden.')
    source_index_html = BUILD_WEB / 'index.html'
    if not source_index_html.exists():
        fail(f'build/web/index.html nicht gefunden: {source_index_html}')

    engine_revision = extract_engine_revision(BUILD_WEB)
    if not engine_revision:
        fail('Konnte engineRevision nicht aus build/web/index.html lesen.')

    if DIST.exists():
        shutil.rmtree(DIST)
    DIST.mkdir(parents=True, exist_ok=True)

    # 1. Alle Build-Dateien (außer canvaskit/, Debug-Symbolen und dem
    #    abgekündigten Flutter-SW/externen Bootstrap) flach nach dist/ kopieren.
    ignored_root_names = {
        'canvaskit',
        'flutter_service_worker.js',
        'flutter_bootstrap.js',
        'flutter.js',
        'flutter.js.map',
        'precache_manifest.json',
    }
    for item in BUILD_WEB.iterdir():
        if item.name in ignored_root_names or item.name.endswith('.symbols'):
            continue
        target = DIST / item.name
        if item.is_dir():
            shutil.copytree(
                item,
                target,
                ignore=shutil.ignore_patterns('*.symbols'),
            )
        else:
            shutil.copy2(item, target)

    # 2. CanvasKit / Skwasm versionsübergreifend unter canvaskit/{engineRevision}/
    #    ablegen (ohne *.symbols Debug-Dateien, spart ~6,4 MB).
    source_canvaskit = BUILD_WEB / 'canvaskit'
    if not source_canvaskit.is_dir():
        fail(f'build/web/canvaskit nicht gefunden: {source_canvaskit}')
    target_canvaskit = DIST / 'canvaskit' / engine_revision
    shutil.copytree(
        source_canvaskit,
        target_canvaskit,
        ignore=shutil.ignore_patterns('*.symbols'),
    )
    htaccess_immutable = ROOT / 'web' / '.htaccess.versioned'
    if htaccess_immutable.exists():
        shutil.copy2(htaccess_immutable, DIST / 'canvaskit' / '.htaccess')

    # 3. Root-.htaccess kopieren.
    htaccess_root = ROOT / 'web' / '.htaccess'
    if htaccess_root.exists():
        shutil.copy2(htaccess_root, DIST / '.htaccess')

    # 4. index.html finalisieren:
    #    - Prüfen, dass {{flutter_bootstrap_js}} inline aufgelöst wurde
    #    - <base href="/"> sicherstellen
    #    - Self-Hosted-Engine unter /canvaskit/{engineRevision}/ aktivieren
    #    - /sw.js mit Versions-Query für sofortige Web-Push-SW-Updates versehen
    index_html = DIST / 'index.html'
    index_content = index_html.read_text(encoding='utf-8')
    if '{{flutter_bootstrap_js}}' in index_content:
        fail('{{flutter_bootstrap_js}} wurde beim Web-Build nicht ersetzt.')

    base_href_pattern = re.compile(
        r'<base href="(?:\$FLUTTER_BASE_HREF|/(?:[^"]*/)?)">'
    )
    updated_content, replacements = base_href_pattern.subn(
        '<base href="/">',
        index_content,
        count=1,
    )
    if replacements == 0:
        fail('Kein unterstützter <base href= in build/web/index.html gefunden.')

    updated_content, meta_repl = re.subn(
        r'<meta\s+name="beyond-self-hosted-engine"\s+content="false"\s*/?>',
        '<meta name="beyond-self-hosted-engine" content="true">',
        updated_content,
        count=1,
    )
    if meta_repl == 0:
        fail('Meta-Tag beyond-self-hosted-engine fehlt in web/index.html.')

    sw_pattern = re.compile(
        r"navigator\.serviceWorker\.register\(['\"][^'\"]+['\"]\)"
    )
    full_ver = f'{version}+{version_code}'
    updated_content = sw_pattern.sub(
        f"navigator.serviceWorker.register('/sw.js?v={full_ver}')",
        updated_content,
    )
    index_html.write_text(updated_content, encoding='utf-8')
    return engine_revision


# ══════════════════════════════════════════════════════════════════════════
#  MAIN
# ══════════════════════════════════════════════════════════════════════════

def main():
    print_header()

    # ── 1. Konfiguration lesen ─────────────────────────────────────────
    step('📋  Konfiguration')
    env = load_env()
    is_preview = prompt_environment() == 'preview'
    environment_label = 'PREVIEW' if is_preview else 'RELEASE'
    remote_root = (
        env['PREVIEW_FTP_PROJECT_ROOT_PATH'] if is_preview
        else env['FTP_PROJECT_ROOT_PATH']
    ).rstrip('/') or '.'
    api_base_url = (
        env['PREVIEW_API_BASE_URL'] if is_preview else env['API_BASE_URL']
    )
    version, version_code = parse_version()
    apk_name = "app-release.apk"

    print(f'    Umgebung:      {environment_label}')
    print(f'    Version:       {version}')
    print(f'    VersionCode:   {version_code}')
    print(f'    API:           {api_base_url}')
    print(f'    APK-Datei:     {apk_name}')
    print(f'    FTP-Server:    {env["FTP_HOST"]}')
    print(f'    Remote-Pfad:   {remote_root}')

    # ── 2. Alte Version vom Server holen ──────────────────────────────
    step('🌐  Alte Version vom Server')
    old_history = None
    try:
        ftp_temp = ftp_connect(env, remote_root)
        old_data = ftp_fetch_json(ftp_temp, 'api/app_version.json')
        old_history = ftp_fetch_json(ftp_temp, 'api/changelog_history.json')
        if ftp_temp:
            ftp_temp.quit()
    except Exception as e:
        print(f'    {Y}⚠  Konnte Server nicht erreichen (FTPS/TLS): {e}{R}')
        old_data = None

    if old_data:
        print(f'    {GR}Letzte Version: {old_data.get("version")} '
              f'(Code {old_data.get("versionCode")}){R}')
    else:
        print(f'    {Y}⚠  Keine alte Version gefunden (oder Server nicht erreichbar){R}')
    if isinstance(old_history, dict) and isinstance(old_history.get('entries'), list):
        print(f'    {GR}Changelog-Historie: {len(old_history["entries"])} Releases{R}')

    # ── 3. Changelog eingeben ─────────────────────────────────────────
    step('📝  Changelog')
    changelog = prompt_changelog(old_data)

    # ── 4. Minecraft-Assets (optional: Advancements & Icon-Atlanten) ──
    step('🧱  Minecraft-Assets (Advancements & Icon-Atlanten)')
    updated_mc_assets = False
    if prompt_update_minecraft_assets():
        updated_mc_assets = update_minecraft_assets()
    else:
        print(f'    {GR}Minecraft-Assets übersprungen{R}')

    # ── 5. Build ──────────────────────────────────────────────────────
    # Öffentliche Build-Metadaten (API_BASE_URL, APP_ID, APP_VERSION,
    # APP_BUILD_NUMBER) werden zur Build-Zeit eingebacken, sodass beim
    # Web-Kaltstart keine zusätzlichen HTTP-Fetches auf `assets/env` oder
    # `version.json` vor `runApp()` blockieren.
    step('🔨  Build')
    common_defines = (
        f' --dart-define=API_BASE_URL={shlex.quote(api_base_url)}'
        f' --dart-define=APP_VERSION={shlex.quote(version)}'
        f' --dart-define=APP_BUILD_NUMBER={shlex.quote(str(version_code))}'
    )
    if env.get('APP_ID'):
        common_defines += (
            f' --dart-define=APP_ID={shlex.quote(env["APP_ID"])}'
        )
    # Firebase-Werte kommen aus der lokalen .env und landen nur im APK-Build.
    # Dieselben Werte schreiben wir in google-services.json, damit das native
    # SDK (FirebaseInstallations/FCM) den rotierten Key ebenfalls nutzt.
    sync_google_services(env)
    firebase_defines = ''.join(
        f' --dart-define={key}={shlex.quote(env[key])}'
        for key in FIREBASE_ENV_KEYS
        if env.get(key)
    )
    run_cmd('flutter clean')
    run_cmd('flutter pub get')
    run_cmd(
        f'flutter build web --release --wasm --web-content-hash{common_defines}'
    )
    run_cmd(
        f'flutter build apk --release --target-platform android-arm64'
        f' --obfuscate --split-debug-info=build/symbols'
        f'{common_defines}{firebase_defines}'
    )

    if not DRY_RUN and not BUILD_APK.is_file():
        fail(f'APK nicht gefunden: {BUILD_APK}\n'
             f'  Der APK-Build war vermutlich nicht erfolgreich.')

    # ── 6. Post-Processing ────────────────────────────────────────────
    step('📁  Post-Processing (Content-Hash & Engine-Caching)')
    engine_revision = post_process_web(version, version_code)

    if DIST.is_dir():
        print(f'    Engine-Rev:  {engine_revision}')
        print(f'    Dist-Inhalt:')
        for item in sorted(DIST.iterdir()):
            if item.is_dir():
                count = sum(1 for _ in item.rglob('*') if _.is_file())
                print(f'    {G}📁  {item.name}/  ({count} Dateien){R}')
            else:
                print(f'    {G}📄  {item.name}{R}')
    ok(f'Content-gehashtes Web-Build erstellt: {version}')

    # ── 7. FTP-Deployment ─────────────────────────────────────────────
    step('🌐  FTP-Deployment')

    vj_data = {
        'version': version,
        'versionCode': version_code,
        'apkFile': apk_name,
        'changelog': changelog,
    }
    history_data = merge_changelog_history(
        old_history,
        version,
        version_code,
        changelog,
        old_version_data=old_data,
    )

    if DRY_RUN:
        print(f'    {GR}→ Verbinde zu {env["FTP_HOST"]} …{R}')
        print(f'    {GR}→ Prüfe /canvaskit/<engineRev>/ (Upload nur bei neuem SDK){R}')
        print(f'    {GR}→ Lade neue Content-Hash-Dateien additiv hoch '
              f'(unveränderte Hashes werden übersprungen){R}')
        print(f'    {GR}→ Verifiziere gehashte Einstiegspunkte auf dem Server{R}')
        print(f'    {GR}→ Atomarer Switch zum Schluss: .htaccess, sw.js, '
              f'manifest.json, version.json, index.html{R}')
        print(f'    {GR}→ Lade {apk_name} → {remote_root}/downloads/ hoch{R}')
        if updated_mc_assets:
            print(f'    {GR}→ Lade Minecraft-Icon-Atlanten → api/public/minecraft-assets/ hoch{R}')
        print(f'    {GR}→ Schreibe api/app_version.json erst nach Web + APK{R}')
        if history_data['entries']:
            print(
                f'    {GR}→ Schreibe api/changelog_history.json '
                f'({len(history_data["entries"])} Releases){R}'
            )
        print(f'    {GR}→ Bereinige verwaiste Hashes/Versionen (> 30 Tage){R}')
        print(json.dumps(vj_data, indent=4, ensure_ascii=False))
        ok('Dry-Run erfolgreich')
    else:
        print(f'    Verbinde zu {env["FTP_HOST"]} (FTPS/TLS) …')
        try:
            ftp = ftp_connect(env, remote_root)
        except Exception as e:
            fail(f'FTPS-Verbindung fehlgeschlagen: {e}\n'
                 f'  Prüfe FTP_HOST, FTP_USER, FTP_PASS in .env\n'
                 f'  Stelle sicher, dass der Server TLS unterstützt.')
        ok(f'Verbunden mit {env["FTP_HOST"]}')

        # 7a. Flutter-Engine (/canvaskit/<engineRevision>/) nur hochladen, wenn
        # diese SDK-Revision noch nicht auf dem Server liegt (spart ~20 MB).
        ftp_mkdir(ftp, 'canvaskit')
        ck_htaccess = DIST / 'canvaskit' / '.htaccess'
        if ck_htaccess.is_file():
            ftp_upload_file(ftp, str(ck_htaccess), 'canvaskit/.htaccess')
        remote_ck_probe = f'canvaskit/{engine_revision}/canvaskit.js'
        if ftp_file_exists(ftp, remote_ck_probe):
            print(
                f'    {GR}↪  canvaskit/{engine_revision}/ bereits auf Server '
                f'(Upload übersprungen){R}'
            )
        else:
            print(f'    {GR}Neue Engine canvaskit/{engine_revision}/ hochladen …{R}')
            ftp_mkdir(ftp, f'canvaskit/{engine_revision}')
            ftp_upload_dir(
                ftp,
                str(DIST / 'canvaskit' / engine_revision),
                f'canvaskit/{engine_revision}',
            )

        # 7b. Alle gehashten Einstiegspunkte, Assets und statischen Icons
        # additiv VOR dem index.html-Switch hochladen. Bereits vorhandene
        # Content-Hash-Dateien werden übersprungen.
        print(f'    {GR}Content-gehashte Web-Artefakte hochladen …{R}')
        _, existing_root_files = ftp_list(ftp, '.')
        existing_root_set = set(existing_root_files)
        atomic_set = set(ATOMIC_SWITCH_FILES)

        for entry in sorted(DIST.iterdir(), key=lambda p: p.name):
            if entry.name == 'canvaskit' or entry.name in atomic_set:
                continue
            if entry.is_dir():
                ftp_mkdir(ftp, entry.name)
                ftp_upload_dir(
                    ftp,
                    str(entry),
                    entry.name,
                    skip_existing_hashed=True,
                )
            else:
                if (
                    entry.name in existing_root_set
                    and CONTENT_HASH_PATTERN.search(entry.name)
                ):
                    continue
                ftp_upload_file(ftp, str(entry), entry.name)

        # 7c. Erst nach erfolgreicher Verifikation aller neuen Einstiegspunkte
        # und der Engine darf index.html umgeschaltet werden.
        print(f'    {GR}Gehashte Einstiegspunkte verifizieren …{R}')
        ftp_verify_files(ftp, collect_required_web_files(engine_revision))

        # 7d. Atomarer Switchover: index.html (mit eingebettetem Bootstrap)
        # wird als allerletzte Web-Datei ersetzt.
        print(f'    {GR}Root-Einstiegspunkte atomar aktualisieren …{R}')
        for root_file in ATOMIC_SWITCH_FILES:
            local_file = DIST / root_file
            if local_file.is_file():
                ftp_upload_file(ftp, str(local_file), root_file)
        ftp_verify_files(ftp, ['index.html', 'version.json'])

        # 7e. APK hochladen.
        print(f'    {GR}APK hochladen …{R}')
        ftp_mkdir(ftp, 'downloads')
        ftp_upload_file(ftp, str(BUILD_APK), f'downloads/{apk_name}',
                        label=f'downloads/{apk_name}')

        # 7e2. Minecraft-Icon-Atlanten hochladen (falls aktualisiert).
        if updated_mc_assets and (MINECRAFT_ASSETS_BUILD_DIR / 'manifest.json').is_file():
            print(f'    {GR}Minecraft-Icon-Atlanten hochladen …{R}')
            upload_minecraft_assets_ftp(ftp)

        # 7f. app_version.json & changelog_history.json erst schreiben, wenn Web
        # und APK erfolgreich sind.
        print(f'    {GR}app_version.json & changelog_history.json aktualisieren …{R}')
        ftp_mkdir(ftp, 'api')
        ftp_write_json(ftp, 'api/app_version.json', vj_data)
        ftp_verify_files(ftp, ['api/app_version.json'])
        if history_data['entries']:
            ftp_write_json(ftp, 'api/changelog_history.json', history_data)
            ftp_verify_files(ftp, ['api/changelog_history.json'])

        # 7g. Verwaiste alte Hashes, Engine-Revisionen und Legacy-Ordner
        # (> 30 Tage alt) ganz zum Schluss bereinigen.
        print(f'    {GR}Veraltete Artefakte (> 30 Tage) bereinigen …{R}')
        active_rel_files = _collect_local_rel_files(DIST)
        ftp_clean_stale_hashed_files(
            ftp,
            active_rel_files=active_rel_files,
            active_engine_revision=engine_revision,
        )
        ftp_clean_versioned_dirs(ftp)

        ftp.quit()
        ok('FTP-Verbindung geschlossen')

    # ── 8. Lokales Dist bereinigen ────────────────────────────────────
    step('🧹  Lokales Dist bereinigen')
    if DIST.exists() and not DRY_RUN:
        shutil.rmtree(DIST)
        ok(f'Dist gelöscht: {DIST}')
    else:
        ok('Dist nicht vorhanden (Dry-Run)')
    if MINECRAFT_ASSETS_BUILD_DIR.exists() and not DRY_RUN:
        shutil.rmtree(MINECRAFT_ASSETS_BUILD_DIR)
        ok(f'Minecraft-Assets-Staging gelöscht: {MINECRAFT_ASSETS_BUILD_DIR}')

    # ── 9. Zusammenfassung ────────────────────────────────────────────
    step(f'✅  Deployment abgeschlossen')
    host = env['FTP_HOST']
    print(f'    Umgebung:  {C}{environment_label}{R}')
    print(f'    API:       {C}{api_base_url}{R}')
    print(f'    Remote:    {C}{remote_root}{R}')
    print(f'    Web:       {C}https://{host}/{R}')
    print(f'    Engine:    {C}/canvaskit/{engine_revision}/{R}')
    print(f'    APK:       {C}https://{host}/downloads/{apk_name}{R}')
    print(f'    Version:   {version}  (Code {version_code})')
    if changelog:
        print(f'    Changelog:')
        for e in changelog:
            print(f'      • {e}')

    # ── 10. Debug-Frage ───────────────────────────────────────────────
    if not DRY_RUN:
        print()
        try:
            answer = input(f'  {BL}🐞{R}  Debug-Modus starten? '
                           f'(flutter run --debug) [{B}j{R}/N]: ').strip().lower()
            if answer in ('j', 'ja', 'y', 'yes'):
                run_cmd('flutter run --debug')
        except (EOFError, KeyboardInterrupt):
            print()

    print()
    print(f'  {G}✔  Fertig!{R}')
    print()


if __name__ == '__main__':
    try:
        main()
    except KeyboardInterrupt:
        print(f'\n  {Y}⚠  Abgebrochen{R}')
        sys.exit(130)
