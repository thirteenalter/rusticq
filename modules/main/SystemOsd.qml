import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../../config"
import "../../components"

// Transient, noninteractive, nonexclusive Wayland popup on the focused screen.
// One visible OSD per shell, even on multi-monitor layouts.
PanelWindow {
    WlrLayershell.namespace: "rusticq-osd"
    id: root
    property bool requested: false
    function syncRequested() {
        requested = SettingsStore.osdEnabled && Store.osdVisible && root.screen !== null && Store.osdScreen !== null
            && Store.osdScreen.name === root.screen.name;
    }
    // Native window mapping can update screen synchronously. Read it after
    // that update rather than from a visibility binding that remaps the window.
    Component.onCompleted: Qt.callLater(syncRequested)
    onScreenChanged: Qt.callLater(syncRequested)
    Connections {
        target: Store
        function onOsdVisibleChanged() { Qt.callLater(root.syncRequested); }
        function onOsdScreenChanged() { Qt.callLater(root.syncRequested); }
    }
    Connections {
        target: SettingsStore
        function onOsdEnabledChanged() { Qt.callLater(root.syncRequested); }
    }
    visible: motion.presented
    SurfaceMotion { id: motion; shown: root.requested; target: osdSurface; edge: "bottom" }
    color: "transparent"
    focusable: false
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    anchors { bottom: true }
    margins { bottom: 64 }
    implicitWidth: Math.min(328,screen?Math.max(200,screen.width-24):328)
    implicitHeight: osdSurface.implicitHeight
    mask: Region {}
    SystemOsdContent {
        id:osdSurface
        anchors.fill:parent
        transform:Translate {x:motion.offsetX;y:motion.offsetY}
    }
}
