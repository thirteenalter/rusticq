#!/usr/bin/env python3
"""Checksum/source extraction and real tiny CMake build; no network or sudo."""
import hashlib
import importlib.util
import io
import json
import os
from pathlib import Path
import shutil
import tarfile
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('rusticq_tool_sources', ROOT / 'scripts/rusticq-tool-sources.py')
sources = importlib.util.module_from_spec(spec)
spec.loader.exec_module(sources)


class ToolSources(unittest.TestCase):
    def test_unsafe_archive_is_rejected(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            archive = root / 'unsafe.tar.gz'
            with tarfile.open(archive, 'w:gz') as stream:
                entry = tarfile.TarInfo('../outside')
                entry.size = 4
                stream.addfile(entry, io.BytesIO(b'bad!'))
            with self.assertRaisesRegex(ValueError, 'Unsafe'):
                sources.extract_checked(archive, root / 'unpacked')
            self.assertFalse((root.parent / 'outside').exists())

    @unittest.skipUnless(all(shutil.which(tool) for tool in ('cmake', 'ninja', 'cc')), 'native CMake toolchain unavailable')
    def test_pinned_source_build_installs_privately_and_keeps_a_receipt(self):
        with tempfile.TemporaryDirectory(prefix='rusticq-source-test-') as folder:
            root = Path(folder)
            project = root / 'fixture-1.0.0'
            project.mkdir()
            (project / 'CMakeLists.txt').write_text('cmake_minimum_required(VERSION 3.21)\nproject(fixture C)\nadd_executable(fixture main.c)\ninstall(TARGETS fixture RUNTIME DESTINATION bin)\n')
            (project / 'main.c').write_text('int main(void) {return 0;}\n')
            archive = root / 'fixture.tar.gz'
            with tarfile.open(archive, 'w:gz') as stream:
                stream.add(project, arcname=project.name)
            entry = {'id':'fixture','name':'Fixture','package':'fixture','commands':['fixture'],
                     'source':{'version':'1.0.0','url':'https://example.invalid/fixture.tar.gz',
                               'sha256':hashlib.sha256(archive.read_bytes()).hexdigest()}}
            real_run = sources.subprocess.run
            def run(command, **kwargs):
                if command[0] == 'curl':
                    shutil.copyfile(archive, command[command.index('--output') + 1])
                    return None
                return real_run(command, **kwargs)
            home = root / 'home'
            with patch.dict(os.environ, HOME=str(home), XDG_DATA_HOME=str(home / 'data')), patch.object(sources.subprocess, 'run', side_effect=run):
                sources.install(entry)
                executable = home / '.local/bin/fixture'
                self.assertEqual(real_run([str(executable)]).returncode, 0)
                receipt = home / 'data/rusticq/tools/fixture-1.0.0/rusticq-source.json'
                self.assertEqual(json.loads(receipt.read_text())['sha256'], entry['source']['sha256'])
                sources.install(entry)


if __name__ == '__main__':
    unittest.main()
