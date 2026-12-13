// The island's notification card: the notify module's live popups, newest
// first, three at most (the strip's +N counts the rest). Click an entry to
// dismiss it; its actions are buttons. Both go back to notify over IPC, and
// the list here follows from the file it rewrites.
//
// Click-only MouseAreas, never Btn: a hover-enabled item above the island's
// hover area takes hover from it and collapses the island (see MediaCard.qml).
import QtQuick
import "./common"

Column {
    id: card

    property var items: []      // shell.qml's root.notifs
    signal dismiss(int id)
    signal invoke(int id, string action)

    spacing: 10

    Repeater {
        model: card.items.slice(0, 3)

        Item {
            id: entry
            required property var modelData
            required property int index
            width: card.width
            height: body.implicitHeight

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: card.dismiss(entry.modelData.id)
            }

            Column {
                id: body
                width: parent.width
                spacing: 4

                Rectangle {
                    visible: entry.index > 0 && !Theme.modern   // Modern Cyber: the column's spacing separates
                    width: parent.width
                    height: 1
                    color: Theme.line2
                }

                Text {
                    text: (entry.modelData.app || "NOTICE").toUpperCase()
                    font.family: Theme.fontDisplay
                    font.pixelSize: Theme.szMicro
                    font.weight: Font.Bold
                    font.letterSpacing: Theme.trkLabel
                    font.capitalization: Theme.labelCase
                    color: entry.modelData.crit ? Theme.alert : Theme.accent
                }

                Text {
                    width: parent.width
                    visible: text !== ""
                    text: entry.modelData.summary
                    color: entry.modelData.crit ? Theme.alert : Theme.text
                    font.family: Theme.fontDisplay
                    font.pixelSize: Theme.szValue
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }

                Text {
                    width: parent.width
                    visible: text !== ""
                    text: entry.modelData.body
                    color: Theme.dim
                    font.family: Theme.fontDisplay
                    font.pixelSize: Theme.szBody
                    // Apps send pango markup whether or not you asked.
                    textFormat: Text.StyledText
                    linkColor: Theme.accent
                    wrapMode: Text.WordWrap
                    elide: Text.ElideRight
                    maximumLineCount: 3
                }

                Row {
                    visible: entry.modelData.actions.length > 0
                    spacing: 8
                    topPadding: 3

                    Repeater {
                        model: entry.modelData.actions

                        Rectangle {
                            id: act
                            required property var modelData
                            width: label.implicitWidth + 20
                            height: 22
                            radius: Theme.ctlRadius
                            color: Theme.modern ? (press.pressed ? Theme.raisedHi : Theme.raised)
                                 : press.pressed ? Theme.cardPressed : Theme.card
                            border.width: Theme.modern ? 0 : 1
                            border.color: Theme.edge

                            Text {
                                id: label
                                anchors.centerIn: parent
                                text: act.modelData.text.toUpperCase()
                                color: Theme.text
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.szMicro
                                font.weight: Font.Bold
                            }
                            MouseArea {
                                id: press
                                anchors.fill: parent
                                onClicked: card.invoke(entry.modelData.id, act.modelData.id)
                            }
                        }
                    }
                }
            }
        }
    }
}
