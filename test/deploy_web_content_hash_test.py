#!/usr/bin/env python3
"""Selbstcheck: Content-Hash-Web-Postprocessing, .htaccess-Regeln & FTP-Logik.

Ausführen: python3 test/deploy_web_content_hash_test.py
"""

import contextlib
import io
import re
import sys
import tempfile
import unittest
from datetime import datetime, timedelta, timezone
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

import deploy  # noqa: E402


class WebContentHashDeployTest(unittest.TestCase):
    def test_post_process_web_creates_flat_hashed_dist_and_strips_symbols(self):
        rev = '95122026668d749d712dbdb069255e7385e5029f'
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            build_web = tmp_path / 'build_web'
            dist_dir = tmp_path / 'dist'
            (build_web / 'canvaskit').mkdir(parents=True)
            (build_web / 'assets' / 'fonts').mkdir(parents=True)

            (build_web / 'version.json').write_text(
                '{"version":"0.12.1","build_number":"100029"}',
                encoding='utf-8',
            )
            (build_web / 'index.html').write_text(
                '<!DOCTYPE html><html><head>'
                '<base href="/">'
                '<meta name="beyond-self-hosted-engine" content="false">'
                '</head><body>'
                "<script>navigator.serviceWorker.register('/sw.js');</script>"
                f'<script>_flutter.buildConfig={{"engineRevision":"{rev}"}};</script>'
                '</body></html>',
                encoding='utf-8',
            )
            (build_web / 'main.dart.a1b2c3d4.wasm').write_bytes(b'\x00asm')
            (build_web / 'main.dart.a1b2c3d4.mjs').write_text('export {}')
            (build_web / 'main.dart.e5f60718.js').write_text('console.log(1)')
            (build_web / 'flutter_service_worker.js').write_text('deprecated')
            (build_web / 'flutter_bootstrap.js').write_text('inlined')
            (build_web / 'sw.js').write_text('// web push')
            (build_web / 'manifest.json').write_text('{}')
            (build_web / 'assets' / 'fonts' / 'Chivo.deadbeef.ttf').write_bytes(
                b'TTF'
            )
            (build_web / 'canvaskit' / 'canvaskit.js').write_text('ck')
            (build_web / 'canvaskit' / 'skwasm.wasm').write_bytes(b'wasm')
            (build_web / 'canvaskit' / 'skwasm.js.symbols').write_text('sym')

            with mock.patch.object(deploy, 'BUILD_WEB', build_web), \
                    mock.patch.object(deploy, 'DIST', dist_dir), \
                    mock.patch.object(deploy, 'DRY_RUN', False):
                detected_rev = deploy.post_process_web('0.12.1', 100029)
                required = deploy.collect_required_web_files(
                    detected_rev, dist_dir=dist_dir
                )

            self.assertEqual(rev, detected_rev)
            self.assertFalse((dist_dir / 'flutter_service_worker.js').exists())
            self.assertFalse((dist_dir / 'flutter_bootstrap.js').exists())
            self.assertTrue((dist_dir / 'main.dart.a1b2c3d4.wasm').is_file())
            self.assertTrue(
                (dist_dir / 'assets' / 'fonts' / 'Chivo.deadbeef.ttf').is_file()
            )
            self.assertTrue(
                (dist_dir / 'canvaskit' / rev / 'canvaskit.js').is_file()
            )
            self.assertTrue(
                (dist_dir / 'canvaskit' / '.htaccess').is_file()
            )
            self.assertFalse(
                (dist_dir / 'canvaskit' / rev / 'skwasm.js.symbols').exists()
            )

            html = (dist_dir / 'index.html').read_text(encoding='utf-8')
            self.assertIn('<base href="/">', html)
            self.assertIn(
                '<meta name="beyond-self-hosted-engine" content="true">', html
            )
            self.assertIn(
                "navigator.serviceWorker.register('/sw.js?v=0.12.1+100029')",
                html,
            )
            self.assertEqual(
                [
                    f'canvaskit/{rev}/canvaskit.js',
                    'main.dart.a1b2c3d4.mjs',
                    'main.dart.a1b2c3d4.wasm',
                    'main.dart.e5f60718.js',
                ],
                required,
            )

    def test_content_hash_regex_distinguishes_hashed_from_unhashed(self):
        htaccess = (deploy.ROOT / 'web' / '.htaccess').read_text(
            encoding='utf-8'
        )
        m = re.search(r'<FilesMatch "(\\\.[^"]+)">', htaccess)
        self.assertIsNotNone(m)

        hashed_examples = [
            'main.dart.a1b2c3d4.wasm',
            'main.dart.a1b2c3d4.mjs',
            'main.dart.a1b2c3d4.js',
            'main.dart.a1b2c3d4.js_1.part.js',
            'AssetManifest.7890abcd.bin',
            'MaterialIcons-Regular.11223344.otf',
            'Chivo-VariableFont_wght.deadbeef.ttf',
            'ink_sparkle.55667788.frag',
            'env.99aabbcc',
        ]
        for fname in hashed_examples:
            self.assertIsNotNone(
                deploy.CONTENT_HASH_PATTERN.search(fname),
                f'Expected hashed filename to match: {fname}',
            )

        unhashed_examples = [
            'index.html',
            'version.json',
            'sw.js',
            'manifest.json',
            'flutter_bootstrap.js',
            'icon-192x192.png',
            'app_version.json',
        ]
        for fname in unhashed_examples:
            self.assertIsNone(
                deploy.CONTENT_HASH_PATTERN.search(fname),
                f'Expected unhashed filename NOT to match: {fname}',
            )

    def test_ftp_upload_dir_skips_already_existing_hashed_files(self):
        with tempfile.TemporaryDirectory() as tmp:
            local = Path(tmp)
            (local / 'Chivo.deadbeef.ttf').write_bytes(b'cached')
            (local / 'NewAsset.12345678.png').write_bytes(b'new')
            (local / 'plain.png').write_bytes(b'unhashed')

            uploaded = []
            fake_ftp = mock.MagicMock()
            fake_ftp.storbinary.side_effect = (
                lambda cmd, fh: uploaded.append(cmd)
            )

            with mock.patch.object(
                deploy,
                'ftp_list',
                return_value=([], ['Chivo.deadbeef.ttf', 'plain.png']),
            ), contextlib.redirect_stdout(io.StringIO()):
                deploy.ftp_upload_dir(
                    fake_ftp,
                    str(local),
                    'assets',
                    skip_existing_hashed=True,
                )

            self.assertEqual(
                ['STOR assets/NewAsset.12345678.png', 'STOR assets/plain.png'],
                uploaded,
            )

    def test_ftp_clean_stale_hashed_files_respects_active_and_age(self):
        now = datetime.now(timezone.utc)
        old_ts = (now - timedelta(days=45)).strftime('%Y%m%d%H%M%S')
        recent_ts = (now - timedelta(days=5)).strftime('%Y%m%d%H%M%S')

        deleted = []
        fake_ftp = mock.MagicMock()
        fake_ftp.delete.side_effect = deleted.append

        def fake_ftp_list(_ftp, path):
            if path == '.':
                return ([], [
                    'index.html',
                    'main.dart.aaaaaaaa.wasm',
                    'main.dart.bbbbbbbb.wasm',
                    'main.dart.cccccccc.wasm',
                ])
            if path == 'assets':
                return ([], ['old.11111111.ttf'])
            if path == 'canvaskit':
                return (['a1b2c3d4e5f60718', '0011223344556677'], ['.htaccess'])
            return ([], [])

        def fake_mlsd(path, facts=None):
            if path == '.':
                return [
                    ('main.dart.aaaaaaaa.wasm', {'modify': old_ts}),
                    ('main.dart.bbbbbbbb.wasm', {'modify': recent_ts}),
                    ('main.dart.cccccccc.wasm', {'modify': old_ts}),
                ]
            if path == 'assets':
                return [('old.11111111.ttf', {'modify': old_ts})]
            if path == 'canvaskit':
                return [
                    ('a1b2c3d4e5f60718', {'modify': old_ts}),
                    ('0011223344556677', {'modify': old_ts}),
                ]
            return []

        fake_ftp.mlsd.side_effect = fake_mlsd

        with mock.patch.object(deploy, 'ftp_list', side_effect=fake_ftp_list), \
                mock.patch.object(deploy, '_ftp_rmtree') as rmtree_mock, \
                contextlib.redirect_stdout(io.StringIO()):
            deploy.ftp_clean_stale_hashed_files(
                fake_ftp,
                active_rel_files={'main.dart.aaaaaaaa.wasm'},
                active_engine_revision='a1b2c3d4e5f60718',
                min_age_days=30,
            )

        self.assertEqual(
            ['main.dart.cccccccc.wasm', 'assets/old.11111111.ttf'],
            deleted,
        )
        rmtree_mock.assert_called_once_with(
            fake_ftp, 'canvaskit/0011223344556677'
        )


if __name__ == '__main__':
    unittest.main()
