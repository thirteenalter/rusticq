#!/usr/bin/env python3
"""Install the Muse overlay into an existing RusticQ Quickshell directory."""
import argparse, hashlib, json, shutil, sys
from pathlib import Path
from datetime import datetime

HERE = Path(__file__).resolve().parent

def digest(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()

def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('target', type=Path, help='RusticQ folder containing shell.qml and assets/')
    p.add_argument('--assets-only', action='store_true', help='Skip QML changes; existing asset paths still work')
    p.add_argument('--dry-run', action='store_true', help='Check and list changes without writing')
    p.add_argument('--restore', type=Path, metavar='BACKUP', help='Restore files using a backup created by this script')
    a = p.parse_args()
    target = a.target.expanduser().resolve()
    if not (target/'shell.qml').is_file() or not (target/'components/RusticQIcon.qml').is_file() or not (target/'assets').is_dir():
        p.error('Target must be the RusticQ configuration root (shell.qml, components/, assets/).')
    if a.restore:
        backup = a.restore.expanduser().resolve()
        manifest = json.loads((backup/'manifest.json').read_text())
        if manifest['target'] != str(target): p.error('Backup belongs to another target.')
        for rec in manifest['files']:
            rel=Path(rec['path']); dest=target/rel
            if rel.is_absolute() or '..' in rel.parts: p.error('Invalid backup path')
            if not dest.is_file() or digest(dest) != rec['installed']:
                p.error(f'File changed since installation: {rel}. Restore manually to preserve your edits.')
            if rec['existed'] and not (backup/'files'/rel).is_file(): p.error(f'Missing backup file: {rel}')
        for rec in manifest['files']:
            rel=Path(rec['path']); dest=target/rel
            print('Restore' if rec['existed'] else 'Remove', rel)
            if not a.dry_run:
                if rec['existed']: shutil.copy2(backup/'files'/rel,dest)
                else: dest.unlink()
        return
    checks=json.loads((HERE/'qml-checksums.json').read_text())
    if not a.assets_only:
        for rel, hashes in checks.items():
            dest=target/rel
            if not dest.is_file() or digest(dest) not in hashes:
                p.error(f'QML differs from the supplied snapshot: {rel}. No files written. Use --assets-only or merge the QML changes manually.')
    files=[]
    for f in sorted((HERE/'overlay').rglob('*')):
        if not f.is_file(): continue
        rel=f.relative_to(HERE/'overlay')
        if a.assets_only and rel.parts[0]!='assets': continue
        dest=target/rel
        # Refuse symlinks outside the config tree and files that are not regular files.
        if not dest.resolve().is_relative_to(target) or dest.is_symlink() or (dest.exists() and not dest.is_file()):
            p.error(f'Unsafe destination: {dest}')
        if dest.is_file() and digest(dest)==digest(f): continue
        files.append((f,rel,dest))
        print('Replace' if dest.exists() else 'Add    ',rel)
    if not files: print('Already installed.'); return
    print(f'{len(files)} files to install.')
    if a.dry_run: return
    backup=target.parent/(target.name+'-muse-backup-'+datetime.now().strftime('%Y%m%d-%H%M%S-%f'))
    backup.mkdir()
    records=[]
    # Save all original files before making changes.
    for f,rel,dest in files:
        existed=dest.exists()
        if existed:
            b=backup/'files'/rel; b.parent.mkdir(parents=True,exist_ok=True); shutil.copy2(dest,b)
        records.append({'path':rel.as_posix(),'existed':existed,'installed':digest(f)})
    (backup/'manifest.json').write_text(json.dumps({'target':str(target),'files':records},indent=2)+'\n')
    done=[]
    try:
        for f,rel,dest in files:
            dest.parent.mkdir(parents=True,exist_ok=True)
            done.append((rel,dest)); shutil.copy2(f,dest)
    except Exception:
        for rel,dest in reversed(done):
            b=backup/'files'/rel
            if b.is_file(): shutil.copy2(b,dest)
            elif dest.exists(): dest.unlink()
        raise
    print('Installed. Backup:',backup)
    print('Reload or restart RusticQ using your normal workflow.')
    print('Rollback: python3 install.py',repr(str(target)),'--restore',repr(str(backup)))

if __name__=='__main__':
    main()
