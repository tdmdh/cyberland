// One modal over the field: a keybind brings it up, it does one thing, and it
// goes again -- Esc, a click outside, or its own commit closes it. The field
// stays the only thing on screen the rest of the time.
//
//   shown        open or not (the app owns which one)
//   title, side  the decrypting heading, and what it is aimed at, right of it
//   hint         the keys, along the bottom edge
//   children     stack in a column between the two
import QtQuick
import "./common"

Item {
    id: m

    property bool   shown: false
    property string title: ""
    property string side: ""
    property color  sideColor: Theme.dim
    property string hint: ""
    property int    cardW: Math.min(760, width - 2 * Theme.gutter)
    default property alias content: body.data
    signal dismissed()

    anchors.fill: parent
    visible: opacity > 0
    opacity: m.shown ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Theme.easeMs; easing.type: Easing.OutCubic } }
    onShownChanged: if (m.shown) heading.trigger()

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.45)
        MouseArea { anchors.fill: parent; onClicked: m.dismissed() }
    }

    Rectangle {
        id: card
        width: m.cardW
        height: col.implicitHeight + 2 * Theme.pad
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(m.height * 0.14) + (m.shown ? 0 : 10)
        Behavior on y { NumberAnimation { duration: Theme.easeMs; easing.type: Easing.OutCubic } }
        color: Qt.rgba(Theme.layer1.r, Theme.layer1.g, Theme.layer1.b, 0.96)
        radius: Theme.radius
        border.width: Theme.modern ? 0 : 1
        border.color: Theme.accentEdge
        MouseArea { anchors.fill: parent }        // a click on the card is not a click outside

        Column {
            id: col
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: Theme.pad }
            spacing: Theme.pad

            Item {
                width: parent.width
                height: heading.implicitHeight
                GlitchText {
                    id: heading
                    text: m.title
                    pixelSize: Theme.szValue
                }
                Text {
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    width: Math.min(implicitWidth, parent.width - heading.implicitWidth - Theme.gutter)
                    horizontalAlignment: Text.AlignRight
                    elide: Text.ElideLeft
                    text: m.side
                    color: m.sideColor
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.szMicro
                }
            }
            Rectangle { visible: !Theme.modern; width: parent.width; height: 1; color: Theme.line2 }
            Column {
                id: body
                width: parent.width
                spacing: Theme.pad
            }
            Text {
                width: parent.width
                visible: m.hint !== ""
                text: m.hint
                elide: Text.ElideRight
                color: Theme.faint
                font.family: Theme.fontDisplay
                font.pixelSize: Theme.szMicro
                font.letterSpacing: Theme.trkLabel
                font.capitalization: Theme.labelCase
            }
        }
    }
}
