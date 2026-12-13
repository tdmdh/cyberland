// One song in a list: number (or cover), title, artist, length.
import QtQuick
import "./common"

Rectangle {
    id: row
    property var  r
    property int  number: 0             // 0 = show the cover instead
    property bool current: false
    signal chosen()
    signal menu(real x, real y)         // right click, in window coordinates

    height: 44
    color: current ? Qt.rgba(win.tint.r, win.tint.g, win.tint.b, 0.12)
         : (hover.containsMouse ? Theme.cardHover : "transparent")
    Behavior on color { ColorAnimation { duration: Theme.easeFastMs } }

    Rectangle {   // playing marker
        visible: row.current
        width: 3; height: parent.height
        color: win.tint
    }
    Item {
        id: lead
        x: 10
        width: 36; height: parent.height
        Text {
            anchors.centerIn: parent
            visible: row.number > 0
            text: row.current && win.playing ? "▶" : row.number
            color: row.current ? win.tint : Theme.dim
            font.family: Theme.fontMono
            font.pixelSize: Theme.szBody
        }
        Image {
            anchors.centerIn: parent
            visible: row.number === 0
            width: 34; height: 34
            source: row.r && row.number === 0 ? row.r.art.replace("400x400", "80x80") : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }
    }
    Column {
        anchors.left: lead.right
        anchors.leftMargin: 10
        anchors.right: dur.left
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: 1
        Row {
            width: parent.width
            spacing: 6
            Text {
                width: Math.min(implicitWidth, parent.width - (badge.visible ? 18 : 0))
                text: row.r ? row.r.title : ""
                color: row.current ? win.tint : Theme.text
                font.family: Theme.fontDisplay
                font.pixelSize: Theme.szBody + 1
                font.weight: Font.Medium
                elide: Text.ElideRight
            }
            Rectangle {
                id: badge
                visible: row.r && row.r.explicit
                anchors.verticalCenter: parent.verticalCenter
                width: 12; height: 12
                color: Theme.line2
                Text { anchors.centerIn: parent; text: "E"; color: Theme.dim; font.pixelSize: 8; font.bold: true }
            }
        }
        Text {
            width: parent.width
            text: row.r ? row.r.sub + (row.r.album && row.number === 0 ? "  ·  " + row.r.album : "") : ""
            color: Theme.dim
            font.family: Theme.fontDisplay
            font.pixelSize: Theme.szBody
            elide: Text.ElideRight
        }
    }
    Text {
        id: dur
        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        text: row.r && row.r.duration > 0 ? Math.floor(row.r.duration / 60) + ":" + String(Math.floor(row.r.duration % 60)).padStart(2, "0") : ""
        color: Theme.dim
        font.family: Theme.fontMono
        font.pixelSize: Theme.szBody
    }
    MouseArea {
        id: hover
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: mouse => {
            if (mouse.button !== Qt.RightButton) return row.chosen();
            const p = mapToItem(null, mouse.x, mouse.y);
            row.menu(p.x, p.y);
        }
    }
}
