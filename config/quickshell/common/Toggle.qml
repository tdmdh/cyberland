// A two-state switch: a square bead in a socket, lit when on. Modern Cyber
// writes it out instead: `on · off`, the live word lit and underlined.
//
// `checked` is never assigned from inside, so it can stay bound to whatever
// it reflects (a Prefs key, a service flag); a click only reports the wish.
import QtQuick
import "."

Rectangle {
    id: tg

    property bool checked: false
    signal toggled(bool checked)

    implicitWidth: Theme.modern ? words.implicitWidth : 36
    implicitHeight: Theme.modern ? 20 : 16
    activeFocusOnTab: true

    readonly property bool hot: mouse.containsMouse || tg.activeFocus
    color: Theme.modern ? "transparent" : tg.checked ? Theme.cardActive : Theme.socket
    border.width: Theme.modern ? 0 : 1
    border.color: (mouse.containsMouse || tg.activeFocus) ? Theme.accentEdge : Theme.edge
    Behavior on color { ColorAnimation { duration: Theme.easeFastMs } }
    Behavior on border.color { ColorAnimation { duration: Theme.easeFastMs } }

    Rectangle {
        visible: !Theme.modern
        width: 10; height: 10
        anchors.verticalCenter: parent.verticalCenter
        x: tg.checked ? tg.width - width - 3 : 3
        color: tg.checked ? Theme.accent : Theme.dim
        Behavior on x { NumberAnimation { duration: Theme.snapMs; easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: Theme.easeFastMs } }
    }

    Row {
        id: words
        visible: Theme.modern
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6
        Text {
            id: onWord
            text: "on"
            color: tg.checked ? Theme.accent : tg.hot ? Theme.text : Theme.faint
            font.family: Theme.fontDisplay
            font.pixelSize: Theme.szBody
            Behavior on color { ColorAnimation { duration: Theme.easeFastMs } }
        }
        Text { text: "·"; color: Theme.faint; font.family: Theme.fontDisplay; font.pixelSize: Theme.szBody }
        Text {
            id: offWord
            text: "off"
            color: !tg.checked ? Theme.text : tg.hot ? Theme.text : Theme.faint
            font.family: Theme.fontDisplay
            font.pixelSize: Theme.szBody
            Behavior on color { ColorAnimation { duration: Theme.easeFastMs } }
        }
    }
    Rectangle {
        visible: Theme.modern
        anchors.bottom: parent.bottom
        x: tg.checked ? onWord.x : offWord.x
        width: tg.checked ? onWord.width : offWord.width
        height: 2
        color: tg.checked ? Theme.accent : Theme.dim
        Glow { on: tg.checked; radius: 1; spread: 10; grow: 2; strength: 0.9 }
        Behavior on x { NumberAnimation { duration: Theme.snapMs; easing.type: Easing.OutCubic } }
        Behavior on width { NumberAnimation { duration: Theme.snapMs; easing.type: Easing.OutCubic } }
    }

    Keys.onSpacePressed: tg.toggled(!tg.checked)
    Keys.onReturnPressed: tg.toggled(!tg.checked)

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: { tg.forceActiveFocus(); tg.toggled(!tg.checked); }
    }
}
