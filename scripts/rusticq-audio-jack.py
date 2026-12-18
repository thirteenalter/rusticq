#!/usr/bin/python3 -I
"""Smart Audio Jack: read-only discovery/client and fixed-target privileged backend."""
import errno
import fcntl
import hashlib
import json
import os
from pathlib import Path
import re
import signal
import shutil
import subprocess
import sys
import time

SYS = Path('/sys/class/sound')
RUN = Path('/run/rusticq-audio-jack')
HELPER = Path('/usr/libexec/rusticq-audio-jack')
FIELDS = ('user_pin_configs', 'hints', 'init_verbs', 'modelname')


def read(path):
    return path.read_text().strip()


def pins(text):
    return {int(a, 16): int(b, 16) for a, b in (line.split() for line in text.splitlines() if line.strip())}


def hints(text):
    return {} if not text else {a.strip(): b.strip() for a, b in (line.split('=', 1) for line in text.splitlines() if '=' in line)}


def input_pins(target, microphone=False):
    match = re.fullmatch(r'hwC(\d+)D(\d+)', target)
    try:
        text = read(Path('/proc/asound') / ('card'+match[1]) / ('codec#'+match[2]))
        return [hex(int(nid,16)) for nid, block in re.findall(r'Node (0x[0-9a-f]+)(.*?)(?=\nNode |\Z)', text, re.S)
                if re.search(r'Pincap .*\bIN\b', block) and (not microphone or re.search(r'Vref caps:.*\b(?:50|80)\b', block))]
    except OSError:
        return []


def discover():
    result = []
    for path in sorted(SYS.glob('hwC*D*')):
        if not re.fullmatch(r'hwC\d+D\d+', path.name):
            continue
        try:
            real = path.resolve(strict=True)
            identity = str(real).split('/sound/')[0] + ':' + read(path/'vendor_id') + ':' + read(path/'subsystem_id') + ':' + path.name.split('D')[-1]
            state = {key: read(path/key) for key in FIELDS if (path/key).exists()}
            original = pins(read(path/'init_pin_configs'))
            effective = dict(original)
            effective.update(pins(read(path/'driver_pin_configs')))
            effective.update(pins(state.get('user_pin_configs', '')))
            result.append(dict(id=hashlib.sha256(identity.encode()).hexdigest(), name=read(path/'chip_name'), target=path.name,
                               vendor=read(path/'vendor_id'), subsystem=read(path/'subsystem_id'),
                               pins={hex(k): '0x%08x' % v for k, v in effective.items()}, state=state,
                               inputPins=input_pins(path.name), microphonePins=input_pins(path.name, True),
                               supported=all((path/k).exists() for k in (*FIELDS, 'reconfig', 'clear', 'driver_pin_configs', 'init_pin_configs')),
                               detectionDisabled=hints(state.get('hints', '')).get('jack_detect') in ('no', '0', 'false')))
        except (OSError, ValueError):
            continue
    for codec in result:
        codec['directProfile'] = known_microphone_profile(codec)
    return result


def known_microphone_profile(codec):
    # hdajackretask simple_typical_pins: Microphone, extmic_caps, 0x03a19020.
    # Only the hardware explicitly identified and requested in this project.
    if (codec.get('vendor'), codec.get('subsystem')) != ('0x10ec0897', '0x10431603'):
        return None
    if not codec.get('supported') or '0x19' not in codec.get('pins', {}) or '0x19' not in codec.get('microphonePins', []):
        return None
    return dict(codec=codec['id'], pin='0x19', config='0x03a19020', hint='no')


def validate(profile, codecs):
    if not isinstance(profile, dict) or set(profile) != {'codec', 'pin', 'config', 'hint'}:
        raise ValueError('Profile must contain codec, pin, config and hint only')
    if not isinstance(profile['codec'], str) or not re.fullmatch('[0-9a-f]{64}', profile['codec']):
        raise ValueError('Invalid codec identity')
    codec = next((c for c in codecs if c['id'] == profile['codec']), None)
    if not codec or not codec['supported']:
        raise ValueError('Selected HDA codec is unavailable or runtime reconfiguration is unsupported')
    if not isinstance(profile['pin'], str) or profile['pin'] not in codec['pins']:
        raise ValueError('Pin not found on this codec')
    if profile['pin'] not in codec.get('inputPins', []):
        raise ValueError('Codec does not report input capability for this pin')
    value = profile['config']
    if not isinstance(value, str) or not re.fullmatch(r'0x[0-9a-fA-F]{8}', value):
        raise ValueError('Enter the verified 32-bit pin configuration from hdajackretask')
    n = int(value, 16)
    if (n >> 20) & 15 != 10 or (n >> 30) & 3 == 1:
        raise ValueError('Profile must describe a connected microphone pin')
    if profile['hint'] not in ('no', 'yes'):
        raise ValueError('Jack detection hint must be yes or no')
    return codec


def snapshot(path):
    return {key: read(path/key) for key in FIELDS}


class NoHardwareChange(RuntimeError):
    """The initial codec reset was rejected before any state was changed."""


def replace_state(path, state):
    # clear is necessary to remove a user override/hint that did not exist before.
    # Rebuild all other user overrides, hints and verbs from the current snapshot.
    try:
        (path/'clear').write_text('1\n')
    except OSError as error:
        detail = 'Codec busy. Close audio applications or allow a brief WirePlumber pause and retry.' if error.errno == errno.EBUSY else 'Codec reset rejected before changes: ' + str(error)
        raise NoHardwareChange(detail) from error
    for key in FIELDS:
        for line in state[key].splitlines():
            if line.strip():
                (path/key).write_text(line + '\n')
    (path/'reconfig').write_text('1\n')
    actual = snapshot(path)
    for key in ('user_pin_configs', 'hints', 'init_verbs'):
        if sorted(actual[key].splitlines()) != sorted(state[key].splitlines()):
            raise RuntimeError('Hardware readback mismatch: ' + key)


def prepare_journal():
    RUN.mkdir(mode=0o700, exist_ok=True)
    if RUN.is_symlink() or RUN.stat().st_uid != 0 or RUN.stat().st_mode & 0o077:
        raise ValueError('Unsafe root journal directory')


def verify_effective(target, pin, expected):
    match = re.fullmatch(r'hwC(\d+)D(\d+)', target)
    text = read(Path('/proc/asound') / ('card'+match[1]) / ('codec#'+match[2]))
    blocks = {int(nid,16): block for nid, block in re.findall(r'Node (0x[0-9a-f]+)(.*?)(?=\nNode |\Z)', text, re.S)}
    default = re.search(r'Pin Default (0x[0-9a-fA-F]+)', blocks.get(pin,''))
    if not default or int(default[1],16) != expected:
        raise RuntimeError('Codec effective pin default did not match after reconfiguration')


def hint_value(value):
    value = str(value).strip().lower()
    return {'no':False, 'false':False, '0':False, 'yes':True, 'true':True, '1':True}.get(value)


def helper_current():
    if not trusted_helper():
        return False
    try:
        return HELPER.read_bytes() == Path(__file__).resolve().read_bytes()
    except OSError:
        return False


def transact(action, profile):
    codec = validate(profile, discover())
    path = (SYS/codec['target']).resolve(strict=True)
    prepare_journal()
    with (RUN/'lock').open('a') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        record = RUN/(codec['id']+'.json')
        before = snapshot(path)
        journal = json.loads(record.read_text()) if record.exists() else None
        uid = int(os.environ.get('PKEXEC_UID', os.getuid()))
        if journal and (journal['uid'] != uid or journal['profile'] != profile):
            raise ValueError('Restore the existing managed profile with its original user before changing profiles')
        if action == 'restore' and journal is None:
            return dict(applied=False, message='No RusticQ override to restore')
        pin = int(profile['pin'], 16)
        current_pins = pins(before['user_pin_configs'])
        current_hints = hints(before['hints'])
        if action == 'restore' and journal:
            original_pins = pins(journal['original']['user_pin_configs'])
            original_hints = hints(journal['original']['hints'])
            if (current_pins.get(pin) == original_pins.get(pin)
                    and hint_value(current_hints.get('jack_detect')) == hint_value(original_hints.get('jack_detect'))):
                record.unlink()
                return dict(applied=False, message='Original managed pin and hint are already active')
        if action == 'restore' and journal and (current_pins.get(pin) != int(profile['config'], 16) or hint_value(current_hints.get('jack_detect')) != hint_value(profile['hint'])):
            raise ValueError('Managed pin/hint changed externally. Refusing to overwrite; inspect diagnostics')
        target = dict(before)
        created_journal = journal is None
        if action == 'apply':
            current_pins[pin] = int(profile['config'], 16)
            current_hints['jack_detect'] = profile['hint']
            if not journal:
                journal = dict(uid=uid, profile=profile, original=before, originalEffective=codec["pins"][profile["pin"]])
                record.write_text(json.dumps(journal))
                record.chmod(0o600)
        else:
            old_pins = pins(journal['original']['user_pin_configs'])
            old_hints = hints(journal['original']['hints'])
            current_pins.pop(pin, None)
            if pin in old_pins:
                current_pins[pin] = old_pins[pin]
            current_hints.pop('jack_detect', None)
            if 'jack_detect' in old_hints:
                current_hints['jack_detect'] = old_hints['jack_detect']
        target['user_pin_configs'] = '\n'.join('0x%02x 0x%08x' % (k,v) for k,v in sorted(current_pins.items()))
        target['hints'] = '\n'.join(k+' = '+v for k,v in sorted(current_hints.items()))
        try:
            replace_state(path, target)
            verify_effective(codec['target'], pin, int(profile['config'] if action == 'apply' else journal['originalEffective'],16))
        except NoHardwareChange:
            if action == 'apply' and created_journal:
                record.unlink(missing_ok=True)
            raise
        except Exception as error:
            try:
                replace_state(path, before)
            except Exception as rollback:
                raise RuntimeError('Reconfiguration failed: %s; ROLLBACK FAILED: %s. Keep root journal and reboot for runtime reset.' % (error, rollback)) from error
            if action == 'apply' and created_journal:
                record.unlink(missing_ok=True)
            raise RuntimeError('Reconfiguration failed; previous settings restored. Device may be busy; close audio applications. ' + str(error)) from error
        if action == 'restore':
            record.unlink()
        return dict(applied=action=='apply', message='Hardware configuration verified' if action=='apply' else 'Original managed pin and hint restored')


def pactl_list(kind):
    result = subprocess.run(['pactl', '-f', 'json', 'list', kind], capture_output=True, text=True, timeout=4)
    if result.returncode:
        raise RuntimeError('PipeWire/Pulse routing unavailable: ' + result.stderr.strip()[:160])
    devices = json.loads(result.stdout)
    for device in devices:
        for port in device.get('ports', []):
            raw = port.get('availability') or port.get('available')
            port['availability'] = {'available':'yes','not available':'no','yes':'yes','no':'no'}.get(raw,'unknown')
    return devices


def classify(device):
    props = device.get('properties') or {}
    port = str(device.get('active_port') or '')
    text = (port+' '+str(props.get('device.form_factor', ''))).lower()
    bus = props.get('device.bus', '')
    if bus == 'bluetooth' or props.get('api.bluez5.address') or 'bluez' in device.get('name',''):
        return 'bluetooth'
    if 'hdmi' in text or 'hdmi' in device.get('name','').lower(): return 'hdmi'
    if 'headset' in text: return 'headset'
    if 'headphone' in text: return 'headphone'
    if bus == 'usb': return 'usb'
    if 'speaker' in text: return 'speaker'
    return 'audio'


def status():
    value = dict(codecs=discover(), helper=trusted_helper(), helperCurrent=helper_current(), routingAvailable=False, sinks=[], sources=[], error='')
    try:
        value.update(sinks=pactl_list('sinks'), sources=pactl_list('sources'), routingAvailable=True)
    except (OSError, ValueError, RuntimeError, subprocess.TimeoutExpired) as error:
        value['error'] = str(error)
    for device in value['sinks'] + value['sources']:
        device['kind'] = classify(device)
    return value


def trusted_helper():
    try:
        return HELPER.is_file() and all(not p.is_symlink() and p.stat().st_uid == 0 and not p.stat().st_mode & 0o022 for p in (HELPER, *HELPER.parents))
    except OSError:
        return False


def emit(value):
    print(json.dumps(value), flush=True)


def install_helper():
    """Explicit desktop-user setup via root-owned install, never root home Python."""
    source = Path(__file__).resolve()
    policy = source.parents[1]/'packaging/polkit/org.rusticq.audio-jack.policy'
    if not policy.is_file():
        raise ValueError('The bundled PolicyKit policy is missing; use the full source tree')
    for mode, origin, destination in (
            ('755', source, HELPER),
            ('644', policy, Path('/usr/share/polkit-1/actions/org.rusticq.audio-jack.policy'))):
        subprocess.run(['pkexec', '/usr/bin/install', '-D', '-o', 'root', '-g', 'root',
                        '-m', mode, '--', str(origin), str(destination)], check=True, timeout=120)
    if not trusted_helper():
        raise ValueError('Installed helper ownership/permissions could not be verified')


def main():
    action = sys.argv[1] if len(sys.argv)==2 else ''
    if action == 'status':
        emit(dict(ok=True, result=status()));return
    if action == 'headphone':
        for sink in pactl_list('sinks'):
            for port in sink.get('ports', []):
                if re.search('headphone|headset', port.get('name','')) and (port.get('availability') or port.get('available')) == 'yes':
                    subprocess.run(['pactl','set-sink-port',str(int(sink['index'])),port['name']],check=True,timeout=5)
                    subprocess.run(['pactl','set-default-sink',str(int(sink['index']))],check=True,timeout=5)
                    emit(dict(ok=True,result=dict(message='Headphone output selected; input choice preserved')));return
        raise ValueError('No available headphone port reported; use Advanced output selection')
    if action == 'watch':
        emit(dict(ok=True, result=status()))
        if not shutil.which('pactl'): return
        signal.signal(signal.SIGTERM, lambda signum, frame: sys.exit(0))
        process = subprocess.Popen(['pactl', 'subscribe'], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
        try:
            for line in process.stdout:
                if any(word in line for word in ('sink','source','card','server')):
                    time.sleep(.15)
                    emit(dict(ok=True, result=status()))
        finally:
            process.terminate();process.wait(timeout=3)
        return
    if action not in ('apply','restore','client-apply','client-restore','client-apply-paused','client-restore-paused','client-apply-install','client-apply-install-paused'):
        raise ValueError('Unsupported operation')
    payload = sys.stdin.readline(4097)
    if len(payload)>4096: raise ValueError('Profile too large')
    profile = json.loads(payload)
    validate(profile, discover())
    if action.startswith('client-'):
        setup = '-install' in action
        if setup and not helper_current(): install_helper()
        if not trusted_helper(): raise ValueError('Install the root-owned Smart Audio Jack helper first')
        paused = action.endswith('-paused')
        operation = action[7:].removesuffix('-paused').removesuffix('-install')
        active = False
        if paused:
            active = subprocess.run(['systemctl','--user','is-active','--quiet','wireplumber.service'], timeout=5).returncode == 0
        try:
            if active:
                subprocess.run(['systemctl','--user','stop','wireplumber.service'],check=True,timeout=15)
            result = subprocess.run(['pkexec', str(HELPER), operation], input=payload, text=True, capture_output=True, timeout=120)
        finally:
            if active:
                subprocess.run(['systemctl','--user','start','wireplumber.service'],check=True,timeout=15)
        if result.returncode:
            try:
                error = json.loads(result.stdout)['error']
            except (ValueError, KeyError):
                error = 'Authorization cancelled or helper failed: ' + result.stderr.strip()[:200]
            raise RuntimeError(error)
        print(result.stdout, end='');return
    if os.geteuid()!=0 or not trusted_helper() or Path(__file__).resolve()!=HELPER:
        raise PermissionError('Hardware operations require the installed root-owned helper through PolicyKit')
    emit(dict(ok=True,result=transact(action,profile)))


if __name__=='__main__':
    try: main()
    except Exception as error:
        emit(dict(ok=False,error=str(error)));sys.exit(1)
