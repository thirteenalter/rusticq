import QtQuick
import QtQuick.Window
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../config"
import "settings" as Suite
import "ShortcutKeys.js" as ShortcutKeys

FocusScope {
    id: root
    property var design: SettingsMaterial.forItem(root)
    property string value: ""
    property string placeholderText: "Record a key or combination"
    property string accessibleName: "Shortcut"
    readonly property bool recording: Store.shortcutRecordingOwner===root
    property string pendingCombo: ""
    property int pendingKey: 0
    property string pendingLabel: ""
    property string status: ""
    signal edited(string value)
    implicitWidth: 300
    implicitHeight: content.implicitHeight
    Layout.fillWidth: true

    function begin() {
        if(Store.shortcutRecordingOwner && Store.shortcutRecordingOwner!==root)Store.shortcutRecordingOwner.cancel();
        pendingCombo="";pendingKey=0;pendingLabel="";status="Press a key or combination. Escape cancels.";
        Store.shortcutRecordingOwner=root;
        capture.forceActiveFocus();timeout.restart();
    }
    function cancel() {
        if(Store.shortcutRecordingOwner===root){Store.shortcutRecordingOwner=null;status="Recording cancelled.";}
        pendingCombo="";pendingKey=0;pendingLabel="";timeout.stop();
    }
    function accept(combo,label) {
        cancel();status=label && label!==combo?label+" · "+combo:"Detected: "+combo;
        edited(combo);field.forceActiveFocus();
    }
    onEnabledChanged: if(!enabled)cancel()
    onVisibleChanged: if(!visible)cancel()
    Component.onDestruction: if(Store.shortcutRecordingOwner===root)Store.shortcutRecordingOwner=null
    ShortcutInhibitor {
        id: inhibitor
        window: root.QsWindow.window
        enabled: root.recording && root.Window.window!==null && root.Window.window.active
        onCancelled: {root.cancel();root.status="Recording stopped by the compositor. Click Record to try again.";}
    }
    Connections {
        target:root.Window.window
        function onActiveChanged(){if(!root.Window.window.active)root.cancel();}
        function onVisibleChanged(){if(!root.Window.window.visible)root.cancel();}
    }
    Timer {id:timeout;objectName:"shortcut-record-timeout";interval:15000;onTriggered:{root.cancel();root.status="No key received. Try Fn together with the media key, or choose a media key below.";}}
    Item {
        id:capture;objectName:"shortcut-key-capture"
        Keys.priority:Keys.BeforeItem
        Keys.onShortcutOverride:event=>{if(root.recording)event.accepted=true;}
        Keys.onPressed:event=>{
            if(!root.recording)return;
            event.accepted=true;
            if(event.isAutoRepeat)return;
            if(event.key===Qt.Key_Escape && ShortcutKeys.modifiers(event.modifiers).length===0){root.cancel();root.status="Recording cancelled.";field.forceActiveFocus();return;}
            if(ShortcutKeys.isModifier(event.key)){root.status=ShortcutKeys.modifiers(event.modifiers).join(" + ")+" + …";return;}
            if(root.pendingCombo)return;
            const result=ShortcutKeys.fromEvent(event);
            if(!result){root.status="This key did not provide a supported symbol. Try another key or choose a media key.";return;}
            root.pendingKey=event.key;root.pendingCombo=result.combo;root.pendingLabel=result.label;root.status=result.label+" · release to confirm";
        }
        Keys.onReleased:event=>{
            if(!root.recording)return;
            event.accepted=true;
            if(!event.isAutoRepeat && event.key===root.pendingKey && root.pendingCombo)root.accept(root.pendingCombo,root.pendingLabel);
        }
        onActiveFocusChanged:if(!activeFocus && root.recording)root.cancel()
    }
    ColumnLayout {
        id:content;width:parent.width;spacing:6
        RowLayout {
            Layout.fillWidth:true;spacing:8
            Suite.SettingsTextField {
                id:field;objectName:"shortcut-key-input"
                design:root.design;Layout.fillWidth:true;Layout.minimumWidth:0
                readOnly:root.recording;text:root.pendingCombo || root.value;placeholderText:root.placeholderText
                Accessible.name:root.accessibleName
                onTextEdited:root.edited(text)
            }
            Suite.SettingsButton {
                objectName:"shortcut-record-button";design:root.design;text:root.recording?"Cancel":"Record";primary:root.recording
                focusPolicy:root.recording?Qt.NoFocus:Qt.StrongFocus
                Accessible.name:root.recording?"Cancel shortcut recording":"Record shortcut"
                onClicked:if(root.recording)root.cancel();else root.begin()
            }
        }
        Suite.SettingsLabel {
            design:root.design;Layout.fillWidth:true;wrapMode:Text.WordWrap;font.pixelSize:Fonts.scale(12);color:root.design.muted
            text:root.status || "Press Record, then your keys. Fn may be handled by the keyboard; press Fn + the media key."
        }
        RowLayout {
            Layout.fillWidth:true;spacing:8
            Suite.SettingsDropdown {
                id:media;objectName:"shortcut-media-keys";design:root.design;Layout.fillWidth:true
                model:["Choose a media key…"].concat(ShortcutKeys.mediaKeys().map(item=>item.label+" · "+item.key))
                onActivated:if(currentIndex>0){const item=ShortcutKeys.mediaKeys()[currentIndex-1];root.accept(item.key,item.label);currentIndex=0;}
            }
        }
        Suite.SettingsLabel {
            visible:root.recording && !inhibitor.active;design:root.design;Layout.fillWidth:true;wrapMode:Text.WordWrap;font.pixelSize:Fonts.scale(12);color:root.design.muted
            text:"Waiting for keyboard access. If the desktop still handles this key, choose its media key from the list."
        }
    }
}
