// One message. Yours sit right on the accent's dim; theirs left on the card.
// A name and time head a run of messages from one sender, not every line.
import QtQuick
import "./common"

Item {
    id: msg

    required property int    index
    required property var    model
    required property string eid
    required property string sender
    required property string name
    required property bool   mine
    required property real   ts
    required property string kind
    required property string body
    required property string thumb
    required property string full
    required property int    w
    required property int    h
    required property bool   edited
    required property string reply
    required property string rx
    property bool head: true

    implicitHeight: col.implicitHeight + (msg.head ? Theme.pad : 0)
    height: implicitHeight

    readonly property real maxW: Math.min(560, msg.width * 0.72)

    Column {
        id: col
        y: msg.head ? Theme.pad : 0
        anchors.right: msg.mine ? parent.right : undefined
        anchors.left: msg.mine ? undefined : parent.left
        spacing: 3

        Row {
            visible: msg.head
            anchors.right: msg.mine ? parent.right : undefined
            spacing: Theme.gap + 2
            Text {
                text: msg.mine ? "YOU" : ((s) => Theme.modern ? s : s.toUpperCase())(msg.name)
                color: msg.mine ? Theme.accent : Theme.dim
                font.family: Theme.fontDisplay
                font.pixelSize: Theme.szMicro
                font.letterSpacing: Theme.trkLabel
                font.weight: Font.Medium
            }
            Text {
                text: Qt.formatDateTime(new Date(msg.ts), "HH:mm")
                color: Theme.faint
                font.family: Theme.fontMono
                font.pixelSize: Theme.szMicro
            }
        }

        Rectangle {
            id: bubble
            anchors.right: msg.mine ? parent.right : undefined
            width: Math.max(content.implicitWidth, 40) + 2 * Theme.pad
            height: content.implicitHeight + 2 * 7
            // Modern Cyber: a bubble, no edge; yours carries the accent.
            radius: Theme.modern ? 12 : 0
            color: Theme.modern ? (msg.mine ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16) : Theme.raised)
                 : msg.mine ? Theme.cardActive : Theme.card
            border.width: Theme.modern ? 0 : 1
            border.color: msg.mine ? Theme.accentEdge : Theme.edge

            Column {
                id: content
                x: Theme.pad
                y: 7
                spacing: 4

                // what this replies to
                Row {
                    visible: msg.reply !== ""
                    spacing: Theme.gap + 2
                    Rectangle { width: 2; height: replyText.implicitHeight; color: Theme.accentEdge }
                    Text {
                        id: replyText
                        width: Math.min(implicitWidth, msg.maxW - 8)
                        elide: Text.ElideRight
                        text: msg.reply
                        color: Theme.dim
                        font.family: Theme.fontDisplay
                        font.pixelSize: Theme.szMicro
                    }
                }

                // text: selectable, so it can be copied
                TextEdit {
                    visible: msg.kind === "text" || msg.kind === "notice" || msg.kind === "emote"
                    width: Math.min(implicitWidth, msg.maxW)
                    readOnly: true
                    selectByMouse: true
                    wrapMode: TextEdit.Wrap
                    textFormat: TextEdit.PlainText
                    text: msg.kind === "emote" ? "* " + msg.name + " " + msg.body : msg.body
                    color: msg.kind === "notice" ? Theme.dim : Theme.text
                    selectionColor: Theme.accentDim
                    font.family: Theme.fontDisplay
                    font.pixelSize: Theme.szBody + 1
                }

                // photo: a thumbnail; click opens the full size
                Image {
                    visible: msg.kind === "image" && msg.thumb !== ""
                    readonly property real s: msg.w > 0 ? Math.min(1, 320 / msg.w, 320 / Math.max(1, msg.h)) : 1
                    width: msg.w > 0 ? msg.w * s : 240
                    height: msg.h > 0 ? msg.h * s : 180
                    source: visible ? msg.thumb : ""
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Qt.openUrlExternally(msg.full)
                    }
                }

                // anything else with a file: name it, open it on click
                Text {
                    visible: msg.kind === "file" || msg.kind === "video" || msg.kind === "audio"
                    text: "[" + ({ file: "FILE", video: "VIDEO", audio: "VOICE" })[msg.kind] + "]  " + msg.body
                    color: Theme.accent
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.szBody
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Qt.openUrlExternally(msg.full)
                    }
                }

                Text {
                    visible: msg.kind === "deleted"
                    text: "message deleted"
                    color: Theme.faint
                    font.family: Theme.fontDisplay
                    font.pixelSize: Theme.szBody
                    font.italic: true
                }

                Row {
                    visible: msg.edited || msg.rx !== ""
                    spacing: Theme.pad
                    Text {
                        visible: msg.rx !== ""
                        text: msg.rx
                        color: Theme.text
                        font.pixelSize: Theme.szBody
                    }
                    Text {
                        visible: msg.edited
                        text: "EDITED"
                        color: Theme.faint
                        font.family: Theme.fontDisplay
                        font.pixelSize: Theme.szMicro
                        font.letterSpacing: Theme.trkLabel
                        font.capitalization: Theme.labelCase
                    }
                }
            }
        }
    }
}
