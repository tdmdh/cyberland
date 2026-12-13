// A cover with its title under it: an album, playlist, artist or station.
import QtQuick
import "./common"

Item {
    id: tile
    property var  r                     // a bridge.js row
    property int  size: 168
    signal chosen()
    signal menu(real x, real y)         // right click, in window coordinates

    width: size
    height: size + 46

    Rectangle {
        id: cover
        width: tile.size
        height: tile.size
        radius: Theme.ctlRadius
        color: Theme.layer2
        border.width: Theme.modern ? 0 : 1
        border.color: hover.containsMouse ? win.tint : Theme.line2
        Behavior on border.color { ColorAnimation { duration: Theme.easeFastMs } }
        Glow { edge: true; radius: cover.radius; color: win.tint; on: hover.containsMouse; spread: 12 }
        Art {
            anchors.fill: parent
            radius: cover.radius
            source: tile.r ? tile.r.art : ""
            sourceSize: Qt.size(tile.size * 2, tile.size * 2)
        }
        Rectangle {   // kind tag
            anchors { left: parent.left; bottom: parent.bottom; margins: 6 }
            visible: tile.r && tile.r.kind !== "albums"
            width: kindText.implicitWidth + 10
            height: 16
            color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.85)
            Text {
                id: kindText
                anchors.centerIn: parent
                text: tile.r ? tile.r.kind.replace(/s$/, "").toUpperCase() : ""
                color: win.tint
                font.family: Theme.fontDisplay
                font.pixelSize: Theme.szMicro
                font.letterSpacing: Theme.trkLabel
                font.capitalization: Theme.labelCase
                font.weight: Font.Bold
            }
        }
    }
    Text {
        anchors.top: cover.bottom
        anchors.topMargin: 7
        width: tile.size
        text: tile.r ? tile.r.title : ""
        color: Theme.text
        font.family: Theme.fontDisplay
        font.pixelSize: Theme.szBody + 1
        font.weight: Font.DemiBold
        elide: Text.ElideRight
    }
    Text {
        anchors.top: cover.bottom
        anchors.topMargin: 25
        width: tile.size
        text: tile.r ? tile.r.sub : ""
        color: Theme.dim
        font.family: Theme.fontDisplay
        font.pixelSize: Theme.szBody
        elide: Text.ElideRight
    }
    MouseArea {
        id: hover
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: mouse => {
            if (mouse.button !== Qt.RightButton) return tile.chosen();
            const p = mapToItem(null, mouse.x, mouse.y);
            tile.menu(p.x, p.y);
        }
    }
}
