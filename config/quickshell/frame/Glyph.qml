// The music spectrum as a 3x3 block glyph: three columns, cava's bands
// folded in (shell.qml's gSpectrum). The island's only glyph, because it is
// the only one that was data rather than a face for the mode.
//
// `cells` is nine values, row-major from the top-left: 0 is an unlit socket,
// anything else lights the cell. Patterns are built by the helpers in
// shell.qml. Nothing here animates: the glyph only
// moves when its caller rebinds `cells`, at cava's rate.
import QtQuick
import "./common"

Grid {
    id: glyph

    property var   cells: [0, 0, 0, 0, 1, 0, 0, 0, 0]
    property color tint: Theme.accent

    columns: 3
    spacing: 2
    anchors.verticalCenter: parent ? parent.verticalCenter : undefined

    Repeater {
        model: 9
        Rectangle {
            required property int index
            readonly property bool lit: (glyph.cells[index] || 0) > 0

            width: 6; height: 6
            // Modern Cyber: rounded cells; unlit ones are a flat step up, no edge.
            radius: Theme.modern ? 1.5 : 0
            color: lit ? glyph.tint : Theme.modern ? Theme.raisedHi : Theme.socket
            border.width: lit || Theme.modern ? 0 : 1
            border.color: Theme.edge

            // The top edge catches the light, as on the meters.
            Rectangle {
                visible: parent.lit && !Theme.modern
                anchors { top: parent.top; left: parent.left; right: parent.right }
                height: 1
                color: "#FFFFFF"
                opacity: 0.35
            }
        }
    }
}
