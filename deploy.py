#!/usr/bin/env python3
"""
Sinclear Build & Deploy Tool

Automatisiert den gesamten Deployment-Prozess:
  1. Optional:  Minecraft-Advancements aus offiziellen Java-Daten aktualisieren
  2. Build  (flutter clean → pub get → build web → build apk)
  3. Post-Process  (Build-Ausgabe in versionierte Verzeichnisstruktur)
  4. FTP-Upload  (Web + APK)
  5. app_version.json aktualisieren
  6. Optional:  flutter run --debug starten

Versionierte Verzeichnisstruktur:
  /
  ├── index.html          (mit <base href="/{version}/">)
  ├── version.json        (immer fresh, kein Cache)
  ├── .htaccess
  └── {version}/
      ├── main.dart.js
      ├── flutter_bootstrap.js
      └── ...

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
    print(f'  {BL}   Sinclear Build & Deploy Tool   v2.0{R}')
    print(f'  {BL}   (versionierte Web-Deployment){R}')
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


def prompt_update_minecraft_advancements():
    """Fragt, ob die gebündelten Minecraft-Advancement-Texte aktualisiert werden."""
    print(f'  {B}Minecraft-Advancements vor dem Build aktualisieren?{R}')
    print(
        f'    {GR}Lädt die offiziellen Java-Sprachdaten von Mojang (~42 MB) '
        f'und aktualisiert die gebündelten Assets.{R}'
    )
    while True:
        try:
            answer = input(
                f'  {B}Minecraft-Advancements aktualisieren?{R} '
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


def update_minecraft_advancements():
    """Führt das Upgrade-/Prüfskript für die Advancement-Assets aus."""
    script = MINECRAFT_ADVANCEMENTS_SCRIPT
    if not script.is_file():
        fail(f'Minecraft-Update-Skript nicht gefunden: {script}')
    cmd = f'{shlex.quote(sys.executable)} {shlex.quote(str(script))} --update'
    run_cmd(cmd)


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


def ftp_clean_versioned_dirs(
    ftp,
    keep_recent=10,
    min_age_days=30,
    skip=frozenset({'api', 'downloads'}),
):
    """Löscht nur alte und nicht mehr referenzierte Web-Versionen.

    Versionierte Web-Ordner bleiben absichtlich länger auf dem Server, weil
    Browser-Caches, Service-Worker und laufende Sessions noch Assets aus dem
    beim Laden aktiven Versionsordner anfordern können. Neben den neuesten
    `keep_recent` Releases werden deshalb auch alle Versionen behalten, deren
    FTP-Änderungsdatum jünger als `min_age_days` Tage ist.

    Verzeichnisse in `skip`, zum Beispiel `api` und `downloads`, werden nie
    gelöscht.
    """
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
            modified_at = _ftp_dir_modified_at(ftp, d)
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

        print(f'    🗑  {name}/ (älter als {min_age_days} Tage)')
        _ftp_rmtree(ftp, name)


def _ftp_dir_modified_at(ftp, dirname):
    """Liefert das Änderungsdatum eines FTP-Verzeichnisses als UTC-Zeit."""
    try:
        for name, facts in ftp.mlsd('.', facts=['modify']):
            if name == dirname and facts.get('modify'):
                return datetime.strptime(
                    facts['modify'],
                    '%Y%m%d%H%M%S',
                ).replace(tzinfo=timezone.utc)
    except (AttributeError, ftplib.error_perm, ValueError):
        return None
    return None


def _ftp_collect_root_version_references(ftp):
    """Findet Versionsordner, die noch in Root- oder Manifest-Dateien stehen."""
    _, files = ftp_list(ftp, '.')
    checked_suffixes = ('.html', '.js', '.json', '.webmanifest', '.txt')
    references = set()
    version_pattern = re.compile(r'(?<![\d.])(\d+\.\d+\.\d+)(?:/|["\'])')

    for filename in files:
        if filename.startswith('.') and filename != '.htaccess':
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


def ftp_upload_dir(ftp, local, remote):
    """Lädt ein lokales Verzeichnis rekursiv auf den FTP-Server hoch."""
    if ftp is None:
        return

    for entry in os.scandir(local):
        rpath = f'{remote}/{entry.name}' if remote and remote != '.' else entry.name

        if entry.is_dir():
            try:
                ftp.mkd(rpath)
                print(f'    📁  {rpath}/')
            except ftplib.error_perm:
                pass
            ftp_upload_dir(ftp, entry.path, rpath)
        else:
            print(f'    📄  {rpath}')
            with open(entry.path, 'rb') as fh:
                ftp.storbinary(f'STOR {rpath}', fh)


def collect_required_web_files(version):
    """Liefert Dateien, die nach dem versionierten Upload existieren müssen."""
    versioned = DIST / version
    required = [
        f'{version}/flutter_bootstrap.js',
        f'{version}/version.json',
    ]

    if versioned.is_dir():
        js_files = sorted(
            path.relative_to(DIST).as_posix()
            for path in versioned.rglob('*.js')
            if path.is_file()
        )
        for path in js_files:
            if path not in required:
                required.append(path)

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
    """Erstellt die versionierte Verzeichnisstruktur aus build/web/."""
    if not BUILD_WEB.is_dir():
        fail(f'Build-Verzeichnis nicht gefunden: {BUILD_WEB}\n'
             f'  Der Web-Build war vermutlich nicht erfolgreich.')
    if not (BUILD_WEB / 'version.json').exists():
        fail(f'build/web/version.json nicht gefunden.')

    # Dist vorbereiten
    if DIST.exists() and not DRY_RUN:
        shutil.rmtree(DIST)
    if not DRY_RUN:
        DIST.mkdir(parents=True, exist_ok=True)

    # Build-Inhalte in versioniertes Verzeichnis verschieben
    # manifest.json und pwa-icons/ werden separat ins Root kopiert (für PWA)
    versioned = DIST / version
    if not DRY_RUN:
        shutil.copytree(
            BUILD_WEB,
            versioned,
            ignore=shutil.ignore_patterns('manifest.json', 'pwa-icons'),
        )

    # .htaccess für versionierte Assets
    htaccess_versioned = ROOT / 'web' / '.htaccess.versioned'
    if htaccess_versioned.exists() and not DRY_RUN:
        shutil.copy2(htaccess_versioned, versioned / '.htaccess')

    # index.html aus dem Flutter-Build übernehmen und anpassen
    source_index_html = BUILD_WEB / 'index.html'
    index_html = DIST / 'index.html'
    if not source_index_html.exists():
        fail(f'build/web/index.html nicht gefunden: {source_index_html}')

    if not DRY_RUN:
        shutil.copy2(source_index_html, index_html)
        index_content = index_html.read_text(encoding='utf-8')

        # 1. <base href> anpassen
        if '<base href=' not in index_content:
            fail('Kein <base href= in build/web/index.html gefunden.')

        base_href_pattern = re.compile(
            r'<base href="(?:\$FLUTTER_BASE_HREF|/(?:[^"]*/)?)">'
        )
        updated_content, replacements = base_href_pattern.subn(
            f'<base href="/{version}/">',
            index_content,
            count=1,
        )
        if replacements == 0:
            fail(
                'Kein unterstützter <base href= in build/web/index.html gefunden.'
            )

        # 2. Service Worker Registrierung anpassen (absoluter Pfad + Version-Busting)
        # /sw.js bleibt der Web-Push-Service-Worker (VAPID); er muss im Root
        # liegen, damit er den vollen Scope behält, und wird bei jedem Update
        # über den Query-Parameter neu geladen.
        sw_pattern = re.compile(
            r"navigator\.serviceWorker\.register\(['\"][^'\"]+['\"]\)"
        )
        full_ver = f"{version}+{version_code}"
        updated_content = sw_pattern.sub(
            f"navigator.serviceWorker.register('/sw.js?v={full_ver}')",
            updated_content
        )

        index_html.write_text(updated_content, encoding='utf-8')

    # Root-Dateien kopieren
    if not DRY_RUN:
        # version.json
        shutil.copy2(BUILD_WEB / 'version.json', DIST / 'version.json')
        # sw.js (muss im Root liegen für vollen Scope)
        sw_file = BUILD_WEB / 'sw.js'
        if sw_file.exists():
            shutil.copy2(sw_file, DIST / 'sw.js')
        # .htaccess
        htaccess_root = ROOT / 'web' / '.htaccess'
        if htaccess_root.exists():
            shutil.copy2(htaccess_root, DIST / '.htaccess')

        # manifest.json ins Root kopieren (für PWA, unabhängig von Version)
        manifest_file = BUILD_WEB / 'manifest.json'
        if manifest_file.exists():
            shutil.copy2(manifest_file, DIST / 'manifest.json')

        # pwa-icons/ ins Root kopieren (für PWA-Manifest mit absoluten Pfaden)
        icons_dir = BUILD_WEB / 'pwa-icons'
        if icons_dir.exists() and icons_dir.is_dir():
            root_icons = DIST / 'pwa-icons'
            if root_icons.exists():
                shutil.rmtree(root_icons)
            shutil.copytree(icons_dir, root_icons)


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
    try:
        ftp_temp = ftp_connect(env, remote_root)
        old_data = ftp_fetch_json(ftp_temp, 'api/app_version.json')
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

    # ── 3. Changelog eingeben ─────────────────────────────────────────
    step('📝  Changelog')
    changelog = prompt_changelog(old_data)

    # ── 4. Minecraft-Advancements (optional) ──────────────────────────
    step('🧱  Minecraft-Advancements')
    if prompt_update_minecraft_advancements():
        update_minecraft_advancements()
    else:
        print(f'    {GR}Minecraft-Advancements übersprungen{R}')

    # ── 5. Build ──────────────────────────────────────────────────────
    # Im Preview-Deploy wird die Preview-API zur Build-Zeit eingebacken,
    # damit Web- und APK-Build ohne Änderung der `.env` auf die Preview-
    # Instanz zeigen. Der Release-Deploy bleibt unverändert.
    step('🔨  Build')
    dart_define = (
        f' --dart-define=API_BASE_URL={api_base_url}' if is_preview else ''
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
    run_cmd(f'flutter build web --release{dart_define}')
    run_cmd(f'flutter build apk --release{dart_define}{firebase_defines}')

    if not BUILD_APK.is_file():
        fail(f'APK nicht gefunden: {BUILD_APK}\n'
             f'  Der APK-Build war vermutlich nicht erfolgreich.')

    # ── 6. Post-Processing ────────────────────────────────────────────
    step('📁  Post-Processing (versionierte Struktur)')
    post_process_web(version, version_code)

    if DIST.is_dir():
        versioned = DIST / version
        print(f'    Dist-Inhalt:')
        for item in sorted(DIST.iterdir()):
            if item.is_dir():
                count = sum(1 for _ in item.rglob('*') if _.is_file())
                print(f'    {G}📁  {item.name}/  ({count} Dateien){R}')
            else:
                print(f'    {G}📄  {item.name}{R}')
    ok(f'Versioniertes Build erstellt: {version}')

    # ── 7. FTP-Deployment ─────────────────────────────────────────────
    step('🌐  FTP-Deployment')

    vj_data = {
        'version': version,
        'versionCode': version_code,
        'apkFile': apk_name,
        'changelog': changelog,
    }

    if DRY_RUN:
        print(f'    {GR}→ Verbinde zu {env["FTP_HOST"]} …{R}')
        print(f'    {GR}→ Lade zuerst dist/{version}/ vollständig hoch{R}')
        print(f'    {GR}→ Verifiziere Web-Dateien im Ordner {version}/{R}')
        print(f'    {GR}→ Ersetze danach index.html, version.json, '
              f'.htaccess, manifest.json und pwa-icons/{R}')
        print(f'    {GR}→ Lade {apk_name} → {remote_root}/downloads/ hoch{R}')
        print(f'    {GR}→ Schreibe api/app_version.json erst nach Web + APK{R}')
        print(f'    {GR}→ Verifiziere api/app_version.json auf dem Server{R}')
        print(f'    {GR}→ Lösche alte versionierte Verzeichnisse '
              f'ganz zum Schluss{R}')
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

        # 6a. Erst den neuen versionierten Web-Ordner vollständig hochladen.
        print(f'    {GR}Versionierten Web-Build hochladen …{R}')
        ftp_mkdir(ftp, version)
        ftp_upload_dir(ftp, str(DIST / version), version)

        # 6b. Erst nach erfolgreicher Prüfung zeigt index.html auf den
        # neuen Build.
        print(f'    {GR}Versionierten Web-Build verifizieren …{R}')
        ftp_verify_files(ftp, collect_required_web_files(version))

        # 6c. Root-Dateien gezielt ersetzen, ohne den alten Web-Einstieg
        # vorher zu löschen.
        print(f'    {GR}Root-Dateien ersetzen …{R}')
        for root_file in ('index.html', 'version.json', '.htaccess',
                          'sw.js', 'manifest.json'):
            local_file = DIST / root_file
            if local_file.exists():
                ftp_upload_file(ftp, str(local_file), root_file)

        # pwa-icons/ ins Root hochladen (für PWA-Manifest)
        icons_dir = DIST / 'pwa-icons'
        if icons_dir.exists() and icons_dir.is_dir():
            print(f'    {GR}PWA-Icons-Verzeichnis hochladen …{R}')
            ftp_mkdir(ftp, 'pwa-icons')
            ftp_upload_dir(ftp, str(icons_dir), 'pwa-icons')

        # 6d. APK hochladen.
        print(f'    {GR}APK hochladen …{R}')
        ftp_mkdir(ftp, 'downloads')
        ftp_upload_file(ftp, str(BUILD_APK), f'downloads/{apk_name}',
                        label=f'downloads/{apk_name}')

        # 6e. app_version.json erst schreiben, wenn Web und APK
        # erfolgreich sind. Die Datei speist die Update-Prüfung der
        # Android-App (GET /api/v2/app/version) und muss bei jedem Deploy
        # den gerade veröffentlichten Stand tragen. Sie wird ausschließlich
        # von deploy.py geschrieben; das API-Repo trackt und verändert die
        # Datei nie (nur der Server liest sie nach dem Deploy).
        print(f'    {GR}app_version.json aktualisieren …{R}')
        ftp_mkdir(ftp, 'api')
        ftp_write_json(ftp, 'api/app_version.json', vj_data)
        ftp_verify_files(ftp, ['api/app_version.json'])

        # 6f. Alte versionierte Verzeichnisse ganz zum Schluss bereinigen.
        print(f'    {GR}Alte versionierte Verzeichnisse bereinigen …{R}')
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

    # ── 9. Zusammenfassung ────────────────────────────────────────────
    step(f'✅  Deployment abgeschlossen')
    host = env['FTP_HOST']
    print(f'    Umgebung:  {C}{environment_label}{R}')
    print(f'    API:       {C}{api_base_url}{R}')
    print(f'    Remote:    {C}{remote_root}{R}')
    print(f'    Web:       {C}https://{host}/{R}')
    print(f'    Version:   {C}/{version}/{R}')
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
