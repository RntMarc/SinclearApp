#!/usr/bin/env python3
"""Selbstcheck: deploy.py fragt vor dem Build nach dem Minecraft-Update.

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


class MinecraftAdvancementsPromptTest(unittest.TestCase):
    def test_prompt_defaults_to_no(self):
        with mock.patch('builtins.input', return_value=''), \
                contextlib.redirect_stdout(io.StringIO()):
            self.assertFalse(deploy.prompt_update_minecraft_advancements())

    def test_prompt_accepts_yes_and_no(self):
        for answer in ('j', 'ja', 'y', 'yes'):
            with mock.patch('builtins.input', return_value=answer), \
                    contextlib.redirect_stdout(io.StringIO()):
                self.assertTrue(deploy.prompt_update_minecraft_advancements())
        for answer in ('n', 'nein', 'no'):
            with mock.patch('builtins.input', return_value=answer), \
                    contextlib.redirect_stdout(io.StringIO()):
                self.assertFalse(deploy.prompt_update_minecraft_advancements())

    def test_update_invokes_script_with_update_flag(self):
        with tempfile.TemporaryDirectory() as tmp:
            script = Path(tmp) / 'minecraft_advancements.py'
            script.write_text('# test\n', encoding='utf-8')
            with mock.patch.object(
                deploy, 'MINECRAFT_ADVANCEMENTS_SCRIPT', script
            ), mock.patch.object(deploy, 'run_cmd') as run_cmd:
                deploy.update_minecraft_advancements()

            run_cmd.assert_called_once()
            command = run_cmd.call_args.args[0]
            self.assertIn(str(script), command)
            self.assertIn('--update', command)

    def test_update_fails_when_script_missing(self):
        with mock.patch.object(
            deploy, 'MINECRAFT_ADVANCEMENTS_SCRIPT', Path('/nonexistent/tool.py')
        ), contextlib.redirect_stdout(io.StringIO()):
            with self.assertRaises(SystemExit):
                deploy.update_minecraft_advancements()

    def test_dry_run_does_not_execute_script(self):
        with tempfile.TemporaryDirectory() as tmp:
            script = Path(tmp) / 'minecraft_advancements.py'
            script.write_text('# test\n', encoding='utf-8')
            with mock.patch.object(
                deploy, 'MINECRAFT_ADVANCEMENTS_SCRIPT', script
            ), mock.patch.object(deploy, 'DRY_RUN', True), \
                    mock.patch('subprocess.run') as subprocess_run, \
                    contextlib.redirect_stdout(io.StringIO()):
                deploy.update_minecraft_advancements()
            subprocess_run.assert_not_called()


if __name__ == '__main__':
    unittest.main()
