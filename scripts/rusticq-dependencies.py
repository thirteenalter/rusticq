#!/usr/bin/env python3
"""Read-only dependency inventory and opt-in graphical Polkit installation."""
import argparse
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

MANIFEST = Path(__file__).resolve().parent.parent / "config" / "dependencies.json"


def catalogue():
    data = json.loads(MANIFEST.read_text(encoding="utf-8"))
    result = {}
    for group in ("core", "optional"):
        for item in data[group]:
            if not re.fullmatch(r"[a-z][a-z0-9-]{0,50}", item["id"]):
                raise RuntimeError("Invalid dependency identifier in manifest")
            if not re.fullmatch(r"[a-z][a-z0-9@._+-]{0,90}", item["package"]):
                raise RuntimeError("Invalid pacman package in manifest")
            if item["id"] in result:
                raise RuntimeError("Duplicate dependency identifier")
            if 'minimumVersion' in item and not re.fullmatch(r'\d+\.\d+\.\d+', item['minimumVersion']):
                raise RuntimeError("Invalid dependency minimum version")
            source = item.get('source')
            if source:
                if not re.fullmatch(r'\d+\.\d+\.\d+', source['version']) or not re.fullmatch(r'[a-f0-9]{64}', source['sha256']):
                    raise RuntimeError('Invalid pinned tool source')
                if not source['url'].startswith('https://github.com/omacom/'):
                    raise RuntimeError('Unrecognized tool source origin')
                if any(not re.fullmatch(r'[a-z][a-z0-9@._+-]{0,90}', package) for package in source['packages']):
                    raise RuntimeError('Invalid source-build dependency')
            result[item["id"]] = {**item, "group": group}
    return result


def is_installed(package):
    if not shutil.which("pacman"):
        return False
    # deptest respects virtual providers (e.g. quickshell-git providing quickshell).
    # -Qq would incorrectly call those compatible installations missing.
    result = subprocess.run(["pacman", "-T", "--", package],
                            text=True, capture_output=True, check=False, timeout=8)
    return result.returncode == 0


def requirement(entry):
    return entry['package'] + ('>=' + entry['minimumVersion'] if entry.get('minimumVersion') else '')


def dependency_ready(entry):
    # Standalone applications may be installed user-locally from pinned source.
    if entry.get('source') and entry.get('commands') and all(shutil.which(command) for command in entry['commands']):
        return True
    return is_installed(requirement(entry))


def package_available(package):
    result = subprocess.run(['pacman', '-Si', '--', package], capture_output=True, text=True, timeout=8)
    return result.returncode == 0


def required_install_plan():
    packages, sources = set(), []
    for entry in catalogue().values():
        if entry['group'] != 'core' or dependency_ready(entry):
            continue
        if entry.get('source') and not package_available(entry['package']):
            sources.append(entry['id'])
            packages.update(package for package in entry['source']['packages'] if not is_installed(package))
        else:
            packages.add(entry['package'])
    return {'packages': sorted(packages), 'sources': sources}


def install_source_core():
    for dep_id in required_install_plan()['sources']:
        subprocess.run([sys.executable, str(Path(__file__).with_name('rusticq-tool-sources.py')), dep_id], check=True)


def verify_core():
    entries = catalogue()
    missing = [requirement(entry) for entry in entries.values()
               if entry['group'] == 'core' and not dependency_ready(entry)]
    if missing:
        raise RuntimeError('Required packages are still missing: ' + ', '.join(missing))
    missing_commands = [command for entry in entries.values() if entry['group'] == 'core'
                        for command in entry.get('commands', []) if not shutil.which(command)]
    if missing_commands:
        raise RuntimeError('Required desktop tools are not on PATH: ' + ', '.join(missing_commands))
    runtime = shutil.which('qs') or shutil.which('quickshell')
    if not runtime:
        raise RuntimeError('Quickshell package is present, but qs/quickshell is not on PATH.')
    result = subprocess.run([runtime, '--version'], capture_output=True, text=True, timeout=8)
    match = re.search(r'\b(\d+)\.(\d+)\.(\d+)\b', result.stdout + result.stderr)
    minimum = entries['quickshell']['minimumVersion']
    if result.returncode or not match:
        raise RuntimeError('Cannot verify the Quickshell runtime version; source installation stopped.')
    installed = tuple(map(int, match.groups()))
    if installed < tuple(map(int, minimum.split('.'))):
        raise RuntimeError('Quickshell ' + '.'.join(match.groups()) + ' on PATH is too old; RusticQ requires ' + minimum + '+.')
    return {'ok': True, 'quickshell': '.'.join(match.groups()), 'minimum': minimum,
            'message': 'Required dependencies verified; Quickshell ' + '.'.join(match.groups()) + ' (minimum ' + minimum + ').'}


def status():
    items = []
    for entry in catalogue().values():
        items.append({**entry, "installed": dependency_ready(entry)})
    return {"ok": True, "arch": bool(shutil.which("pacman")), "profile": "rusticq-default", "items": items,
            "missing_core": sum(1 for it in items if it["group"] == "core" and not it["installed"]),
            "missing_optional": sum(1 for it in items if it["group"] == "optional" and not it["installed"])}


def gui_manage(dep_id, action, confirmation):
    entry = catalogue().get(dep_id)
    if entry is None:
        raise ValueError('Unknown dependency ID')
    if action not in ('install', 'remove'):
        raise ValueError('Unsupported GUI action')
    if action == 'remove' and entry['group'] != 'optional':
        raise ValueError('Core RusticQ dependencies cannot be removed from Integration')
    if confirmation != action.upper() + ' ' + dep_id:
        raise ValueError('Exact ' + action.upper() + ' <id> confirmation required')
    if dependency_ready(entry) == (action == 'install'):
        return {'ok': True, 'message': entry['name'] + ' is already in the requested state.'}
    if entry.get('source') and not package_available(entry['package']):
        raise ValueError('This tool uses the RusticQ source installer on this system. Run bash scripts/install.sh --deps-only.')
    # Single policy for both package and dependency installs; no duplicate sudo
    # paths or terminal launchers.
    import importlib.util
    helper = Path(__file__).with_name('rustiq-package-manager.py')
    spec = importlib.util.spec_from_file_location('rusticq_package_ops', helper)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod.graphical_transaction(action, entry['package'])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["status", "core-packages", "missing-core", "install-plan", "install-source-core", "verify-core", "gui"])
    parser.add_argument("dependency", nargs="?")
    parser.add_argument("--operation", choices=["install", "remove"], default="install")
    parser.add_argument("--confirm", default="")
    args = parser.parse_args()
    try:
        if args.action == "status":
            print(json.dumps(status(), ensure_ascii=False))
        elif args.action == "core-packages":
            for item in catalogue().values():
                if item["group"] == "core":
                    print(item["package"])
        elif args.action == "missing-core":
            for package in required_install_plan()['packages']:
                print(package)
        elif args.action == "install-plan":
            print(json.dumps(required_install_plan()))
        elif args.action == "install-source-core":
            install_source_core()
        elif args.action == "verify-core":
            print(verify_core()['message'])
        elif args.action == "gui":
            print(json.dumps(gui_manage(args.dependency, args.operation, args.confirm), ensure_ascii=False))
    except (ValueError, RuntimeError, OSError, subprocess.SubprocessError) as exc:
        print(json.dumps({"ok": False, "message": str(exc)}))
        sys.exit(1)


if __name__ == "__main__":
    main()
