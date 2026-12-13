// The lens with nothing picked: in the process field, the hottest dozen by
// the current heat; in the unit field, what failed, then the counts.
import QtQuick
import "./common"

Item {
    id: lens

    readonly property var hottest: win.procs.filter(p => !p.kernel || win.showKernel)
        .slice().sort((a, b) => win.heat === "cpu" ? b.cpu - a.cpu : b.rss - a.rss).slice(0, 14)

    Tag { id: head; label: win.mode === "procs" ? "HOTTEST BY " + win.heat.toUpperCase() : "UNITS"; jp: "熱"; size: Theme.szBody }

    // ---- processes ---------------------------------------------------------------
    ListView {
        anchors { top: head.bottom; topMargin: Theme.pad; left: parent.left; right: parent.right; bottom: parent.bottom }
        visible: win.mode === "procs"
        clip: true
        spacing: 1
        boundsBehavior: Flickable.StopAtBounds
        model: lens.hottest
        delegate: Item {
            id: row
            required property var modelData
            width: ListView.view.width
            height: 34
            readonly property real share: win.heatOf(modelData)
            Rectangle {     // the heat, as a bar behind the row
                width: parent.width * row.share
                height: parent.height
                color: win.heat === "cpu" ? Theme.level(Math.round(row.modelData.cpu)) : Theme.accent
                opacity: 0.14
            }
            Rectangle { anchors.fill: parent; color: rm.containsMouse ? Theme.cardHover : "transparent" }
            Text {
                x: Theme.pad
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width * 0.45
                elide: Text.ElideRight
                text: row.modelData.comm
                color: Theme.text
                font.family: Theme.fontMono
                font.pixelSize: Theme.szBody
                font.weight: Font.Bold
            }
            Text {
                anchors { right: parent.right; rightMargin: Theme.pad; verticalCenter: parent.verticalCenter }
                text: row.modelData.pid + "    " + win.pct(row.modelData.cpu) + "    " + Math.round(row.modelData.rss / 1024) + " MB"
                color: Theme.dim
                font.family: Theme.fontMono
                font.pixelSize: Theme.szMicro
            }
            MouseArea { id: rm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.pick("" + row.modelData.pid) }
        }
    }

    // ---- units ------------------------------------------------------------------
    Column {
        anchors { top: head.bottom; topMargin: Theme.pad; left: parent.left; right: parent.right }
        visible: win.mode === "units"
        spacing: Theme.pad
        Flow {
            width: parent.width
            spacing: Theme.gutter * 2
            Cluster { label: "RUNNING"; jp: "稼働"; value: "" + win.units.filter(u => u.sub === "running").length; alwaysOn: true }
            Cluster { label: "INACTIVE"; jp: "停止"; value: "" + win.units.filter(u => u.active === "inactive").length; alwaysOn: true }
            Cluster { label: "FAILED"; jp: "故障"; value: "" + win.failed.length; valueColor: win.failed.length ? Theme.alert : Theme.text; alwaysOn: true }
        }
        Section { width: parent.width; label: "FAILED"; jp: "故障" }
        Text {
            visible: win.failed.length === 0
            text: "NOTHING HAS FAILED"
            color: Theme.faint
            font.family: Theme.fontDisplay
            font.pixelSize: Theme.szMicro
            font.letterSpacing: Theme.trkLabel
            font.capitalization: Theme.labelCase
        }
        Repeater {
            model: win.failed
            Text {
                required property var modelData
                text: modelData.name + (modelData.user ? "   USER" : "   SYSTEM")
                color: Theme.alert
                font.family: Theme.fontMono
                font.pixelSize: Theme.szBody
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.openUnit(modelData.name, modelData.user) }
            }
        }
        Text {
            width: parent.width
            wrapMode: Text.Wrap
            text: "A HOLLOW CELL IS INACTIVE, A BRIGHT ONE RUNNING, A DIM ONE DONE (EXITED). RED IS FAILED."
            color: Theme.faint
            font.family: Theme.fontDisplay
            font.pixelSize: Theme.szMicro
            font.letterSpacing: Theme.trkLabel
            font.capitalization: Theme.labelCase
        }
    }
}
