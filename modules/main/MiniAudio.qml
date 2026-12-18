import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Pipewire
import "../../config"
import "../../components"
import "../../services"
import "../settings/pages" as AudioSettings

// Compact single audio card; height is measured from content, not the popup.
Rectangle {
    id: root
    readonly property var settingsTheme: SettingsMaterial.forItem(root)
    implicitWidth: 350
    implicitHeight: fullSettings ? content.implicitHeight + 2 * root.settingsTheme.sectionPadding
                                : Math.min(620, content.implicitHeight + 2 * root.settingsTheme.sectionPadding)
    radius: root.settingsTheme.sectionRadius
    color: "transparent"
    border.width: 0
    property bool advancedOpen: false
    property bool fullSettings: false
    property var targetScreen: null
    readonly property bool detailsOpen: fullSettings || advancedOpen
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource
    readonly property bool available: sink !== null && sink.audio !== null
    readonly property var outputDevices: Pipewire.nodes.values.filter(n => n.audio !== null && n.isSink && !n.isStream)
    readonly property var inputDevices: Pipewire.nodes.values.filter(n => n.audio !== null && !n.isSink && !n.isStream)
    function sectionOffset(section) {
        const item = section === "output" ? outputControls
                   : section === "microphone" ? microphoneControls : applicationMixer;
        return item.mapToItem(root, 0, 0).y;
    }
    PwObjectTracker { objects: [root.sink, root.source].concat(root.outputDevices, root.inputDevices).filter(n => n !== null) }
    // Native PipeWire peak capture (no synthetic/volume-only animation).
    // The monitors sample only while the Advanced view is open.
    PwNodePeakMonitor { id: outputPeak; node: root.sink; enabled: root.detailsOpen && root.visible && root.available }
    PwNodePeakMonitor { id: microphonePeak; node: root.source; enabled: root.visible && root.source !== null }
    Flickable {
        anchors.fill: parent
        clip: true
        contentWidth: width
        contentHeight: content.implicitHeight + 2 * root.settingsTheme.sectionPadding
        boundsBehavior: Flickable.StopAtBounds
        ColumnLayout {
        id: content
        objectName: "surfaceContent"
        x: root.settingsTheme.sectionPadding; y: root.settingsTheme.sectionPadding; width: parent.width - 2 * root.settingsTheme.sectionPadding
        spacing: root.settingsTheme.contentGap
        RowLayout {
            Layout.fillWidth: true; spacing: 9
            Rectangle { Layout.preferredWidth: 32; Layout.preferredHeight: 32; radius: root.settingsTheme.glassRadius("card", 10); color: root.settingsTheme.glassColor("card", Qt.alpha(root.settingsTheme.accent, .13))
                Icon { anchors.centerIn: parent; icon: AudioJackService.deviceIcon; font.pixelSize: 18; color: root.settingsTheme.accent }
            }
            ColumnLayout { Layout.fillWidth: true; spacing: 1
                GlassLabel { text: "Audio"; color: root.settingsTheme.foreground; font.pixelSize: Fonts.scale(13); font.family: Fonts.poppinsSB.name }
                GlassLabel { text: root.available ? (root.sink.description || "Default audio output") : "Output unavailable"; Layout.fillWidth: true; elide: Text.ElideRight; color: root.settingsTheme.contentMuted; font.pixelSize: Fonts.scale(10); font.family: Fonts.poppins.name }
            }
            GlassLabel { text: root.available ? Math.round(root.sink.audio.volume * 100) + "%" : "--"; color: root.settingsTheme.accent; font.family: Fonts.poppinsSB.name; font.pixelSize: Fonts.scale(11) }
            DeviceSettingsButton {
                objectName: "audioFullscreenButton"
                visible: !root.fullSettings
                kind: "audio"
                section: "applications"
                label: "Open audio settings"
                symbol: "\ue8b8"
                iconOnly: true
                fullscreen: false
                targetScreen: root.targetScreen || Store.sidebarScreen
            }
        }
        ControlSlider { Layout.fillWidth: true; Layout.preferredHeight: 28
            value: root.available ? Math.min(1, root.sink.audio.volume) : 0
            adjustable: root.available
            onUserChanged: next => { if (root.available) root.sink.audio.volume = next; }
        }
        RowLayout { Layout.fillWidth: true; spacing: 8
            Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 36; radius: root.settingsTheme.glassRadius("card", 10); color: root.settingsTheme.glassColor("card", root.settingsTheme.surface)
                RowLayout { anchors.centerIn: parent; spacing: 7
                    Icon { icon: root.available && root.sink.audio.muted ? "\ue050" : "\ue04f"; font.pixelSize: 16; color: root.settingsTheme.accent }
                    GlassLabel { text: root.available && root.sink.audio.muted ? "Unmute" : "Mute output"; color: root.settingsTheme.foreground; font.family: Fonts.poppins.name; font.pixelSize: Fonts.scale(11) }
                }
                MouseArea { anchors.fill: parent; enabled: root.available; cursorShape: Qt.PointingHandCursor; onClicked: root.sink.audio.muted = !root.sink.audio.muted }
            }
            Rectangle { objectName: "audioAdvancedButton"; visible: !root.fullSettings; Layout.preferredWidth: 118; Layout.preferredHeight: 36; radius: root.settingsTheme.glassRadius("card", 10); color: root.settingsTheme.glassColor("card", root.advancedOpen ? Qt.alpha(root.settingsTheme.accent,.16) : root.settingsTheme.surface)
                RowLayout { anchors.centerIn: parent; spacing: 6
                    Icon { icon: root.advancedOpen ? "\ue5ce" : "\ue5cf"; color: root.settingsTheme.accent; font.pixelSize: 17 }
                    GlassLabel { text: "Advanced"; color: root.settingsTheme.foreground; font.family: Fonts.poppinsSB.name; font.pixelSize: Fonts.scale(11) }
                }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.advancedOpen = !root.advancedOpen }
            }
        }
        AudioJackControls { Layout.fillWidth: true; peak: Math.min(1, Math.max(0, microphonePeak.peak || 0)) }
        Loader {
            active: root.fullSettings
            visible: active
            Layout.fillWidth: true
            sourceComponent: AudioSettings.HardwareAudioJackSettings {}
        }
        ColumnLayout { visible: root.detailsOpen; Layout.fillWidth: true; spacing: 10
            Item { Layout.fillWidth: true; Layout.preferredHeight: root.settingsTheme.sectionGap }
            ApplicationAudioMixer { id: applicationMixer; Layout.fillWidth: true }
            Item { Layout.fillWidth: true; Layout.preferredHeight: root.settingsTheme.sectionGap }
            RowLayout { Layout.fillWidth: true;spacing:8
                id: outputControls
                GlassLabel { text: "Output level · live";color:root.settingsTheme.foreground;font.family:Fonts.poppinsSB.name;font.pixelSize:Fonts.scale(11);Layout.fillWidth:true }
                GlassLabel { text: Math.round(Math.min(1,Math.max(0,outputPeak.peak||0))*100)+"%";color:root.settingsTheme.accent;font.pixelSize:Fonts.scale(10) }
            }
            Rectangle { Layout.fillWidth: true;Layout.preferredHeight:10;radius:root.settingsTheme.glassRadius("card", 5);color:root.settingsTheme.glassColor("card", root.settingsTheme.surface)
                Rectangle { height:parent.height;width:parent.width*Math.min(1,Math.max(0,outputPeak.peak||0));radius:5;color:root.settingsTheme.accent
                    Behavior on width { enabled: root.settingsTheme.motionEnabled; NumberAnimation { duration: root.settingsTheme.motionFastDuration; easing.type: Easing.OutCubic } }
                }
            }
            Rectangle { Layout.fillWidth:true;Layout.preferredHeight:34;radius:root.settingsTheme.glassRadius("card", 9);color:root.settingsTheme.glassColor("card", root.settingsTheme.surface)
                RowLayout { anchors.centerIn:parent;spacing:8
                    Icon { icon:"\ue050";font.pixelSize:Fonts.scale(17);color:root.settingsTheme.accent }
                    GlassLabel { text:"Play speaker test";color:root.settingsTheme.foreground;font.family:Fonts.poppinsSB.name;font.pixelSize:Fonts.scale(10) }
                }
                MouseArea { anchors.fill:parent;cursorShape:Qt.PointingHandCursor;onClicked:Quickshell.execDetached(["sh",Quickshell.shellPath("scripts/rustiq-audio-test.sh")]) }
            }
            GlassLabel { text:"A quiet test tone plays through the current output.";color:root.settingsTheme.muted;font.pixelSize:Fonts.scale(9);wrapMode:Text.WordWrap;Layout.fillWidth:true }
            RowLayout { Layout.fillWidth: true
                id: microphoneControls
                GlassLabel { text: "Microphone"; Layout.fillWidth: true; color: root.settingsTheme.foreground; font.family: Fonts.poppinsSB.name; font.pixelSize: Fonts.scale(11) }
                GlassLabel { text: root.source && root.source.audio ? Math.round(root.source.audio.volume * 100) + "%" : "N/A"; color: root.settingsTheme.contentMuted; font.family: Fonts.poppins.name; font.pixelSize: Fonts.scale(10) }
            }
            ControlSlider { Layout.fillWidth: true; Layout.preferredHeight: 26
                value: root.source && root.source.audio ? Math.min(1, root.source.audio.volume) : 0
                adjustable: !!(root.source && root.source.audio)
                onUserChanged: next => { if (root.source && root.source.audio) root.source.audio.volume = next; }
            }
            RowLayout { Layout.fillWidth:true; spacing:8
                GlassLabel { text:"Microphone input · live";color:root.settingsTheme.foreground;font.family:Fonts.poppinsSB.name;font.pixelSize:Fonts.scale(10);Layout.fillWidth:true }
                GlassLabel { text:Math.round(Math.min(1,Math.max(0,microphonePeak.peak||0))*100)+"%";color:root.settingsTheme.accent;font.pixelSize:Fonts.scale(10) }
            }
            Rectangle { Layout.fillWidth:true;Layout.preferredHeight:10;radius:root.settingsTheme.glassRadius("card", 5);color:root.settingsTheme.glassColor("card", root.settingsTheme.surface)
                Rectangle { height:parent.height;width:parent.width*Math.min(1,Math.max(0,microphonePeak.peak||0));radius:5;color:root.settingsTheme.accent
                    Behavior on width { enabled: root.settingsTheme.motionEnabled; NumberAnimation { duration: root.settingsTheme.motionFastDuration; easing.type: Easing.OutCubic } }
                }
            }
            GlassLabel { text:"Speak into the selected microphone. Levels update live and are not recorded.";color:root.settingsTheme.muted;font.pixelSize:Fonts.scale(9);wrapMode:Text.WordWrap;Layout.fillWidth:true }
            GlassLabel { text: "Output device"; color: root.settingsTheme.contentMuted; font.family: Fonts.poppinsSB.name; font.pixelSize: Fonts.scale(10) }
            Repeater { model: root.outputDevices
                delegate: Rectangle { id: output; required property var modelData; Layout.fillWidth: true; Layout.preferredHeight: 30; radius: root.settingsTheme.glassRadius("card", 8)
                    color: root.settingsTheme.glassColor("card", Pipewire.defaultAudioSink === modelData ? Qt.alpha(root.settingsTheme.accent,.16) : root.settingsTheme.surface)
                    RowLayout { anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                        GlassLabel { Layout.fillWidth: true; text: output.modelData.description || output.modelData.name || "Audio output"; elide: Text.ElideRight; color: root.settingsTheme.foreground; font.family: Fonts.poppins.name; font.pixelSize: Fonts.scale(10) }
                        Icon { visible: Pipewire.defaultAudioSink === output.modelData; icon: "\ue5ca"; color: root.settingsTheme.accent; font.pixelSize: 16 }
                    }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Pipewire.preferredDefaultAudioSink = output.modelData }
                }
            }
            Item { Layout.fillWidth: true; Layout.preferredHeight: root.settingsTheme.sectionGap }
            GlassLabel { text: "Input device · microphone"; color: root.settingsTheme.contentMuted; font.family: Fonts.poppinsSB.name; font.pixelSize: Fonts.scale(10) }
            GlassLabel { visible: root.inputDevices.length === 0; text: "No microphone available"; color: root.settingsTheme.contentMuted; font.family: Fonts.poppins.name; font.pixelSize: Fonts.scale(10) }
            Repeater { model: root.inputDevices
                delegate: Rectangle { id: input; required property var modelData; Layout.fillWidth: true; Layout.preferredHeight: 30; radius: root.settingsTheme.glassRadius("card", 8)
                    color: root.settingsTheme.glassColor("card", Pipewire.defaultAudioSource === modelData ? Qt.alpha(root.settingsTheme.accent,.16) : root.settingsTheme.surface)
                    RowLayout { anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; spacing: 7
                        Icon { icon: "\ue029"; color: root.settingsTheme.accent; font.pixelSize: 16 }
                        GlassLabel { Layout.fillWidth: true; text: input.modelData.description || input.modelData.name; elide: Text.ElideRight; color: root.settingsTheme.foreground; font.family: Fonts.poppins.name; font.pixelSize: Fonts.scale(10) }
                        Icon { visible: Pipewire.defaultAudioSource === input.modelData; icon: "\ue5ca"; color: root.settingsTheme.accent; font.pixelSize: 16 }
                    }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Pipewire.preferredDefaultAudioSource = input.modelData }
                }
            }
        }
    }
    }
}
