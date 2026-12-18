#!/usr/bin/env python3
"""RusticQ tools work with Omarchy unavailable; no real desktop capture."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
MOCK = '''import json,os,pathlib,signal,sys,time
name=pathlib.Path(sys.argv[0]).name;args=sys.argv[1:]
with open(os.environ['RUSTICQ_TOOL_LOG'],'a') as stream:
    stream.write(json.dumps({'program':name,'args':args,'screenshots':os.environ.get('OMASNAP_SCREENSHOT_DIR')})+'\\n')
if name=='omarchy':sys.exit(99)
if name=='slurp':print('0,0 1280x720')
if name=='hyprctl':print(json.dumps([{'id':2,'name':'DP-2','focused':True,'width':2560,'height':1440,'scale':1.5,'x':0,'y':0}]))
if name in ('gpu-screen-recorder','wf-recorder'):
    if name=='gpu-screen-recorder' and os.environ.get('RUSTICQ_FAIL_GPU'):sys.exit(1)
    key='-o' if name=='gpu-screen-recorder' else '-f'
    pathlib.Path(args[args.index(key)+1]).touch()
    running=True
    def stop(*unused):
        global running
        running=False
    signal.signal(signal.SIGINT,stop)
    while running:time.sleep(.02)
if name=='omasnap' and os.environ.get('RUSTICQ_CAPTURE_FAIL'):sys.exit(2)
'''


class RusticQDesktopTools(unittest.TestCase):
    def setUp(self):
        temporary=tempfile.TemporaryDirectory(prefix='rusticq-desktop-tools-')
        self.addCleanup(temporary.cleanup)
        self.top=Path(temporary.name);self.bin=self.top/'bin';self.bin.mkdir()
        self.log=self.top/'calls.jsonl'
        self.env=dict(os.environ,HOME=str(self.top/'home'),PATH=str(self.bin)+os.pathsep+os.environ['PATH'],
                      XDG_RUNTIME_DIR=str(self.top/'run'),XDG_VIDEOS_DIR=str(self.top/'Videos'),
                      RUSTICQ_TOOL_LOG=str(self.log),HYPRLAND_INSTANCE_SIGNATURE='mock')
        self.env.pop('RUSTICQ_RECORDING_BACKEND',None)
        self.env.pop('RUSTICQ_CAPTURE_BACKEND',None)
        for name in ('omarchy','folio','omasnap','xdg-open','xdg-terminal-exec','slurp','hyprctl',
                     'gpu-screen-recorder','wf-recorder','notify-send'):
            path=self.bin/name;path.write_text('#!'+sys.executable+'\n'+MOCK);path.chmod(0o700)

    def calls(self):
        return [json.loads(line) for line in self.log.read_text().splitlines()]

    def menu(self,*args):
        subprocess.run(['/bin/sh',str(ROOT/'scripts/rustiq-menu-action.sh'),*args],env=self.env,check=True,capture_output=True)

    def record(self,action,ok=True):
        result=subprocess.run([sys.executable,'-B',str(ROOT/'scripts/rustiq-record.py'),action],env=self.env,
                              capture_output=True,text=True,timeout=10)
        data=json.loads(result.stdout);self.assertEqual(result.returncode==0,ok,data);return data

    def test_applications_use_rusticq_standard_without_omarchy(self):
        self.menu('dock-files')
        self.assertEqual(self.calls()[-1]['program'],'folio')
        self.assertEqual(self.calls()[-1]['args'],[self.env['HOME']])
        self.menu('shell-terminal')
        self.assertEqual(self.calls()[-1]['program'],'xdg-terminal-exec')
        self.menu('dock-browser')
        self.assertEqual(self.calls()[-1]['program'],'xdg-open')
        folder=str(self.top/'a folder; literal $name')
        self.menu('file-folder',folder)
        self.assertEqual(self.calls()[-1]['args'],[folder])
        self.assertTrue(all(call['program']!='omarchy' for call in self.calls()))

    def test_screenshot_uses_omasnap_directly(self):
        self.env['RUSTICQ_SCREENSHOT_DIR']=str(self.top/'Shots with spaces')
        for mode,backend in [('full','fullscreen'),('region','region')]:
            subprocess.run(['/bin/sh',str(ROOT/'scripts/rustiq-capture.sh'),mode],env=self.env,check=True,capture_output=True)
            self.assertEqual(self.calls()[-1]['program'],'omasnap')
            self.assertEqual(self.calls()[-1]['args'],[backend])
            self.assertEqual(self.calls()[-1]['screenshots'],self.env['RUSTICQ_SCREENSHOT_DIR'])

    def test_capture_failure_does_not_switch_backends(self):
        self.env['RUSTICQ_CAPTURE_FAIL']='1'
        result=subprocess.run(['/bin/sh',str(ROOT/'scripts/rustiq-capture.sh'),'region'],env=self.env)
        self.assertEqual(result.returncode,2)

    def test_recording_lifecycle_belongs_to_rusticq(self):
        self.assertFalse(self.record('status')['active'])
        result=self.record('start-screen')
        self.assertTrue(result['active']);self.assertEqual(result['backend'],'gpu-screen-recorder')
        self.assertIn('/RusticQ/',result['file'])
        self.record('start-region',ok=False)
        self.record('toggle')
        self.assertFalse(self.record('status')['active'])
        self.record('start-audio')
        gpu=[call for call in self.calls() if call['program']=='gpu-screen-recorder'][-1]
        self.assertIn('default_output',gpu['args'])
        self.record('stop')
        self.assertFalse(self.record('status')['active'])
        self.assertTrue(all(call['program']!='omarchy' for call in self.calls()))

    def test_gpu_failure_uses_wf_recorder_with_the_same_state(self):
        self.env['RUSTICQ_FAIL_GPU']='1'
        started=self.record('start-region')
        self.assertEqual(started['backend'],'wf-recorder')
        self.assertTrue(self.record('status')['active'])
        self.record('stop')


if __name__=='__main__':
    unittest.main()
