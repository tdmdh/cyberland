import QtQuick
import QtQuick.Controls
import Quickshell
import "./common"

Item {
    id: preview
    anchors.fill: parent
    visible: false

    property string scriptText: ""
    property string targetPath: ""
    property bool copied: false

    signal closeRequested()

    Rectangle {
        anchors.fill: parent
        color: "#d0090a0f"

        MouseArea {
            anchors.fill: parent
            onClicked: preview.closeRequested()
        }
    }

    Rectangle {
        radius: Theme.modern ? Theme.radius : 0
        id: card
        anchors.centerIn: parent
        width: Math.min(parent.width - 48, 920)
        height: Math.min(parent.height - 48, 680)
        color: Theme.cardDark
        border.width: Theme.modern ? 0 : (1)
        border.color: Theme.accentEdge

        // Corner ticks
        Rectangle { width: 8; height: 2; color: Theme.accent; anchors { left: parent.left; top: parent.top } }
        Rectangle { width: 2; height: 8; color: Theme.accent; anchors { left: parent.left; top: parent.top } }
        Rectangle { width: 8; height: 2; color: Theme.accent; anchors { right: parent.right; top: parent.top } }
        Rectangle { width: 2; height: 8; color: Theme.accent; anchors { right: parent.right; top: parent.top } }
        Rectangle { width: 8; height: 2; color: Theme.accent; anchors { left: parent.left; bottom: parent.bottom } }
        Rectangle { width: 2; height: 8; color: Theme.accent; anchors { left: parent.left; bottom: parent.bottom } }
        Rectangle { width: 8; height: 2; color: Theme.accent; anchors { right: parent.right; bottom: parent.bottom } }
        Rectangle { width: 2; height: 8; color: Theme.accent; anchors { right: parent.right; bottom: parent.bottom } }

        Column {
            anchors.fill: parent
            anchors.margins: Theme.gutter
            spacing: Theme.pad

            // Header
            Item {
                width: parent.width
                height: 28

                Row {
                    anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                    spacing: Theme.pad

                    Badge { text: "SYNTHESIZED BASH SCRIPT"; tint: Theme.accent }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: preview.targetPath !== "" ? preview.targetPath : "dev.sh"
                        color: Theme.text
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.szBody
                        elide: Text.ElideMiddle
                        width: Math.min(380, card.width - 340)
                    }
                }

                Row {
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    spacing: Theme.pad

                    Btn {
                        text: preview.copied ? "COPIED!" : "COPY SCRIPT"
                        jp: "複製"
                        active: preview.copied
                        onClicked: {
                            Quickshell.execDetached(["sh", "-c", "printf '%s' \"$1\" | wl-copy", "sh", preview.scriptText]);
                            preview.copied = true;
                            copyTimer.restart();
                        }
                    }

                    Btn {
                        text: "CLOSE"
                        jp: "閉じる"
                        tint: Theme.dim
                        onClicked: preview.closeRequested()
                    }
                }
            }

            Rectangle { visible: !Theme.modern; width: parent.width; height: 1; color: Theme.line2 }

            // Script Body
            Flickable {
                width: parent.width
                height: parent.height - 70
                clip: true
                contentWidth: Math.max(width, scriptDisplay.paintedWidth + 24)
                contentHeight: scriptDisplay.paintedHeight + 24

                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                ScrollBar.horizontal: ScrollBar { policy: ScrollBar.AsNeeded }

                Rectangle {
                    radius: Theme.modern ? Theme.ctlRadius : 0
                    anchors.fill: parent
                    color: Theme.modern ? "transparent" : Theme.socket
                    border.width: Theme.modern ? 0 : (1)
                    border.color: Theme.edge
                }

                TextEdit {
                    id: scriptDisplay
                    anchors { fill: parent; margins: Theme.pad }
                    text: preview.scriptText
                    color: Theme.text
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.szMicro
                    readOnly: true
                    selectByMouse: true
                    selectionColor: Theme.accentDim
                    selectedTextColor: Theme.text
                }
            }
        }
    }

    Timer {
        id: copyTimer
        interval: 1800
        onTriggered: preview.copied = false
    }
}
