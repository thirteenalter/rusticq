#!/usr/bin/env python3
"""Apply/revert the same profile to ordinary Hyprland conf and native Lua."""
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


class PortableShortcuts(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix='rusticq-portable-shortcuts-')
        self.addCleanup(temporary.cleanup)
        self.top = Path(temporary.name)
        self.home = self.top / 'home'
        self.hypr = self.home / '.config/hypr'
        self.hypr.mkdir(parents=True)
        self.env = dict(os.environ, HOME=str(self.home), XDG_CONFIG_HOME=str(self.home / '.config'),
                        XDG_STATE_HOME=str(self.home / '.local/state'), XDG_DATA_HOME=str(self.home / '.local/share'),
                        OMARCHY_PATH=str(self.top / 'no-omarchy'))
        self.env.pop('HYPRLAND_INSTANCE_SIGNATURE', None)

    def cli(self, *args):
        result = subprocess.run([sys.executable, '-B', str(HELPER), *args], env=self.env,
                                capture_output=True, text=True, timeout=15)
        data = json.loads(result.stdout)
        self.assertEqual(result.returncode, 0, data)
        return data

    def test_conf_profile_keeps_user_keys_and_reverts_exactly(self):
        main = self.hypr / 'hyprland.conf'
        original = '# User config\nbind = SUPER, Y, exec, personal-app\n'
        main.write_text(original)
        status = self.cli('status')
        self.assertEqual(status['shortcut_format'], 'conf')
        self.assertFalse(status['compatibility']['omarchy_detected'])
        self.cli('apply-shortcut-defaults', '--confirm', 'APPLY RUSTICQ DEFAULTS')
        content = main.read_text()
        self.assertTrue(content.startswith(original))
        self.assertIn('bindd = SUPER, SPACE, RusticQ App Launcher, exec, quickshell ipc', content)
        self.assertIn('bindd = SUPER, RETURN, RusticQ Open terminal, exec,', content)
        self.assertIn('bindd = SUPER, W, RusticQ Close window, killactive,', content)
        self.assertIn('rusticq-workspaces.py focus 1', content)
        self.assertIn('binddel = , XF86AudioRaiseVolume', content)
        self.assertNotIn('o.bind', content)
        self.assertNotIn('omarchy-', content)
        self.assertEqual(self.cli('verify-shortcut-backups')['count'], 1)
        self.cli('shortcut-revert', '--all')
        self.assertEqual(main.read_text(), original)

    def test_conf_personal_alias_is_skipped(self):
        main = self.hypr / 'hyprland.conf'
        main.write_text('bind = SUPER, RETURN, exec, personal-terminal\n')
        result = self.cli('apply-shortcut-defaults', '--confirm', 'APPLY RUSTICQ DEFAULTS')
        self.assertIn({'action': 'item-shell-terminal', 'key': 'SUPER + RETURN'}, result['skipped'])

    def test_lua_adapter_runs_without_any_omarchy_global(self):
        main = self.hypr / 'hyprland.lua'
        main.write_text('hl.config({})\n')
        self.cli('apply-shortcut-defaults', '--confirm', 'APPLY RUSTICQ DEFAULTS')
        self.assertIn('local o = {}', main.read_text())
        self.assertEqual(self.cli('status')['bindings_path'], str(main))
        if shutil.which('lua'):
            probe = self.top / 'probe.lua'
            probe.write_text('''local calls, binds = {}, {}
local function tree(path)
    return setmetatable({}, {__index=function(_, key) return tree(path .. "." .. key) end,
        __call=function(_, options) return {path=path, options=options} end})
end
hl={dsp=tree("dsp"),config=function() end,unbind=function() end,
    bind=function(key, action, options) binds[key]=action end,
    get_active_monitor=function() return {id=2} end,
    dispatch=function(action) calls[#calls+1]=action end}
dofile(arg[1])
assert(o==nil, "RusticQ adapter leaked a global")
binds["SUPER + code:10"]()
assert(calls[1].options.workspace=="21")
''')
            subprocess.run(['lua', str(probe), str(main)], check=True, capture_output=True)
        self.cli('shortcut-revert', '--all')
        self.assertEqual(main.read_text(), 'hl.config({})\n')

    def test_workspace_helper_routes_to_focused_monitor(self):
        mockbin = self.top / 'bin'
        mockbin.mkdir()
        log = self.top / 'dispatch.json'
        command = mockbin / 'hyprctl'
        command.write_text('#!' + sys.executable + '\nimport json,sys\nfrom pathlib import Path\n'
                           'if sys.argv[1]=="-j":print(json.dumps([{"id":2,"focused":True}]))\n'
                           'else:Path(' + repr(str(log)) + ').write_text(json.dumps(sys.argv[1:]))\n')
        command.chmod(0o700)
        self.env['PATH'] = str(mockbin) + os.pathsep + self.env['PATH']
        subprocess.run([sys.executable, str(ROOT / 'scripts/rusticq-workspaces.py'), 'focus', '1'], env=self.env, check=True)
        self.assertEqual(json.loads(log.read_text()), ['dispatch', 'workspace', '21'])


if __name__ == '__main__':
    unittest.main()
