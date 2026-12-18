#!/usr/bin/env python3
"""Selbstcheck: deploy.py fragt vor dem Build nach dem Minecraft-Asset-Update.

Ausführen: python3 test/deploy_minecraft_advancements_test.py
"""

import contextlib
import io
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

import deploy  # noqa: E402


class MinecraftAssetsDeployPromptTest(unittest.TestCase):
    def test_prompt_defaults_to_no(self):
        with mock.patch('builtins.input', return_value=''), \
                contextlib.redirect_stdout(io.StringIO()):
            self.assertFalse(deploy.prompt_update_minecraft_assets())

    def test_prompt_accepts_yes_and_no(self):
        for answer in ('j', 'ja', 'y', 'yes'):
            with mock.patch('builtins.input', return_value=answer), \
                    contextlib.redirect_stdout(io.StringIO()):
                self.assertTrue(deploy.prompt_update_minecraft_assets())
        for answer in ('n', 'nein', 'no'):
            with mock.patch('builtins.input', return_value=answer), \
                    contextlib.redirect_stdout(io.StringIO()):
                self.assertFalse(deploy.prompt_update_minecraft_assets())

    def test_update_fails_when_script_missing(self):
        with mock.patch.object(
            deploy, 'MINECRAFT_ADVANCEMENTS_SCRIPT', Path('/nonexistent/tool.py')
        ), contextlib.redirect_stdout(io.StringIO()):
            with self.assertRaises(SystemExit):
                deploy.update_minecraft_assets()

    def test_dry_run_does_not_execute_scripts(self):
        with tempfile.TemporaryDirectory() as tmp:
            adv_script = Path(tmp) / 'minecraft_advancements.py'
            assets_script = Path(tmp) / 'minecraft_assets.py'
            adv_script.write_text('# test\n', encoding='utf-8')
            assets_script.write_text('# test\n', encoding='utf-8')
            with mock.patch.object(
                deploy, 'MINECRAFT_ADVANCEMENTS_SCRIPT', adv_script
            ), mock.patch.object(
                deploy, 'MINECRAFT_ASSETS_SCRIPT', assets_script
            ), mock.patch.object(deploy, 'DRY_RUN', True), \
                    mock.patch('subprocess.run') as subprocess_run, \
                    contextlib.redirect_stdout(io.StringIO()):
                result = deploy.update_minecraft_assets()
            self.assertTrue(result)
            subprocess_run.assert_not_called()


if __name__ == '__main__':
    unittest.main()
