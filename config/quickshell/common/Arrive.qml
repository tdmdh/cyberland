// Modern Cyber's entrance for one row: when `entry` ticks (the view's
// onEntered, which the deck calls once per arrival), the row fades and slides
// in, 15ms after the row above it. Motion off, or Cyber 26: nothing.
//
//   delegate: Item { id: row; Arrive { target: row; index: row.index; entry: view.entry } }
//
// The slide is a Translate appended to the row's transforms, not its x, so it
// works wherever a positioner put the row. It owns the row's opacity while it
// runs, so the row must not bind its own.
import QtQuick
import "."

Item {
    id: a
    property Item target: parent
    property int  index: 0
    property int  entry: 0

    visible: false
    onEntryChanged: if (Theme.modern && Theme.motion && a.target) run.restart()

    Translate { id: shift }
    Component.onCompleted: {
        if (!a.target) return;
        const list = [];
        for (let i = 0; i < a.target.transform.length; i++) list.push(a.target.transform[i]);
        list.push(shift);
        a.target.transform = list;
    }

    SequentialAnimation {
        id: run
        PropertyAction { target: a.target; property: "opacity"; value: 0 }
        PauseAnimation { duration: 120 + Math.min(a.index, 20) * 15 }
        ParallelAnimation {
            NumberAnimation { target: a.target; property: "opacity"; to: 1; duration: Theme.easeMs; easing.type: Easing.OutCubic }
            NumberAnimation { target: shift; property: "x"; from: -8; to: 0; duration: Theme.easeMs; easing.type: Easing.OutCubic }
        }
    }
}
