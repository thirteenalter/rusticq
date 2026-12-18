import QtQuick
import QtQuick.Layouts
import "../config"

GlassSurface {
    id: root
    objectName: "system-osd-content"
    readonly property string kind: Store.osdKind
    readonly property bool muted: Store.osdMuted
    readonly property color tone: kind==="error"?Theme.error:muted?Theme.warning:Theme.accent
    readonly property bool levelVisible: Store.osdHasLevel && root.kind !== "keyboard" && root.kind !== "microphone" && root.kind !== "touchpad" && root.kind!=="error"
    readonly property string glyph: kind==="volume"?(muted?"\ue04f":Store.osdPercent>60?"\ue050":"\ue04d")
        :kind==="microphone"?(muted?"\ue02b":"\ue029"):kind==="brightness"?"\ue3a6":kind==="keyboard"?"\ue312":"\ue000"
    implicitWidth: 328
    implicitHeight: Math.max(94,body.implicitHeight+Theme.panelPadding*2)
    surfaceRole: "popup"
    radius: Theme.glassRadius("popup",20)
    color: Theme.glassColor("popup",Theme.background)
    border.width: Theme.glassBorderWidth("popup",1)
    border.color: Theme.glassBorder("popup",Theme.borderaccent)
    RowLayout {
        id:body
        anchors.fill:parent;anchors.margins:Theme.panelPadding;spacing:14
        Rectangle {
            Layout.preferredWidth:48;Layout.preferredHeight:48;radius:Theme.glassRadius("card",14);color:Qt.alpha(root.tone,0.12)
            Icon {visible:root.kind!=="touchpad";anchors.centerIn:parent;icon:root.glyph;color:root.tone;font.pixelSize:Fonts.scale(25)}
            Item {
                visible:root.kind === "touchpad";anchors.centerIn:parent;width:26;height:24
                Rectangle {anchors.centerIn:parent;width:24;height:20;radius:4;color:"transparent";border.width:1.5;border.color:root.tone
                    Rectangle {x:1.5;y:13;width:21;height:1.5;color:root.tone}
                }
                Rectangle {visible:root.muted;anchors.centerIn:parent;width:32;height:2;radius:1;color:root.tone;rotation:-45}
            }
        }
        ColumnLayout {
            Layout.fillWidth:true;Layout.minimumWidth:0;spacing:9
            RowLayout {
                Layout.fillWidth:true;spacing:8
                GlassLabel {
                    objectName:"osd-title";Layout.fillWidth:true;Layout.minimumWidth:0
                    text:root.kind === "touchpad"?"Trackpad":root.kind === "microphone"?"Microphone":root.kind === "keyboard"?"Keyboard backlight":root.kind === "brightness"?"Display brightness":root.kind === "volume"?"Speaker volume":"Unavailable"
                    font.family:Fonts.poppinsSB.name;font.pixelSize:Fonts.scale(13);color:Theme.foreground;elide:Text.ElideRight
                }
                GlassLabel {
                    objectName:"osd-value"
                    visible:root.kind!=="error"
                    text:root.kind === "touchpad"?(Store.osdMuted?"DISABLED":"ENABLED")
                        :root.kind === "microphone"?(Store.osdMuted ? "MUTED" : "ACTIVE")
                        :root.kind === "keyboard"?(Store.osdStage === 0 ? "OFF":Store.osdStage+"/"+Store.osdStages)
                        :root.kind === "error"?"":Store.osdMuted?"MUTE":Store.osdPercent+"%"
                    color:root.tone;font.family:Fonts.poppinsSB.name;font.pixelSize:Fonts.scale(root.levelVisible?15:11)
                }
            }
            Rectangle {
                objectName:"osd-level-track";visible:root.levelVisible
                Layout.fillWidth:true;Layout.preferredHeight:6;radius:3;color:Qt.alpha(Theme.foreground,0.12);clip:true
                Rectangle {
                    width:parent.width*(Store.osdMuted?0:Store.osdPercent)/100;height:parent.height;radius:3;color:root.tone
                    Behavior on width {enabled:Theme.motionEnabled;NumberAnimation {duration:Theme.motionFastDuration;easing.type:Easing.OutCubic}}
                }
            }
            RowLayout {
                objectName:"osd-keyboard-stages";visible:root.kind === "keyboard";Layout.fillWidth:true;spacing:5
                Repeater {model: Store.osdStages
                    delegate:Rectangle {required property int index;Layout.fillWidth:true;Layout.preferredHeight:6;radius:3;color:index < Store.osdStage?root.tone:Qt.alpha(Theme.foreground,0.12)}
                }
            }
            GlassLabel {
                objectName:"osd-status";visible:root.kind === "microphone" || root.kind === "touchpad" || root.kind === "error"
                Layout.fillWidth:true;wrapMode:Text.WordWrap;maximumLineCount:2;elide:Text.ElideRight;font.pixelSize:Fonts.scale(11);color:Theme.contentMuted
                text:root.kind === "error"?Store.osdLabel:root.kind === "touchpad"?(root.muted?"Touch input is paused":"Touch input is ready"):(root.muted?"Microphone input is muted":"Microphone input is ready")
            }
        }
    }
}
