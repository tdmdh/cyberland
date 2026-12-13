// The running (or last) job's output, live, and how it ended.
import QtQuick
import "./common"

Rectangle {
    id: jc
    // Modern Cyber: no ground (nothing passive is filled); running lights its
    // edge, a failure lights it red.
    radius: Theme.ctlRadius
    color: Theme.modern ? "transparent" : Theme.cardDark
    border.width: Theme.modern ? 0 : 1
    border.color: win.jobRunning ? Theme.accentEdge : win.jobCode === 0 ? Theme.edge : Theme.alert
    Glow { edge: true; radius: parent.radius; spread: 12; color: win.jobRunning ? Theme.accent : Theme.alert
           on: win.jobRunning || win.jobCode !== 0 }

    Row {
        id: head
        x: Theme.pad
        y: Theme.gap + 2
        spacing: Theme.gap + 4
        Pip { running: win.jobRunning; size: 6; color: win.jobRunning ? Theme.accent : win.jobCode === 0 ? Theme.accent : Theme.alert }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: win.jobLabel.toUpperCase() + "  —  " + (win.jobRunning ? "RUNNING"
                  : win.jobCode === 0 ? "DONE" : win.jobCode === 4 ? "NOT STARTED" : "FAILED (" + win.jobCode + ")")
            color: win.jobRunning || win.jobCode === 0 ? Theme.text : Theme.alert
            font.family: Theme.fontMono
            font.pixelSize: Theme.szMicro
            font.weight: Font.Bold
        }
    }
    Btn {
        anchors { right: parent.right; rightMargin: Theme.gap; top: parent.top; topMargin: Theme.gap }
        height: 22
        visible: !win.jobRunning
        text: "DISMISS"
        onClicked: win.jobCode = -1
    }

    ListView {
        id: lines
        anchors { left: parent.left; right: parent.right; top: head.bottom; bottom: parent.bottom; margins: Theme.pad }
        clip: true
        model: win.jobLines
        boundsBehavior: Flickable.StopAtBounds
        onCountChanged: positionViewAtEnd()
        delegate: Text {
            required property string modelData
            width: lines.width
            elide: Text.ElideRight
            text: modelData
            color: /^error|failed|^:: .*conflict/i.test(modelData) ? Theme.alert : /^warning/i.test(modelData) ? Theme.warn : Theme.dim
            font.family: Theme.fontMono
            font.pixelSize: Theme.szMicro
        }
    }
}
