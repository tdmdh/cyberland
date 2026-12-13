// The field: a switchboard. One lane per chat, newest activity first, the
// last week left to right with now at the right edge (a day is too short:
// most lanes would be empty most of the time). A message is a
// tick -- full height from them, half from you -- and unread ones are lit.
// A lane with anything unread is bright; a read one recedes. The count is a
// number, not a badge: brightness already says "look here".
import QtQuick
import "./common"

Item {
    id: f

    readonly property int labelW: Math.min(200, Math.round(f.width * 0.42))
    readonly property int countW: 34
    readonly property int axisH: 18
    readonly property real trackX: f.labelW + Theme.pad
    readonly property real trackW: Math.max(20, f.width - f.trackX - f.countW)
    readonly property real span: 7 * 86400000
    property double now: Date.now()
    Timer { interval: 60000; running: true; repeat: true; onTriggered: f.now = Date.now() }

    function xAt(ts) { return f.trackX + Math.max(0, Math.min(1, 1 - (f.now - ts) / f.span)) * f.trackW; }

    ListView {
        id: list
        width: f.width
        height: f.height - f.axisH
        clip: true
        spacing: 1
        boundsBehavior: Flickable.StopAtBounds
        model: win.lanes
        delegate: Item {
            id: lane
            required property var modelData
            readonly property var r: modelData
            readonly property bool on: !win.links && win.current === r.id
            readonly property bool hot: r.unread > 0
            readonly property var recent: r.items.filter(it => f.now - it.ts < f.span)
            width: list.width
            height: 44
            opacity: lane.hot || lane.on ? 1 : 0.62

            Rectangle {
                anchors.fill: parent
                color: lane.on ? Theme.accentWash : laneMouse.containsMouse ? Theme.cardHover : "transparent"
                Rectangle { width: 2; height: parent.height; color: Theme.accent; visible: lane.on }
            }

            Column {
                x: Theme.pad
                width: f.labelW - Theme.pad
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2
                Text {
                    width: parent.width
                    elide: Text.ElideRight
                    text: mx.title(lane.r)
                    color: Theme.text
                    font.family: Theme.fontDisplay
                    font.pixelSize: Theme.szBody
                    font.weight: lane.hot ? Font.DemiBold : Font.Normal
                }
                Text {
                    width: parent.width
                    elide: Text.ElideRight
                    text: win.network(lane.r.network).tag + "  ·  " + (lane.r.last ? lane.when(lane.r.last.ts) : "--")
                          + (lane.r.dm ? "" : "  ·  GROUP")
                    color: Theme.dim
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.szMicro
                }
            }

            // ---- the day, as ticks ----------------------------------------------
            Rectangle { visible: !Theme.modern; x: f.trackX; y: lane.height - 10; width: f.trackW; height: 1; color: Theme.line2 }
            Repeater {
                model: lane.recent
                Rectangle {
                    required property var modelData
                    required property int index
                    readonly property bool mine: modelData.sender === mx.userId
                    // The last `unread` messages from others are the unread ones.
                    readonly property bool fresh: !mine && index >= lane.recent.length - lane.r.unread
                    x: f.xAt(modelData.ts) - 1
                    width: 2
                    height: mine ? 8 : 16
                    y: lane.height - 10 - height
                    color: fresh ? Theme.accent : mine ? Theme.dim : Theme.text
                    opacity: fresh ? 1 : 0.6
                }
            }

            Text {
                anchors { right: parent.right; rightMargin: Theme.gap; verticalCenter: parent.verticalCenter }
                visible: lane.hot
                text: lane.r.unread > 99 ? "99+" : "" + lane.r.unread
                color: Theme.accent
                font.family: Theme.fontMono
                font.pixelSize: Theme.szBody
                font.weight: Font.Bold
            }

            function when(ts) {
                const d = new Date(ts), now = new Date();
                if (d.toDateString() === now.toDateString()) return Qt.formatTime(d, "HH:mm");
                if (now - d < 6 * 86400000) return Qt.formatDate(d, "ddd").toUpperCase();
                return Qt.formatDate(d, "dd.MM.yy");
            }

            MouseArea {
                id: laneMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: win.open(lane.r.id)
            }
        }
        Text {
            anchors.centerIn: parent
            visible: list.count === 0
            text: !mx.synced ? "SYNCING" : win.find !== "" || win.unreadOnly || win.filterNet ? "NOTHING ON THIS LINE" : "NO CHATS — /LINKS TO CONNECT A NETWORK"
            color: Theme.faint
            font.family: Theme.fontDisplay
            font.pixelSize: Theme.szMicro
            font.letterSpacing: Theme.trkLabel
            font.capitalization: Theme.labelCase
        }
    }

    // ---- time axis ------------------------------------------------------------
    Repeater {
        model: [7, 3, 1, 0]
        Text {
            required property var modelData
            x: f.trackX + (1 - modelData / 7) * f.trackW - (modelData === 0 ? implicitWidth : modelData === 7 ? 0 : implicitWidth / 2)
            y: f.height - f.axisH + 4
            text: modelData === 0 ? "NOW" : "−" + modelData + "D"
            color: Theme.dim
            font.family: Theme.fontMono
            font.pixelSize: Theme.szMicro
        }
    }
}
