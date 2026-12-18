#!/usr/bin/env python3
"""Real Qt key-event recording plus XKB validation; isolated HOME, no host binds."""
import importlib.util
import json
import os
from pathlib import Path
import re
import sys
import tempfile
from test_clock_ui import run_qml
from test_glassmorphism_ui import fixture

ROOT=Path(__file__).resolve().parents[1]
sys.dont_write_bytecode=True
QML='''import QtQuick
import QtQuick.Window
import QtQuick.Layouts
import QtTest
import Quickshell
import "config"
import "components"
import "components/ShortcutKeys.js" as ShortcutKeys
ShellRoot {
    SettingsDesignTokens {id:design}
    FloatingWindow {
        id:window;visible:true;implicitWidth:720;implicitHeight:500;color:design.base
        property int searches:0
        Shortcut {sequence:"Ctrl+F";enabled:!Store.shortcutRecordingActive;onActivated:window.searches++}
        ColumnLayout {
            anchors.fill:parent;anchors.margins:20
            ShortcutRecorder {id:first;objectName:"first";design:design;value:"SUPER + R";onEdited:value=>first.value=value}
            ShortcutRecorder {id:second;objectName:"second";design:design;value:"SUPER + E";onEdited:value=>second.value=value}
            Item {Layout.fillHeight:true}
        }
        TestCase {
            name:"ShortcutRecording";when:true
            function cleanup(){first.cancel();second.cancel();console.log("RECORDER TEST "+qtest_results.functionName+" failed="+qtest_results.failed);}
            function cleanupTestCase(){console.log("RECORDER RESULTS "+qtest_results.passCount+" passed, "+qtest_results.failCount+" failed");}
            function start(){window.contentItem.Window.window.requestActivate();first.begin();tryCompare(first,"recording",true);}
            function test_record_actual_media_key_events(){
                for(const entry of ShortcutKeys.mediaKeys()){
                    if(entry.qt===undefined)continue;
                    start();keyClick(entry.qt);tryCompare(first,"recording",false);
                    compare(first.value,entry.key);verify(first.status.indexOf(entry.label)>=0);
                }
            }
            function test_modifiers_function_navigation_and_punctuation(){
                for(const item of [[Qt.Key_F25,Qt.NoModifier,"F25"],[Qt.Key_Left,Qt.AltModifier,"ALT + Left"],[Qt.Key_Plus,Qt.ControlModifier,"CTRL + plus"],[Qt.Key_F,Qt.ControlModifier,"CTRL + F"]]){
                    start();keyClick(item[0],item[1]);tryCompare(first,"recording",false);compare(first.value,item[2]);
                }
                compare(window.searches,0);
                start();keyPress(Qt.Key_Shift);verify(first.recording);keyClick(Qt.Key_R,Qt.MetaModifier|Qt.ShiftModifier);
                compare(first.value,"SUPER + SHIFT + R");keyRelease(Qt.Key_Shift);
            }
            function test_cancel_and_single_recorder_ownership(){
                start();const saved=first.value;keyClick(Qt.Key_Escape);verify(!first.recording);compare(first.value,saved);
                start();second.begin();verify(!first.recording);verify(second.recording);second.cancel();verify(!Store.shortcutRecordingActive);
                verify(ShortcutKeys.fromEvent({key:0,modifiers:0})===null);
            }
            function test_choose_media_key_without_typing(){
                const choice=findChild(first,"shortcut-media-keys");
                choice.currentIndex=1;choice.activated(1);compare(first.value,"XF86AudioRaiseVolume");verify(!first.recording);
            }
            function test_releasing_key_records_once(){
                start();keyPress(Qt.Key_VolumeDown);verify(first.recording);
                keyRelease(Qt.Key_VolumeDown);compare(first.value,"XF86AudioLowerVolume");verify(!first.recording);
            }
            function test_record_and_cancel_buttons_and_timeout(){
                const button=findChild(first,"shortcut-record-button");
                mouseClick(button);tryCompare(first,"recording",true);
                mouseClick(button);compare(first.recording,false);verify(!Store.shortcutRecordingActive);
                const timer=findChild(first,"shortcut-record-timeout"),interval=timer.interval;
                try{timer.interval=40;const saved=first.value;start();tryCompare(first,"recording",false);compare(first.value,saved);}
                finally{timer.interval=interval;}
            }
        }
    }
}'''

def main():
    spec=importlib.util.spec_from_file_location('shortcut_backend',ROOT/'scripts/rustiq-desktop-integration.py')
    backend=importlib.util.module_from_spec(spec);spec.loader.exec_module(backend)
    for key in ['XF86AudioRaiseVolume','XF86AudioLowerVolume','XF86AudioMute','XF86AudioMicMute','XF86TouchpadToggle','XF86TouchpadOn','XF86TouchpadOff','XF86MonBrightnessUp','XF86MonBrightnessDown','XF86KbdBrightnessUp','XF86KbdBrightnessDown','XF86AudioPlay','XF86AudioNext','XF86AudioPrev','F25','CTRL + Left','ALT + KP_Enter','CTRL + plus']:
        assert backend.validate_key(key)==key,key
    assert backend.validate_key('super + xf86audioraisevolume')=='SUPER + XF86AudioRaiseVolume'
    for invalid in ['', 'SUPER + SUPER + A','FN + F1','XF86MadeUpKey','A; reboot','SUPER + $(id)','SUPER + SHIFT','0x1008ff13']:
        try:backend.validate_key(invalid)
        except ValueError:pass
        else:raise AssertionError(invalid)
    with tempfile.TemporaryDirectory(prefix='rusticq-key-recorder-') as folder:
        root=fixture(folder);(root/'home').mkdir()
        env=dict(os.environ,QT_QPA_PLATFORM='offscreen',QT_QPA_PLATFORMTHEME='generic',QT_QUICK_BACKEND='software',XDG_RUNTIME_DIR=folder,HOME=str(root/'home'),XDG_CONFIG_HOME=str(root/'home/config'),XDG_STATE_HOME=str(root/'home/state'))
        output=run_qml(root,env,QML)
        match=re.search(r'RECORDER RESULTS (\d+) passed, (\d+) failed',output)
        assert match and int(match[2])==0,output
        assert not re.search(r'Unable to assign|Cannot assign|recursive rearrange',output),output
    print('Shortcut capture and native XKB key validation passed; no bindings applied.')

if __name__=='__main__':main()
