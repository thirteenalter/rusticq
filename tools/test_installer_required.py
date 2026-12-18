#!/usr/bin/env python3
"""Run the real installer against tiny source and fake package/runtime commands."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
MOCK = '''import json,os,pathlib,subprocess,sys
name=pathlib.Path(sys.argv[0]).name;args=sys.argv[1:]
db=pathlib.Path(os.environ['RUSTICQ_PACKAGE_DB'])
installed=json.loads(db.read_text()) if db.exists() else []
if name=='id':print('1000');sys.exit(0)
with open(os.environ['RUSTICQ_INSTALL_LOG'],'a') as stream:stream.write(json.dumps([name,*args])+'\\n')
if name=='sudo':sys.exit(subprocess.run(args).returncode)
if name=='pacman':
    if args[0]=='-T':sys.exit(0 if args[-1].split('>=')[0] in installed else 1)
    installed.extend(args[args.index('--')+1:]);db.write_text(json.dumps(sorted(set(installed))))
if name=='qs':print('Quickshell '+os.environ.get('RUSTICQ_TEST_QS_VERSION','0.3.2'))
'''


class RequiredInstaller(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix='rusticq-required-install-')
        self.addCleanup(temporary.cleanup)
        self.top = Path(temporary.name)
        self.source = self.top / 'source'
        for folder in ('scripts', 'config', 'assets', 'desktop'):
            (self.source / folder).mkdir(parents=True)
        (self.source / 'shell.qml').write_text('import Quickshell\nShellRoot {}\n')
        for relative in ('scripts/rusticq-dependencies.py', 'config/dependencies.json',
                         'scripts/rusticq-tool-sources.py',
                         'desktop/org.rusticq.HyprlandSettings.desktop', 'assets/rusticq-app-icon.svg', 'assets/rusticq-hypr-settings.svg'):
            shutil.copy2(ROOT / relative, self.source / relative)
        installer = (ROOT / 'scripts/install.sh').read_text()
        # Ubuntu CI has no Arch marker. Simulate only that distro precondition;
        # package decisions, version checks, staging and install remain real.
        if not Path('/etc/arch-release').exists():
            installer = installer.replace('[[ -e /etc/arch-release ]]', '[[ -e "$RUSTICQ_TEST_ARCH_MARKER" ]]')
        (self.source / 'scripts/install.sh').write_text(installer)
        (self.top / 'arch-release').touch()
        mockbin = self.top / 'bin'
        mockbin.mkdir()
        for name in ('id', 'sudo', 'pacman', 'qs', 'omarchy', 'omarchy-launch-files',
                     'omarchy-capture-screenshot', 'omarchy-capture-screenrecording', 'folio', 'omasnap',
                     'gpu-screen-recorder', 'ffmpeg', 'ffprobe'):
            executable = mockbin / name
            executable.write_text('#!' + sys.executable + '\n' + MOCK)
            executable.chmod(0o700)
        self.home = self.top / 'home'
        self.home.mkdir()
        self.log = self.top / 'commands.jsonl'
        self.env = dict(os.environ, HOME=str(self.home), XDG_DATA_HOME=str(self.home / '.local/share'),
                        XDG_STATE_HOME=str(self.home / '.local/state'), PATH=str(mockbin) + os.pathsep + os.environ['PATH'],
                        OMARCHY_PATH=str(self.top / 'omarchy'), RUSTICQ_PACKAGE_DB=str(self.top / 'packages.json'),
                        RUSTICQ_INSTALL_LOG=str(self.log), RUSTICQ_TEST_ARCH_MARKER=str(self.top / 'arch-release'))

    def install(self, *args, ok=True):
        completed = subprocess.run(['bash', str(self.source / 'scripts/install.sh'), *args], env=self.env,
                                   capture_output=True, text=True, timeout=30)
        self.assertEqual(completed.returncode == 0, ok, completed.stdout + completed.stderr)
        return completed

    def test_default_install_prepares_omarchy_core_before_copying_source(self):
        completed = self.install()
        self.assertIn('Required dependencies verified', completed.stdout)
        self.assertTrue((self.home / '.local/share/rusticq/source/shell.qml').is_file())
        self.assertTrue((self.home / '.local/bin/rusticq').is_file())
        packages = json.loads((self.top / 'packages.json').read_text())
        for package in ('quickshell', 'gpu-screen-recorder', 'ffmpeg', 'networkmanager', 'slurp'):
            self.assertIn(package, packages)
        commands = [json.loads(line) for line in self.log.read_text().splitlines()]
        self.assertLess(commands.index(['omarchy', 'update']),
                        next(i for i, command in enumerate(commands) if command[:2] == ['pacman', '-S']))
        self.assertTrue(all('--noconfirm' not in command for command in commands))

    def test_deps_only_does_not_create_source_launcher_or_backups(self):
        self.install('--deps-only')
        self.assertFalse((self.home / '.local/share/rusticq/source').exists())
        self.assertFalse((self.home / '.local/bin/rusticq').exists())
        self.assertFalse((self.home / '.local/state/rusticq/setup-backups').exists())

    def test_incompatible_runtime_stops_before_changing_previous_source(self):
        previous = self.home / '.local/share/rusticq/source'
        previous.mkdir(parents=True)
        (previous / 'shell.qml').write_text('previous source')
        self.env['RUSTICQ_TEST_QS_VERSION'] = '0.3.0'
        result = self.install(ok=False)
        self.assertIn('too old', result.stdout)
        self.assertEqual((previous / 'shell.qml').read_text(), 'previous source')
        self.assertFalse((self.home / '.local/bin/rusticq').exists())


if __name__ == '__main__':
    unittest.main()
