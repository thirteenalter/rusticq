#!/usr/bin/env python3
"""Install a checksum-pinned standalone desktop tool under RusticQ's data tree."""
import argparse
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import shlex
import shutil
import subprocess
import tarfile
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def extract_checked(archive, destination):
    with tarfile.open(archive, 'r:gz') as stream:
        members = stream.getmembers()
        if len(members) > 8000 or sum(member.size for member in members) > 200_000_000:
            raise ValueError('Tool source archive exceeds size limits')
        for member in members:
            path = Path(member.name)
            if path.is_absolute() or '..' in path.parts or not (member.isfile() or member.isdir()):
                raise ValueError('Unsafe source archive member: ' + member.name)
        stream.extractall(destination, filter='data')
    folders = [path for path in destination.iterdir() if path.is_dir()]
    if len(folders) != 1 or not (folders[0] / 'CMakeLists.txt').is_file():
        raise ValueError('Expected one complete CMake source tree')
    return folders[0]


def install(entry):
    source = entry['source']
    home = Path.home()
    data = Path(os.environ.get('XDG_DATA_HOME') or home / '.local/share')
    tools = data / 'rusticq/tools'
    target = tools / (entry['package'] + '-' + source['version'])
    launcher = home / '.local/bin' / entry['commands'][0]
    marker = '# RusticQ managed tool'
    if launcher.is_symlink() or (launcher.exists() and marker not in launcher.read_text()[:100]):
        raise ValueError('Existing unmanaged tool launcher: ' + str(launcher))
    receipt = target / 'rusticq-source.json'
    expected = {'tool': entry['id'], 'version': source['version'], 'sha256': source['sha256']}
    if target.exists() and (not receipt.is_file() or json.loads(receipt.read_text()) != expected):
        raise ValueError('Unrecognized tool directory; preserve it before retrying: ' + str(target))
    if not target.exists():
        tools.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(prefix='.build-' + entry['package'] + '-', dir=tools) as temporary:
            work = Path(temporary)
            archive = work / 'source.tar.gz'
            subprocess.run(['curl', '--fail', '--location', '--silent', '--show-error', '--proto', '=https',
                            '--proto-redir', '=https', '--max-time', '120', '--max-filesize', '50000000',
                            source['url'], '--output', str(archive)], check=True)
            if hashlib.sha256(archive.read_bytes()).hexdigest() != source['sha256']:
                raise ValueError('Tool source SHA-256 mismatch: ' + entry['id'])
            unpacked = work / 'unpacked'
            unpacked.mkdir()
            project = extract_checked(archive, unpacked)
            build = work / 'build'
            subprocess.run(['cmake', '-S', str(project), '-B', str(build), '-G', 'Ninja',
                            '-DCMAKE_BUILD_TYPE=Release', '-DBUILD_TESTING=OFF', '-DCMAKE_INSTALL_PREFIX=' + str(target)], check=True)
            subprocess.run(['cmake', '--build', str(build), '--target', entry['commands'][0],
                            '--parallel', str(min(4, os.cpu_count() or 1))], check=True)
            try:
                subprocess.run(['cmake', '--install', str(build)], check=True)
                (target / 'rusticq-source.json').write_text(json.dumps(expected))
            except Exception:
                if target.is_dir() and not target.is_symlink():
                    shutil.rmtree(target)
                raise
    executable = target / 'bin' / entry['commands'][0]
    if not executable.is_file():
        raise ValueError('Tool build did not install its executable: ' + str(executable))
    launcher.parent.mkdir(parents=True, exist_ok=True)
    temporary_launcher = launcher.with_name('.' + launcher.name + '.rusticq-' + str(os.getpid()))
    temporary_launcher.write_text('#!/bin/sh\n' + marker + '\nexec ' + shlex.quote(str(executable)) + ' "$@"\n')
    temporary_launcher.chmod(0o755)
    os.replace(temporary_launcher, launcher)
    print(entry['name'] + ' installed independently under ' + str(target))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('dependency')
    args = parser.parse_args()
    spec = importlib.util.spec_from_file_location('rusticq_dependencies', ROOT / 'scripts/rusticq-dependencies.py')
    dependencies = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(dependencies)
    entry = dependencies.catalogue().get(args.dependency)
    if not entry or not entry.get('source'):
        raise ValueError('Unknown standalone tool source')
    install(entry)


if __name__ == '__main__':
    try:
        main()
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        raise SystemExit(str(error))
