// A section head: accent label, JP micro-label, and a hairline to the edge.
// Was ControlView's local `Sect`; promoted when qs-settings needed the same
// head on every page.
//
// Modern Cyber separates with space, not rules: a dim lowercase label sat at
// the bottom of a taller head, centred in the last 28px so a Btn beside it
// (anchored to the bottom) lines up. A `heading` (a lens's first section,
// naming the lens) becomes the Anurati title there, decoding on change.
import QtQuick
import "."

Item {
    id: sect
    property string label
    property string jp
    property bool   heading: false
    readonly property bool titled: Theme.modern && sect.heading
    width: parent ? parent.width : 0
    height: sect.titled ? 36 : Theme.modern ? 44 : 18

    Row {
        id: sectRow
        visible: !sect.titled
        anchors.left: parent.left
        anchors.verticalCenter: Theme.modern ? undefined : parent.verticalCenter
        anchors.bottom: Theme.modern ? parent.bottom : undefined
        anchors.bottomMargin: (28 - height) / 2
        spacing: 7
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: sect.label
            color: Theme.modern ? Theme.dim : Theme.accent
            font.family: Theme.fontDisplay
            font.pixelSize: Theme.szBody
            font.letterSpacing: Theme.trkWide
            font.weight: Font.Medium
            font.capitalization: Theme.labelCase
        }
        Text {
            visible: Theme.showJP
            anchors.verticalCenter: parent.verticalCenter
            text: sect.jp
            color: Theme.dim
            font.family: Theme.fontJP
            font.pixelSize: Theme.szMicro
        }
    }
    Rectangle {
        visible: !Theme.modern
        anchors.left: sectRow.right
        anchors.leftMargin: 12
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        height: 1
        color: Theme.line2
    }

    Loader {
        active: sect.titled
        anchors.left: parent.left
        anchors.top: parent.top
        sourceComponent: GlitchText {
            text: sect.label
            color: Theme.text
            fontFamily: Theme.fontTitle
            pixelSize: Theme.szLead
            letterSpacing: Theme.trkTitle
            weight: Font.Normal
        }
    }
}
