import QtQuick
import "./common"

Rectangle {
    id: b
    property string text: ""
    property color tint: Theme.accent
    property int sz: Theme.szMicro

    implicitHeight: 18
    implicitWidth: t.implicitWidth + 10
    radius: Theme.modern ? 4 : 0
    color: Qt.rgba(tint.r, tint.g, tint.b, 0.18)
    border.width: Theme.modern ? 0 : 1
    border.color: tint

    Text {
        id: t
        anchors.centerIn: parent
        text: b.text
        color: b.tint
        font.family: Theme.fontDisplay
        font.pixelSize: b.sz
        font.weight: Font.DemiBold
    }
}
