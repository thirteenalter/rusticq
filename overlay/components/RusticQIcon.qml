import QtQuick
import "../config"

Item {
    id: root
    property int iconSize: 24
    property bool monochrome: false
    readonly property bool lightInk: (0.2126 * Theme.foreground.r + 0.7152 * Theme.foreground.g + 0.0722 * Theme.foreground.b) > 0.5
    implicitWidth: iconSize
    implicitHeight: iconSize

    Image {
        anchors.fill: parent
        source: root.monochrome ? (root.lightInk ? "../assets/rusticq-icon-mono-light.svg" : "../assets/rusticq-icon-mono-dark.svg") : "../assets/rusticq-app-icon.svg"
        fillMode: Image.PreserveAspectFit
        smooth: true
        mipmap: true
        sourceSize.width: Math.max(32, Math.round(width * 2))
        sourceSize.height: Math.max(32, Math.round(height * 2))
    }
}
