"""Offscreen audio popup/settings load with a mock discovery process; no retask."""
import os
import json
from pathlib import Path
import re
import tempfile
from test_glassmorphism_ui import fixture
from test_clock_ui import run_qml

QML='''import QtQuick
import QtQuick.Window
import QtTest
import Quickshell
import "config"
import "services"
import "components"
import "modules/main"
import "modules/settings/pages"
ShellRoot {
    Window { visible:true;width:700;height:900
        MiniAudio {id:audio;width:350;height:800;fullSettings:true}
        HardwareAudioJackSettings {id:hardware;x:360;width:330}
        Audio {id:barAudio;y:850}
        TestCase {when:true
            function test_bar_slots_and_preference_validation() {
                for (const size of [12,16,24,32]) {
                    SettingsStore.setBarIconSize(size,false);
                    wait(10);
                    verify(barAudio.implicitWidth > 0);
                    compare(barAudio.iconSlotWidth,Theme.barIconSlotSize);
                }
                SettingsStore.loadAudioJack({enabled:"yes",mode:"invalid",profiles:{bad:{codec:"bad"}}});
                compare(SettingsStore.audioJack.enabled,false);
                compare(SettingsStore.audioJack.mode,"auto");
                compare(Object.keys(SettingsStore.audioJack.profiles).length,0);
            }
            function test_direct_force_works_with_feature_off_and_helper_missing() {
                tryVerify(()=>AudioJackService.hardware.codecs.length===2);
                SettingsStore.setAudioJack("enabled",false);
                verify(!AudioJackService.hardware.helper);
                verify(AudioJackService.canForce);
                const force=findChild(audio,"audioJackMode-force");
                verify(force !== null && force.enabled);
                force.clicked();
                compare(SettingsStore.audioJack.enabled,true);
                compare(AudioJackService.profile.pin,"0x19");
                compare(AudioJackService.profile.config,"0x03a19020");
                compare(AudioJackService.profile.hint,"no");
                compare(AudioJackService.requestedMode,"force");
                tryCompare(AudioJackService,"message","MOCK client-apply-install",3000);
                compare(AudioJackService.hardwareVerified,false);
                console.log("AUDIO JACK DIRECT FORCE PASS");
            }
            function test_state_and_safe_modes() {
                tryVerify(()=>AudioJackService.hardware.codecs.length===2);
                compare(AudioJackService.applied,false);
                compare(AudioJackService.detectionAvailable,false);
                verify(AudioJackService.connection.indexOf("manual")>=0);
                SettingsStore.setAudioJack("enabled",true);
                AudioJackService.run("headphone");
                compare(AudioJackService.requestedMode,"headphone");
                compare(AudioJackService.applied,false);
                tryCompare(AudioJackService,"busy",false,3000);
                SettingsStore.setAudioJack("dynamicIcon",false);
                SettingsStore.setAudioJack("microphoneBadge",false);
                verify(audio.implicitHeight>100);
                console.log("AUDIO JACK UI PASS");
            }
            function test_codec_selection_survives_refresh_reorder_and_hotplug() {
                tryVerify(()=>AudioJackService.hardware.codecs.length===2);
                const picker=findChild(hardware,"audioJackCodecPicker");
                const config=findChild(hardware,"audioJackPinConfig");
                const original=JSON.parse(JSON.stringify(AudioJackService.hardware));
                const alc=original.codecs[1].id;
                tryCompare(hardware,"editingCodecId",alc);
                picker.activated(0);
                tryCompare(hardware,"editingCodecId",original.codecs[0].id);
                picker.activated(1);
                tryCompare(hardware,"editingCodecId",alc);
                wait(20);
                config.text="0x03a19020";
                compare(SettingsStore.audioJack.selected,"");
                for (let i=0;i<3;i++) {
                    AudioJackService.refresh();
                    wait(200);
                    compare(hardware.selectedCodec.id,alc);
                    compare(picker.currentIndex,1);
                    compare(config.text,"0x03a19020");
                }
                const reordered=JSON.parse(JSON.stringify(original));
                reordered.codecs.reverse();
                AudioJackService.accept({ok:true,result:reordered});
                tryCompare(picker,"currentIndex",0);
                compare(hardware.selectedCodec.id,alc);
                AudioJackService.accept({ok:true,result:Object.assign({},original,{codecs:[original.codecs[0]]})});
                tryCompare(picker,"currentIndex",-1);
                compare(hardware.selectedCodec,null);
                compare(hardware.editingCodecId,alc);
                AudioJackService.accept({ok:true,result:original});
                tryCompare(picker,"currentIndex",1);
                compare(hardware.selectedCodec.id,alc);
                compare(config.text,"0x03a19020");
                console.log("AUDIO JACK CODEC REFRESH PASS");
            }
        }
    }
}'''

def main():
    with tempfile.TemporaryDirectory(prefix='rusticq-jack-ui-') as folder:
        root=fixture(folder)
        snapshot={"ok":True,"result":{"codecs":[
            {"id":"a"*64,"name":"R6xx HDMI","supported":True,"inputPins":[],"pins":{"0x3":"0x185600f0"},"detectionDisabled":False},
            {"id":"b"*64,"name":"ALC897","directProfile":{"codec":"b"*64,"pin":"0x19","config":"0x03a19020","hint":"no"},"supported":True,"inputPins":["0x19"],"pins":{"0x19":"0x411111f0"},"detectionDisabled":False}
        ],"sinks":[],"sources":[],"helper":False}}
        (root/'scripts/rusticq-audio-jack.py').write_text('import sys,json\nif sys.argv[1].startswith("client-"):\n json.loads(sys.stdin.readline())\n print(json.dumps({"ok":True,"result":{"applied":False,"message":"MOCK "+sys.argv[1]}}))\nelse:\n print('+repr(json.dumps(snapshot))+')\n')
        env=dict(os.environ,QT_QPA_PLATFORM='offscreen',QT_QPA_PLATFORMTHEME='generic',QT_QUICK_BACKEND='software',XDG_RUNTIME_DIR=folder,HOME=str(root/'home'),XDG_CONFIG_HOME=str(root/'config-home'),XDG_STATE_HOME=str(root/'state'),XDG_DATA_HOME=str(root/'data'))
        output=run_qml(root,env,QML)
        assert 'AUDIO JACK UI PASS' in output
        assert 'AUDIO JACK CODEC REFRESH PASS' in output
        assert 'AUDIO JACK DIRECT FORCE PASS' in output
        assert not re.search(r'Unable to assign|Cannot assign|FAIL!',output),output
    print('PASS Smart Audio Jack popup, settings, manual fallback and nonprivileged mode state')
if __name__=='__main__':main()
