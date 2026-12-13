// Modern Cyber's input well: the sunken, rounded ground under something you
// type into (the rule: what you type into is sunken, what you press is
// raised). Put it first inside the field's item, anchored a few px past its
// edges so the text keeps its place; the edge glows while `lit`. Cyber 26
// draws nothing.
//
//   Item { Well { anchors { fill: parent; margins: -6 } lit: field.activeFocus } ... }
import QtQuick
import "."

Rectangle {
    id: w
    property bool lit: false

    visible: Theme.modern
    radius: Theme.ctlRadius
    color: Theme.sunken
    border.width: w.lit ? 1 : 0
    border.color: Theme.accentEdge
    Glow { edge: true; radius: w.radius; on: w.lit; spread: 12 }
}
