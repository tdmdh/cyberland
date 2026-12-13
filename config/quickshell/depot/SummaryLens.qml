// The lens with nothing under it (`all`, `explicit`, `aur`): what the lit set
// adds up to, and its heaviest packages -- the cells most worth a look.
import QtQuick
import "./common"

Item {
    id: lens

    readonly property var set: win.litPkgs
    readonly property real kib: lens.set.reduce((a, p) => a + p.kib, 0)
    readonly property var heavy: lens.set.slice().sort((a, b) => b.kib - a.kib).slice(0, 40)
    function size(kib) { return kib >= 1048576 ? (kib / 1048576).toFixed(1) + " GB" : kib >= 1024 ? Math.round(kib / 1024) + " MB" : kib + " KB"; }

    Tag {
        id: head
        label: ({ all: "EVERYTHING INSTALLED", explicit: "INSTALLED BY YOU", aur: "FROM THE AUR" })[win.filter] || win.filter.toUpperCase()
        jp: ({ all: "全体", explicit: "導入済", aur: "利用者" })[win.filter] || ""
        size: Theme.szBody
    }
    Flow {
        id: summary
        anchors { top: head.bottom; topMargin: Theme.pad; left: parent.left; right: parent.right }
        spacing: Theme.gutter * 2
        Cluster { label: "PACKAGES"; jp: "数"; value: "" + lens.set.length; alwaysOn: true }
        Cluster { label: "ON DISK"; jp: "容量"; value: lens.size(lens.kib); alwaysOn: true }
        Cluster { label: "UPDATES"; jp: "更新"; value: "" + lens.set.filter(p => win.upd[p.name]).length; alwaysOn: true }
    }
    Text {
        id: hint
        anchors { top: summary.bottom; topMargin: Theme.pad; left: parent.left; right: parent.right }
        wrapMode: Text.Wrap
        text: "CLICK A CELL OR USE THE ARROW KEYS TO MOVE THE LENS. TYPE ANYWHERE TO GIVE AN ORDER."
        color: Theme.faint
        font.family: Theme.fontDisplay
        font.pixelSize: Theme.szMicro
        font.letterSpacing: Theme.trkLabel
        font.capitalization: Theme.labelCase
    }

    Section { id: listHead; anchors.top: hint.bottom; anchors.topMargin: Theme.gutter; label: "HEAVIEST"; jp: "重量" }
    ListView {
        id: list
        anchors { top: listHead.bottom; topMargin: Theme.pad; left: parent.left; right: parent.right; bottom: parent.bottom }
        clip: true
        spacing: 1
        boundsBehavior: Flickable.StopAtBounds
        model: lens.heavy
        delegate: Row2 {
            required property var modelData
            width: list.width
            name: modelData.name
            meta: lens.size(modelData.kib) + (modelData.orphan ? "   ORPHAN" : "")
            onClicked: win.pick(modelData.name)
        }
    }
}
