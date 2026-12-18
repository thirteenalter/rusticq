#!/usr/bin/env python3
"""RusticQ-owned recording lifecycle over standard Linux capture tools."""
import json
import os
from pathlib import Path
import re
import shutil
import signal
import subprocess
import sys
import time

RUNTIME = Path(os.environ.get('XDG_RUNTIME_DIR', f'/run/user/{os.getuid()}')) / 'rusticq-recorder'
STATE = RUNTIME / 'active.json'
VIDEOS = Path(os.environ.get('RUSTICQ_RECORDING_DIR') or os.environ.get('XDG_VIDEOS_DIR', str(Path.home() / 'Videos'))).expanduser() / 'RusticQ'


def reply(ok, message, **data):
    print(json.dumps({'ok': ok, 'message': message, **data}, ensure_ascii=False))
    return 0 if ok else 1


def running():
    try:
        data = json.loads(STATE.read_text())
        pid = int(data['pid'])
        if pid <= 1:
            return None
        cmdline = Path(f'/proc/{pid}/cmdline').read_bytes().replace(b'\0', b' ').decode(errors='replace')
        if not any(name in cmdline for name in ('gpu-screen-recorder', 'wf-recorder')) or str(data.get('file', '')) not in cmdline:
            return None
        os.kill(pid, 0)
        return data
    except (OSError, ValueError, KeyError, PermissionError):
        return None


def notify(title, message):
    if shutil.which('notify-send'):
        subprocess.Popen(['notify-send', '-a', 'RusticQ', title, message],
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def focused_output():
    if not shutil.which('hyprctl') or not os.environ.get('HYPRLAND_INSTANCE_SIGNATURE'):
        return None
    try:
        result = subprocess.run(['hyprctl', '-j', 'monitors'], capture_output=True, text=True, timeout=3)
        monitors = json.loads(result.stdout) if result.returncode == 0 else []
        monitor = next((item for item in monitors if item.get('focused')), None)
        if not monitor:
            return None
        width, height = int(monitor['width']), int(monitor['height'])
        if int(monitor.get('transform', 0)) % 2:
            width, height = height, width
        scale = max(0.1, float(monitor.get('scale', 1)))
        geometry = f"{int(monitor['x'])},{int(monitor['y'])} {round(width / scale)}x{round(height / scale)}"
        return monitor['name'], geometry
    except (OSError, ValueError, KeyError, StopIteration, subprocess.TimeoutExpired):
        return None


def select_target(mode):
    monitor = focused_output() if mode in ('start-screen', 'start-audio') else None
    if monitor:
        return monitor
    if not shutil.which('slurp'):
        raise RuntimeError('Slurp is required to select a screen or region.')
    command = ['slurp', '-o'] if mode in ('start-screen', 'start-audio') else ['slurp']
    selection = subprocess.run(command, capture_output=True, text=True, timeout=120)
    geometry = selection.stdout.strip()
    match = re.fullmatch(r'(-?\d+),(-?\d+)\s+(\d+)x(\d+)', geometry)
    if selection.returncode or not match or int(match[3]) < 1 or int(match[4]) < 1:
        raise RuntimeError('Selection cancelled; no recording started.')
    x, y, width, height = match.groups()
    return f'{width}x{height}+{x}+{y}', geometry


def recorder_command(backend, target, geometry, filename, audio):
    if backend == 'gpu-screen-recorder':
        command = [backend, '-w', target, '-f', '60', '-k', 'auto', '-fm', 'cfr',
                   '-fallback-cpu-encoding', 'yes', '-o', str(filename)]
        if audio:
            command += ['-a', 'default_output', '-ac', 'aac']
        return command
    command = [backend, '-g', geometry, '-f', str(filename), '-r', '30']
    if audio:
        command.append('--audio')
    return command


def start(mode):
    if running():
        return reply(False, 'A RusticQ recording is already running.')
    preferred = os.environ.get('RUSTICQ_RECORDING_BACKEND', 'auto')
    choices = ['gpu-screen-recorder', 'wf-recorder'] if preferred == 'auto' else [preferred]
    choices = [name for name in choices if name in ('gpu-screen-recorder', 'wf-recorder') and shutil.which(name)]
    if not choices:
        return reply(False, 'Install gpu-screen-recorder or wf-recorder from RusticQ dependencies.')
    try:
        target, geometry = select_target(mode)
    except (RuntimeError, OSError, subprocess.TimeoutExpired) as error:
        return reply(False, str(error))
    VIDEOS.mkdir(parents=True, exist_ok=True)
    RUNTIME.mkdir(mode=0o700, parents=True, exist_ok=True)
    filename = VIDEOS / ('rusticq-' + time.strftime('%Y%m%d-%H%M%S') + '-' + str(os.getpid()) + '.mp4')
    log = RUNTIME / 'recorder.log'
    for backend in choices:
        command = recorder_command(backend, target, geometry, filename, mode == 'start-audio')
        with log.open('ab') as stream:
            proc = subprocess.Popen(command, stdout=stream, stderr=stream, stdin=subprocess.DEVNULL,
                                    start_new_session=True, close_fds=True)
        time.sleep(0.5)
        if proc.poll() is not None:
            continue
        STATE.write_text(json.dumps({'pid': proc.pid, 'file': str(filename), 'started': time.time(), 'backend': backend}))
        STATE.chmod(0o600)
        notify('RusticQ recording started', 'Use Share → Stop recording when finished.')
        return reply(True, 'Recording started.', active=True, file=str(filename), backend=backend)
    return reply(False, 'Recording backends could not start. See ' + str(log), active=False)


def finalize(filename):
    if not shutil.which('ffmpeg') or not filename.is_file() or filename.stat().st_size == 0:
        return
    temporary = filename.with_name(filename.stem + '.finalize-' + str(os.getpid()) + '.mp4')
    try:
        result = subprocess.run(['ffmpeg', '-nostdin', '-y', '-i', str(filename), '-c', 'copy',
                                 '-movflags', '+faststart', str(temporary)],
                                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=90)
        if result.returncode == 0 and temporary.is_file():
            os.replace(temporary, filename)
    except (OSError, subprocess.TimeoutExpired):
        pass  # The original, finalized-by-recorder MP4 remains available.
    finally:
        temporary.unlink(missing_ok=True)


def stop():
    data = running()
    if not data:
        STATE.unlink(missing_ok=True)
        return reply(False, 'No active RusticQ recording.')
    try:
        os.kill(int(data['pid']), signal.SIGINT)
    except ProcessLookupError:
        pass
    for _ in range(50):
        if not running():
            break
        time.sleep(0.1)
    if running():
        return reply(False, 'Recorder is still saving. Try Stop again.', active=True, file=data['file'])
    STATE.unlink(missing_ok=True)
    finalize(Path(data['file']))
    notify('RusticQ recording saved', data['file'])
    return reply(True, 'Recording saved.', active=False, file=data['file'], backend=data.get('backend', 'wf-recorder'))


def status():
    data = running()
    if not data:
        STATE.unlink(missing_ok=True)
    return reply(True, 'Recording in progress' if data else 'Not recording',
                 active=bool(data), file=data['file'] if data else '', backend=data.get('backend', 'wf-recorder') if data else '')


def portal_check():
    states = {}
    for service in ('xdg-desktop-portal.service', 'xdg-desktop-portal-hyprland.service'):
        try:
            result = subprocess.run(['systemctl', '--user', 'is-active', service],
                                    capture_output=True, text=True, timeout=3)
            states[service] = result.stdout.strip() or 'unknown'
        except (OSError, subprocess.TimeoutExpired):
            states[service] = 'unavailable'
    good = all(value == 'active' for value in states.values())
    return reply(True, 'Screen sharing portal ready.' if good else 'Check the Hyprland desktop portal services.',
                 portal=states, ready=good)


def main():
    mode = sys.argv[1] if len(sys.argv) > 1 else ''
    if mode in ('start-screen', 'start-region', 'start-audio'):
        return start(mode)
    if mode == 'stop':
        return stop()
    if mode == 'status':
        return status()
    if mode == 'toggle':
        return stop() if running() else start('start-screen')
    if mode == 'folder':
        VIDEOS.mkdir(parents=True, exist_ok=True)
        subprocess.Popen(['sh', str(Path(__file__).with_name('rustiq-menu-action.sh')), 'file-folder', str(VIDEOS)],
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        return reply(True, str(VIDEOS))
    if mode == 'portal-check':
        return portal_check()
    return reply(False, 'Usage: rustiq-record.py start-screen|start-region|start-audio|toggle|stop|status|folder|portal-check')


if __name__ == '__main__':
    sys.exit(main())
