"""Offscreen projection controls with mock hyprctl and display helper."""
import json
import os
from pathlib import Path
import re
import tempfile
from test_glassmorphism_ui import fixture
from test_clock_ui import run_qml

QML='''import QtQuick
import QtQuick.Window
import QtTest
import Quickshell
import "modules/bar"
ShellRoot {
    Window {visible:true;width:850;height:1100
        BarMonitors {id:monitors;width:800}
        TestCase {when:true
            function test_projection_controls_and_keep_timer() {
                tryCompare(monitors,"busy",false,3000);
                compare(monitors.drafts.length,3);
                const duplicate=findChild(monitors,"displayDuplicate");
                verify(duplicate && duplicate.enabled);
                duplicate.clicked();
                tryCompare(monitors,"awaitingKeep",true,3000);
                tryCompare(monitors,"busy",false,3000);
                let sent=JSON.parse(monitors.status);
                compare(sent.filter(d=>!!d.mirror).length,2);
                verify(monitors.secondsLeft>0);
                const only=findChild(monitors,"displayOnly-HDMI-A-1");
                verify(only && only.enabled);only.clicked();
                tryVerify(()=>monitors.status.startsWith("[") && JSON.parse(monitors.status).filter(d=>d.enabled).length===1,3000);
                tryCompare(monitors,"busy",false,3000);
                sent=JSON.parse(monitors.status);
                compare(sent.filter(d=>d.enabled).length,1);
                compare(sent.find(d=>d.enabled).name,"HDMI-A-1");
                const extend=findChild(monitors,"displayExtend");extend.clicked();
                tryVerify(()=>monitors.status.startsWith("[") && JSON.parse(monitors.status).every(d=>d.enabled && !d.mirror),3000);
                tryCompare(monitors,"busy",false,3000);
                sent=JSON.parse(monitors.status);
                verify(sent.every(d=>d.enabled && !d.mirror));
                console.log("PROJECTION UI PASS");
            }
        }
    }
}'''

def main():
    with tempfile.TemporaryDirectory(prefix='rusticq-projection-ui-') as folder:
        root=fixture(folder);binpath=root/'bin';binpath.mkdir()
        rows=[dict(name=name,width=1920,height=1080,x=i*1920,y=0,scale=1,refreshRate=60,availableModes=['1920x1080@60.00Hz']) for i,name in enumerate(['eDP-1','DP-1','HDMI-A-1'])]
        mock=binpath/'hyprctl';mock.write_text('#!/usr/bin/python3\nprint('+repr(json.dumps(rows))+')\n');mock.chmod(0o755)
        (root/'scripts/rustiq-display.py').write_text('import json,sys\nrows=json.loads(sys.stdin.readline())\nprint(json.dumps(dict(ok=True,pending=True,seconds=15,message=json.dumps(rows))))\n')
        env=dict(os.environ,PATH=str(binpath)+os.pathsep+os.environ.get('PATH',''),QT_QPA_PLATFORM='offscreen',QT_QPA_PLATFORMTHEME='generic',QT_QUICK_BACKEND='software',XDG_RUNTIME_DIR=folder,HOME=str(root/'home'),XDG_CONFIG_HOME=str(root/'config-home'),XDG_STATE_HOME=str(root/'state'),XDG_DATA_HOME=str(root/'data'))
        output=run_qml(root,env,QML)
        assert 'PROJECTION UI PASS' in output,output
        assert not re.search(r'Unable to assign|Cannot assign|FAIL!',output),output
    print('PASS projection controls, three-display selection and timed keep state; no real display changes')
if __name__=='__main__':main()
