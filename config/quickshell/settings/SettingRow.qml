// One setting: its name on the left, its control on the right, and a note
// under the name for whatever the control cannot say by itself. In a narrow
// lens the control goes under the name instead of beside it.
import QtQuick
import "./common"

Item {
    id: row

    property string label
    property string jp
    property string note: ""
    default property alias control: slot.data

    width: parent ? parent.width : 0
    readonly property bool stacked: row.width < slot.width + 320
    implicitHeight: row.stacked ? names.implicitHeight + Theme.gap + slot.height + Theme.gap
                                : Math.max(row.note !== "" ? 44 : 32, names.implicitHeight)
    height: implicitHeight

    Column {
        id: names
        width: row.stacked ? row.width : row.width - slot.width - Theme.gutter
        y: row.stacked ? 0 : (row.height - height) / 2
        spacing: 3
        Tag { label: row.label; jp: row.jp; size: Theme.szBody }
        Text {
            visible: row.note !== ""
            width: names.width
            wrapMode: Text.Wrap
            text: row.note
            color: Theme.faint
            font.family: Theme.fontDisplay
            font.pixelSize: Theme.szMicro
            font.letterSpacing: Theme.trkLabel
            font.capitalization: Theme.labelCase
        }
    }

    Item {
        id: slot
        x: row.stacked ? 0 : row.width - width
        y: row.stacked ? names.implicitHeight + Theme.gap : (row.height - height) / 2
        width: childrenRect.width
        height: childrenRect.height
    }
}
