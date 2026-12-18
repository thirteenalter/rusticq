#!/usr/bin/env python3
"""Exercise the real native OSD content offscreen without changing hardware."""
import os
from pathlib import Path
import re
import tempfile
from test_clock_ui import run_qml
from test_glassmorphism_ui import fixture

QML='''import QtQuick
import QtQuick.Window
import QtTest
import Quickshell
import "config"
import "components"
ShellRoot {
    Window {
        id:window;visible:true;width:328;height:100;color:"transparent"
        SystemOsdContent {id:content;anchors.fill:parent}
        TestCase {
            name:"SystemOsdPresentation";when:true
            property bool captured:false
            function cleanup(){console.log("OSD TEST "+qtest_results.functionName+" failed="+qtest_results.failed);}
            function cleanupTestCase(){console.log("OSD RESULTS "+qtest_results.passCount+" passed, "+qtest_results.failCount+" failed");}
            function show(kind,muted,level,stage,stages){Store.showOsd(kind,level,kind+" status",kind==="volume" || kind==="brightness",muted,Quickshell.screens[0],stage,stages);wait(20);}
            function test_trackpad_microphone_and_mute_have_real_status(){
                for(const muted of [false,true]){
                    show("touchpad",muted,0,0,3);compare(findChild(content,"osd-value").text,muted?"DISABLED":"ENABLED");
                    verify(!findChild(content,"osd-level-track").visible);verify(findChild(content,"osd-status").visible);
                    show("microphone",muted,0,0,3);compare(findChild(content,"osd-value").text,muted?"MUTED":"ACTIVE");verify(!findChild(content,"osd-level-track").visible);
                }
                show("volume",true,48,0,3);compare(findChild(content,"osd-value").text,"MUTE");
            }
            function test_levels_and_keyboard_hardware_stages(){
                for(const kind of ["volume","brightness"]){show(kind,false,48,0,3);compare(findChild(content,"osd-value").text,"48%");verify(findChild(content,"osd-level-track").visible);}
                for(const stages of [1,2,3])for(let stage=0;stage<=stages;stage++){
                    show("keyboard",false,0,stage,stages);compare(findChild(content,"osd-value").text,stage===0?"OFF":stage+"/"+stages);
                    verify(findChild(content,"osd-keyboard-stages").visible);verify(!findChild(content,"osd-level-track").visible);
                }
            }
            function test_unavailable_device_and_small_width(){
                show("error",true,0,0,3);verify(findChild(content,"osd-status").visible);compare(findChild(content,"osd-value").text,"");
                for(const width of [280,328]){window.width=width;wait(20);verify(content.implicitHeight>=94);verify(findChild(content,"osd-title").width>30);}
            }
            function test_z_capture_redesigned_osd(){
                window.width=328;show("touchpad",true,0,0,3);wait(40);
                content.grabToImage(result=>{captured=result.saveToFile("/tmp/rusticq-trackpad-osd-after.png");});tryCompare(this,"captured",true,3000);
            }
        }
    }
}'''

def main():
    with tempfile.TemporaryDirectory(prefix='rusticq-osd-ui-') as folder:
        root=fixture(folder);(root/'home').mkdir()
        env=dict(os.environ,QT_QPA_PLATFORM='offscreen',QT_QPA_PLATFORMTHEME='generic',QT_QUICK_BACKEND='software',XDG_RUNTIME_DIR=folder,HOME=str(root/'home'),XDG_CONFIG_HOME=str(root/'home/config'),XDG_STATE_HOME=str(root/'home/state'))
        output=run_qml(root,env,QML)
        result=re.search(r'OSD RESULTS (\d+) passed, (\d+) failed',output)
        assert result and int(result[2])==0,output
        assert not re.search(r'Unable to assign|Cannot assign|recursive rearrange',output),output
        helper=root/'scripts/rusticq-osd-hardware.py'
        source=helper.read_text().replace("Path('/sys/class/backlight')",'Path('+repr(str(root/'no-backlight'))+')')
        source=source.replace("Path('/sys/class/leds')",'Path('+repr(str(root/'no-leds'))+')')
        helper.write_text(source)
        (root/'touchpad-event.py').write_text('''import sys
from pathlib import Path
p=Path.home()/'.local/state/omarchy/toggles/hypr/touchpad-disabled-name'
p.parent.mkdir(parents=True,exist_ok=True)
if sys.argv[1]=='off':p.write_text('test-touchpad\\n')
else:p.unlink(missing_ok=True)
''')
        integration='''import QtQuick
import QtTest
import Quickshell
import Quickshell.Io
import "config"
import "modules/main"
ShellRoot {
    SystemOsdController {ready:true}
    Process {id:event;command:["python3",Quickshell.shellPath("touchpad-event.py"),"off"]}
    TestCase {
        when:true
        function cleanupTestCase(){SettingsStore.osdEnabled=false;wait(40);}
        function test_external_touchpad_marker_reaches_the_popup_state(){
            wait(800);event.running=true;tryCompare(event,"running",false);
            tryCompare(Store,"osdKind","touchpad",3000);compare(Store.osdMuted,true);verify(Store.osdVisible);
            event.command=["python3",Quickshell.shellPath("touchpad-event.py"),"on"];event.running=true;tryCompare(event,"running",false);
            tryCompare(Store,"osdMuted",false,3000);verify(Store.osdVisible);
            console.log("TOUCHPAD WATCH TO POPUP PASS");
        }
    }
}'''
        env['HYPRLAND_INSTANCE_SIGNATURE']='isolated-osd-fixture'
        assert 'TOUCHPAD WATCH TO POPUP PASS' in run_qml(root,env,integration)
    print('Native OSD content: levels, stages, status, errors and compact width passed.')

if __name__=='__main__':main()
