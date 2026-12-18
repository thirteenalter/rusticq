import QtQuick
import QtQuick.Layouts
import "../config"
import "../services"
import "settings" as Suite

ColumnLayout {
    id: root
    readonly property var settingsTheme: SettingsMaterial.forItem(root)
    property real peak: 0
    readonly property var controlDesign: ({foreground:settingsTheme.foreground, muted:settingsTheme.muted, accent:settingsTheme.accent, background:settingsTheme.surface, line:settingsTheme.borderaccent, duration:settingsTheme.motionFastDuration})
    spacing: root.settingsTheme.contentGap
    RowLayout {
        Layout.fillWidth: true
        spacing: root.settingsTheme.inlineGap
        Repeater {
            model: [{mode:"auto",label:"Auto",icon:"\ue863"},{mode:"headphone",label:"Headphone",icon:"\uf01f"},{mode:"force",label:"Force Mic",icon:"\ue029"}]
            delegate: ActionButton {
                required property var modelData
                objectName: "audioJackMode-" + modelData.mode
                Layout.fillWidth: true
                label: modelData.label
                symbol: modelData.icon
                selected: AudioJackService.requestedMode === modelData.mode
                enabled: !AudioJackService.busy && (modelData.mode !== "force" || AudioJackService.canForce)
                onClicked: AudioJackService.run(modelData.mode)
            }
        }
    }
    GlassLabel {
        Layout.fillWidth: true
        text: (AudioJackService.source ? AudioJackService.source.description : "No microphone available") + " · " + (!AudioJackService.source || !AudioJackService.source.audio ? "Unavailable" : AudioJackService.source.audio.muted ? "Muted" : "Unmuted")
        elide: Text.ElideRight; color: root.settingsTheme.foreground; font.family: Fonts.poppins.name; font.pixelSize: Fonts.scale(10)
    }
    GlassLabel {
        Layout.fillWidth: true
        text: (AudioJackService.applied ? "Override verified" : "No verified RusticQ override") + " · " + (AudioJackService.microphoneInUse ? "Capture stream running" : "Capture idle") + "\n" + AudioJackService.connection
        wrapMode: Text.WordWrap; color: root.settingsTheme.contentMuted; font.pixelSize: Fonts.scale(10)
    }
    RowLayout {
        Layout.fillWidth: true; spacing: 3
        Repeater {
            model: 20
            delegate: Rectangle {
                required property int index
                Layout.fillWidth: true; Layout.preferredHeight: 8; radius: 3
                color: root.peak > index/20 ? root.settingsTheme.accent : root.settingsTheme.glassColor("control",root.settingsTheme.surface)
                Behavior on color { enabled: root.settingsTheme.motionEnabled; ColorAnimation { duration: root.settingsTheme.motionFastDuration } }
            }
        }
    }
    Suite.SettingsToggle { design:root.controlDesign; Layout.fillWidth:true; text:"Allow brief WirePlumber pause"; checked:AudioJackService.pauseAllowed; enabled:!AudioJackService.busy; onToggled:AudioJackService.pauseAllowed=checked }
    ActionButton { Layout.fillWidth: true; label: AudioJackService.busy ? "Applying…" : "Reapply microphone fix"; symbol:"\ue863"; enabled: AudioJackService.canForce && !AudioJackService.busy; onClicked: AudioJackService.run("force") }
    GlassLabel {
        Layout.fillWidth: true
        visible: AudioJackService.canForce && AudioJackService.hardware.helperCurrent !== true
        text: "Force Mic will request administrator authorization to install or update the audio helper, then apply the microphone fix."
        wrapMode: Text.WordWrap; color: root.settingsTheme.contentMuted; font.pixelSize: Fonts.scale(10)
    }
    ActionButton {
        Layout.fillWidth: true
        visible: !AudioJackService.pauseAllowed && /busy|being used/i.test(AudioJackService.message)
        label: "Pause WirePlumber and retry"
        enabled: !AudioJackService.busy
        onClicked: { AudioJackService.pauseAllowed = true; AudioJackService.run("force"); }
    }
    GlassLabel { Layout.fillWidth:true; visible: !!AudioJackService.message; text: AudioJackService.message; wrapMode:Text.WordWrap; color: root.settingsTheme.contentMuted; font.pixelSize:Fonts.scale(10) }
    GlassLabel { Layout.fillWidth:true; text: "Retasking may interrupt this codec. Close audio apps if busy. Silence alone does not indicate disconnection."; wrapMode:Text.WordWrap; color:root.settingsTheme.muted; font.pixelSize:Fonts.scale(9) }
}
