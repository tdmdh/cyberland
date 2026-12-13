// A list row: name and its detail on the left, whatever controls on the right.
import QtQuick
import "./common"

Rectangle {
    id: r
    property string name
    property string sub: ""
    property string meta: ""
    property bool   selected: false
    // Modern Cyber: a row that needs noticing lights its edge in `litColor`.
    // (A child Glow would land in the controls slot, so it is a property.)
    property bool   lit: false
    property color  litColor: Theme.accent
    default property alias controls: slot.data
    signal clicked()
    // Name and meta share what the controls leave; meta gets at most 40%.
    readonly property real avail: r.width - 3 * Theme.pad - slot.width

    height: r.sub !== "" ? 42 : 30
    radius: Theme.ctlRadius
    color: Theme.modern ? (r.selected ? Theme.raisedHi : m.containsMouse ? Theme.raised : "transparent")
         : r.selected ? Theme.cardActive : (m.containsMouse ? Theme.cardHover : "transparent")
    border.width: r.selected && !Theme.modern ? 1 : 0
    border.color: Theme.accentEdge

    Glow { edge: true; radius: r.radius; color: r.litColor; on: r.lit; spread: 10 }
    MouseArea { id: m; anchors.fill: parent; hoverEnabled: true; onClicked: r.clicked() }

    Column {
        anchors { left: parent.left; leftMargin: Theme.pad; right: slot.left; rightMargin: Theme.pad; verticalCenter: parent.verticalCenter }
        spacing: 2
        Row {
            spacing: Theme.pad
            Text {
                id: nameText
                width: Math.min(implicitWidth, r.avail - Math.min(metaText.implicitWidth, r.avail * 0.4) - Theme.pad)
                elide: Text.ElideRight
                text: r.name
                color: Theme.text
                font.family: Theme.fontMono
                font.pixelSize: Theme.szBody
                font.weight: Font.Bold
            }
            Text {
                id: metaText
                width: Math.min(implicitWidth, r.avail - nameText.width - Theme.pad)
                elide: Text.ElideMiddle
                text: r.meta
                color: Theme.dim
                font.family: Theme.fontMono
                font.pixelSize: Theme.szMicro
            }
        }
        Text {
            visible: r.sub !== ""
            width: parent.width
            elide: Text.ElideRight
            text: r.sub
            color: Theme.faint
            font.family: Theme.fontDisplay
            font.pixelSize: Theme.szMicro
        }
    }
    Row {
        id: slot
        anchors { right: parent.right; rightMargin: Theme.pad; verticalCenter: parent.verticalCenter }
        spacing: Theme.gap
    }
}
