// The top edge of an app as an instrument: what the field holds and where the
// lens is, as label/value pairs over a row of ticks. Replaces a title bar --
// coordinates instead of a name, because the window already has one.
//
//   cells: [[label, value], ...]    readout: pinned to the right edge
import QtQuick
import "."

Item {
    id: er

    property var    cells: []
    property string readout: ""

    implicitHeight: 26

    Row {
        anchors { left: parent.left; leftMargin: Theme.pad; verticalCenter: parent.verticalCenter }
        spacing: Theme.gutter
        Repeater {
            model: er.cells
            Readout {
                required property var modelData
                label: modelData[0]
                value: modelData[1]
            }
        }
    }
    Text {
        anchors { right: parent.right; rightMargin: Theme.pad; verticalCenter: parent.verticalCenter }
        width: Math.min(implicitWidth, er.width / 2)
        horizontalAlignment: Text.AlignRight
        elide: Text.ElideLeft
        text: er.readout
        color: Theme.text
        font.family: Theme.fontMono
        font.pixelSize: Theme.szMicro
    }

    // Ticks along the bottom: every 12px, a longer one every 120. Not in
    // Modern Cyber: space separates, nothing is ruled off.
    Repeater {
        model: Theme.modern ? 0 : Math.ceil(er.width / 12)
        Rectangle {
            required property int index
            x: index * 12
            width: 1
            height: index % 10 === 0 ? 5 : 3
            y: er.height - height
            color: Theme.edge
        }
    }
    Rectangle { visible: !Theme.modern; anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.line2 }
}
