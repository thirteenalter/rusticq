import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "../../../config"
import "../../../components"
import "../../../components/settings" as Suite
import "../../../services"

ColumnLayout {
    id: root
    readonly property var settingsTheme: SettingsMaterial.forItem(root)
    property string editingCodecId: SettingsStore.audioJack.selected
    readonly property var selectedCodec: AudioJackService.hardware.codecs.find(c => c.id === editingCodecId) || null
    readonly property var controlDesign: ({foreground:settingsTheme.foreground, muted:settingsTheme.muted, accent:settingsTheme.accent, background:settingsTheme.surface, line:settingsTheme.borderaccent, duration:settingsTheme.motionFastDuration})
    spacing: root.settingsTheme.contentGap
    function syncCodecSelection() {
        const codecs = AudioJackService.hardware.codecs;
        if (!editingCodecId && codecs.length) {
            const preferred = codecs.find(c => (c.inputPins || []).length > 0) || codecs[0];
            editingCodecId = preferred.id;
        }
        codecPicker.currentIndex = codecs.findIndex(c => c.id === editingCodecId);
    }
    function chooseCodec(index) {
        const codec = AudioJackService.hardware.codecs[index];
        if (codec) editingCodecId = codec.id;
    }
    function loadEditor() {
        const profile = SettingsStore.audioJack.profiles[editingCodecId] || {};
        pin.text = profile.pin || "0x19";
        config.text = profile.config || "";
        hint.currentIndex = profile.hint === "yes" ? 1 : 0;
        Qt.callLater(root.syncCodecSelection);
    }
    onEditingCodecIdChanged: Qt.callLater(root.loadEditor)
    Component.onCompleted: { loadEditor(); Qt.callLater(root.syncCodecSelection); }
    Connections {
        target: AudioJackService
        function onHardwareChanged() { Qt.callLater(root.syncCodecSelection); }
    }
    function capture() {
        if (!selectedCodec) return;
        const value = selectedCodec.pins[pin.text.toLowerCase()];
        if (!value || ((parseInt(value,16) >>> 20) & 15) !== 10) { AudioJackService.message = "Apply the working Microphone override in hdajackretask first, then Refresh and capture."; return; }
        config.text = value;
    }
    function saveProfile() {
        if (!selectedCodec || !/^0x[0-9a-f]{1,2}$/.test(pin.text) || !/^0x[0-9a-fA-F]{8}$/.test(config.text) || ((parseInt(config.text,16) >>> 20)&15)!==10 || !selectedCodec.pins[pin.text]) { AudioJackService.message="Select a codec, existing pin and verified Microphone configuration.";return; }
        const profiles=Object.assign({},SettingsStore.audioJack.profiles);
        profiles[selectedCodec.id]={codec:selectedCodec.id,pin:pin.text,config:config.text.toLowerCase(),hint:hint.currentIndex===0?"no":"yes"};
        SettingsStore.setAudioJack("profiles",profiles);SettingsStore.setAudioJack("selected",selectedCodec.id);
        AudioJackService.message="Hardware profile saved; no retask performed.";
    }
    GlassLabel { text:"Hardware Audio Jack"; color:root.settingsTheme.foreground; font.family:Fonts.poppinsSB.name; font.pixelSize:Fonts.scale(14) }
    Repeater {
        model:[{key:"enabled",label:"Enable Smart Audio Jack"},{key:"dynamicIcon",label:"Dynamic audio device icon"},{key:"microphoneBadge",label:"Show microphone override badge in bar"},{key:"remember",label:"Remember last selected mode (never applies at startup)"}]
        delegate: Suite.SettingsToggle { required property var modelData; design:root.controlDesign; text:modelData.label; checked:SettingsStore.audioJack[modelData.key]; onToggled:SettingsStore.setAudioJack(modelData.key,checked) }
    }
    GlassLabel { text:"HDA codec · Runtime override · Retask as Microphone";color:root.settingsTheme.contentMuted;font.pixelSize:Fonts.scale(11) }
    ComboBox { id:codecPicker; objectName:"audioJackCodecPicker"; Layout.fillWidth:true; currentIndex:-1; onActivated:index=>root.chooseCodec(index); palette:ControlPalette { anchorItem:root }
         model:AudioJackService.hardware.codecs.map(c=>c.name+" · "+c.id.slice(0,8)); enabled:!AudioJackService.busy && !AudioJackService.applied }
    Suite.SettingsTextField { id:pin; design:root.controlDesign; Layout.fillWidth:true; text:AudioJackService.profile.pin || "0x19"; placeholderText:"Audio pin (device-specific)" }
    Suite.SettingsTextField { id:config; objectName:"audioJackPinConfig"; design:root.controlDesign; Layout.fillWidth:true; placeholderText:"Verified pin configuration · 0x????????" }
    ComboBox { id:hint; Layout.fillWidth:true; palette:ControlPalette { anchorItem:root }
         model:["Jack detection: Disabled (manual)","Jack detection: Enabled"]; currentIndex:AudioJackService.profile.hint==="yes"?1:0 }
    RowLayout {
        Layout.fillWidth:true
        ActionButton { label:"Refresh";onClicked:AudioJackService.refresh() }
        ActionButton { label:"Capture working override";enabled:!AudioJackService.applied;onClicked:root.capture() }
    }
    ActionButton { Layout.fillWidth:true;label:"Save profile for this hardware";enabled:!AudioJackService.busy && !AudioJackService.applied;onClicked:root.saveProfile() }
    GlassLabel { text:"Default audio jack mode (no privileged operation on startup)";color:root.settingsTheme.contentMuted;font.pixelSize:Fonts.scale(10) }
    ComboBox { Layout.fillWidth:true; palette:ControlPalette { anchorItem:root }
         model:["Auto","Headphone","Force Mic"]; currentIndex:["auto","headphone","force"].indexOf(SettingsStore.audioJack.defaultMode);onActivated:index=>SettingsStore.setAudioJack("defaultMode",["auto","headphone","force"][index]) }
    Suite.SettingsToggle { design:root.controlDesign;text:"Automatically reapply on jack reconnect";checked:SettingsStore.audioJack.autoReapply;enabled:AudioJackService.detectionAvailable;onToggled:SettingsStore.setAudioJack("autoReapply",checked) }
    GlassLabel { Layout.fillWidth:true;text:AudioJackService.connection+"\n"+(AudioJackService.hardware.helper?"Root-owned helper installed":"Helper missing · see docs/SMART-AUDIO-JACK.md");wrapMode:Text.WordWrap;color:root.settingsTheme.contentMuted;font.pixelSize:Fonts.scale(10) }
    ActionButton { Layout.fillWidth:true;label:"Restore original hardware configuration";enabled:!AudioJackService.busy && !!AudioJackService.profile.config && AudioJackService.hardware.helper;onClicked:AudioJackService.run("auto") }
    ActionButton { label:"View diagnostics";onClicked:diagnostics.visible=!diagnostics.visible }
    Suite.SettingsTextField { id:diagnostics;design:root.controlDesign;visible:false;Layout.fillWidth:true;readOnly:true;text:JSON.stringify(AudioJackService.hardware);selectByMouse:true }
}
