#!/usr/bin/env python3
"""Built-in shortcut profiles in isolated homes; never change host bindings."""
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
HELPER = ROOT / 'scripts/rustiq-desktop-integration.py'
PROFILE = json.loads((ROOT / 'config/shortcut-defaults.json').read_text())


class ShortcutDefaults(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix='rusticq-shortcut-defaults-')
        self.addCleanup(temporary.cleanup)
        self.top = Path(temporary.name)
        self.home = self.top / 'home'
        self.hypr = self.home / '.config/hypr'
        self.hypr.mkdir(parents=True)
        self.original = '-- Personal bindings stay intact\no.bind("SUPER + Y", "Personal app", "personal-app")\n'
        self.bindings = self.hypr / 'bindings.lua'
        self.bindings.write_text(self.original)
        (self.hypr / 'hyprland.lua').write_text('require("default.hypr.omarchy")\nrequire("hypr.bindings")\n')
        self.upstream = self.top / 'omarchy/default/hypr'
        self.upstream.mkdir(parents=True)
        (self.upstream / 'autostart.lua').write_text('hl.exec_cmd("omarchy-launch-shell")\n')
        (self.upstream / 'bindings.lua').write_text('-- Packaged bindings are read-only\n')
        self.env = dict(os.environ, HOME=str(self.home), XDG_CONFIG_HOME=str(self.home / '.config'),
                        XDG_STATE_HOME=str(self.home / '.local/state'), XDG_DATA_HOME=str(self.home / '.local/share'),
                        OMARCHY_PATH=str(self.top / 'omarchy'))
        self.env.pop('HYPRLAND_INSTANCE_SIGNATURE', None)
        self.state = self.home / '.local/state/rusticq/integration'

    def cli(self, *args, ok=True):
        result = subprocess.run([sys.executable, '-B', str(HELPER), *args], env=self.env,
                                capture_output=True, text=True, timeout=40)
        data = json.loads(result.stdout)
        self.assertEqual(result.returncode == 0, ok, data)
        return data

    def apply(self, reset=False, ok=True):
        args = ['apply-shortcut-defaults', '--confirm', 'RESET RUSTICQ DEFAULTS' if reset else 'APPLY RUSTICQ DEFAULTS']
        if reset:
            args.append('--reset')
        return self.cli(*args, ok=ok)

    def test_profile_preview_is_read_only_and_has_expected_keys(self):
        before = self.bindings.read_bytes()
        result = self.cli('shortcut-defaults')['defaults']
        expected = {entry['action']: entry['key'] for entry in result['entries']}
        self.assertEqual(expected['launcher'], 'SUPER + SPACE')
        self.assertEqual(expected['item-shell-terminal'], 'SUPER + RETURN')
        self.assertEqual(expected['workspace-10'], 'SUPER + 0')
        self.assertEqual(expected['lock'], 'SUPER + CTRL + L')
        self.assertEqual(len(expected), len(PROFILE['bindings']))
        self.assertEqual(result['available'], len(expected))
        self.assertEqual(self.bindings.read_bytes(), before)
        self.assertFalse(self.state.exists())

    def test_apply_is_backed_up_idempotent_and_reversible(self):
        self.cli('apply-shortcut-defaults', ok=False)
        self.assertEqual(self.bindings.read_text(), self.original)
        result = self.apply()
        self.assertTrue(result['backup_verified'])
        self.assertEqual(result['added'], len(PROFILE['bindings']))
        self.assertEqual((Path(result['backup_dir']) / 'config/hypr/bindings.lua').read_text(), self.original)
        content = self.bindings.read_text()
        self.assertTrue(content.startswith(self.original))
        self.assertIn('o.bind("SUPER + SPACE", "RusticQ App Launcher"', content)
        self.assertIn('o.bind("SUPER + RETURN", "RusticQ Open terminal"', content)
        self.assertIn('hl.unbind("SUPER + code:10")', content)
        self.assertIn('o.bind("SUPER + code:10", "RusticQ Workspace 1", o.workspaces.focus(1))', content)
        self.assertIn('locked = true, repeating = true', content)
        self.assertIn('dispatch media-play-pause', content)
        self.assertNotIn('o.rebind(', content)
        self.assertEqual(self.apply()['added'], 0)
        self.assertEqual(self.cli('verify-shortcut-backups')['count'], 1)
        self.assertEqual(self.cli('status')['shortcut_defaults']['matching'], len(PROFILE['bindings']))
        if shutil.which('luac'):
            subprocess.run(['luac', '-p', str(self.bindings)], check=True, capture_output=True)
        self.cli('shortcut-revert', '--all')
        self.assertEqual(self.bindings.read_text(), self.original)
        self.assertEqual((self.upstream / 'bindings.lua').read_text(), '-- Packaged bindings are read-only\n')

    def test_add_keeps_custom_keys_and_skips_alias_collisions(self):
        self.cli('shortcut', '--key', 'SUPER + R', '--action', 'launcher')
        self.cli('shortcut', '--key', 'SUPER + ENTER', '--action', 'menu-tools')
        self.cli('shortcut', '--key', 'SHIFT + SUPER + CTRL + A', '--action', 'settings-about')
        result = self.apply()
        self.assertIn({'action': 'item-shell-terminal', 'key': 'SUPER + RETURN'}, result['skipped'])
        status = self.cli('status')
        self.assertEqual(status['shortcuts']['launcher'], 'SUPER + R')
        self.assertEqual(status['shortcuts']['menu-tools'], 'SUPER + ENTER')
        self.assertNotIn('item-shell-terminal', status['shortcuts'])
        self.assertEqual(status['shortcut_defaults']['customized'], 1)

    def test_personal_physical_keys_and_remaps_are_preserved(self):
        self.original += 'o.bind("SUPER + code:10", "Personal workspace", "personal-workspace")\n'
        self.bindings.write_text(self.original)
        source_line = self.original.splitlines()[1]
        self.cli('remap', '--file', str(self.bindings), '--line', '2',
                 '--hash', hashlib.sha256(source_line.encode()).hexdigest(), '--key', 'CTRL + SUPER + A')
        result = self.apply()
        self.assertIn({'action': 'workspace-1', 'key': 'SUPER + 1'}, result['skipped'])
        self.assertIn({'action': 'popup-audio', 'key': 'SUPER + CTRL + A'}, result['skipped'])
        self.assertEqual(len(self.cli('status')['remaps']), 1)
        self.assertTrue(self.bindings.read_text().startswith(self.original))

    def test_reset_replaces_managed_customizations_and_remaps(self):
        source_line = self.original.splitlines()[1]
        self.cli('remap', '--file', str(self.bindings), '--line', '2',
                 '--hash', hashlib.sha256(source_line.encode()).hexdigest(), '--key', 'SUPER + R')
        self.cli('shortcut', '--key', 'SUPER + ENTER', '--action', 'menu-tools')
        result = self.apply(reset=True)
        self.assertTrue(result['backup_verified'])
        status = self.cli('status')
        self.assertEqual(status['remaps'], {})
        self.assertEqual(status['shortcuts'], {entry['action']: entry['key'] for entry in PROFILE['bindings']})
        self.assertTrue(self.bindings.read_text().startswith(self.original))

    def test_backup_failure_prevents_profile_change(self):
        shutil.rmtree(self.top / 'omarchy/default')
        self.apply(ok=False)
        self.assertEqual(self.bindings.read_text(), self.original)
        self.assertFalse((self.state / 'shortcuts.json').exists())

    def test_failed_reload_restores_map_remaps_and_lua(self):
        self.cli('shortcut', '--key', 'SUPER + R', '--action', 'launcher')
        previous = self.bindings.read_bytes()
        previous_map = (self.state / 'shortcuts.json').read_bytes()
        bin_dir = self.top / 'bin'
        bin_dir.mkdir()
        calls = self.top / 'reload-calls'
        stub = bin_dir / 'hyprctl'
        stub.write_text('#!' + sys.executable + '\nimport pathlib,sys\np=pathlib.Path(' + repr(str(calls)) + ')\n'
                        'if sys.argv[1]=="reload":\n n=int(p.read_text())+1 if p.exists() else 1\n p.write_text(str(n))\n sys.exit(1 if n==1 else 0)\n')
        stub.chmod(0o700)
        self.env.update(PATH=str(bin_dir) + os.pathsep + os.environ['PATH'], HYPRLAND_INSTANCE_SIGNATURE='test')
        result = self.apply(ok=False)
        self.assertIn('original bindings restored and Hyprland reloaded', result['message'])
        self.assertEqual(calls.read_text(), '2')
        self.assertEqual(self.bindings.read_bytes(), previous)
        self.assertEqual((self.state / 'shortcuts.json').read_bytes(), previous_map)
        self.assertFalse((self.state / 'remaps.json').exists())

    def test_new_install_seeds_defaults_and_repoints_to_installed_shell(self):
        self.cli('enable', '--confirm', 'ENABLE RUSTICQ')
        status = self.cli('status')
        self.assertEqual(status['shortcut_defaults']['matching'], len(PROFILE['bindings']))
        self.assertIn(str(self.home / '.local/share/rusticq/shell'), self.bindings.read_text())
        installed = self.home / '.local/share/rusticq/shell/config/shortcut-defaults.json'
        self.assertEqual(json.loads(installed.read_text()), PROFILE)

    def test_terminal_uses_the_selected_default(self):
        bin_dir = self.top / 'terminal-bin'
        bin_dir.mkdir()
        output = self.top / 'terminal-choice'
        (bin_dir / 'xdg-terminal-exec').write_text('#!/bin/sh\nprintf selected > "$RUSTICQ_TEST_TERMINAL"\n')
        (bin_dir / 'xdg-terminal-exec').chmod(0o700)
        env = dict(self.env, PATH=str(bin_dir), RUSTICQ_TEST_TERMINAL=str(output))
        subprocess.run(['/bin/sh', str(ROOT / 'scripts/rustiq-menu-action.sh'), 'shell-terminal'],
                       env=env, check=True, capture_output=True)
        self.assertEqual(output.read_text(), 'selected')


if __name__ == '__main__':
    unittest.main()
