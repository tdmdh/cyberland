// One source's year: a label, its totals, and 53 weeks of cells. A cell is
// lit in four steps by the track's own quartiles, so a quiet track still
// shows its busiest days rather than reading as uniformly dim. With another
// track soloed this one dims, but keeps its place: a field never reflows.
import QtQuick
import "./common"

Column {
    id: t

    property var tr

    spacing: Theme.gap + 2
    opacity: win.solo === "" || win.solo === t.tr.id ? 1 : 0.22
    Behavior on opacity { NumberAnimation { duration: Theme.easeMs } }

    readonly property var values: Object.keys(t.tr.days).map(k => t.tr.days[k]).sort((a, b) => a - b)
    readonly property real total: t.values.reduce((a, b) => a + b, 0)
    function q(p) { return t.values.length ? t.values[Math.floor(p * (t.values.length - 1))] : 0; }
    readonly property var cuts: [t.q(0.25), t.q(0.5), t.q(0.75)]
    function level(n) {
        if (!(n > 0)) return 0;
        return n <= t.cuts[0] ? 1 : n <= t.cuts[1] ? 2 : n <= t.cuts[2] ? 3 : 4;
    }

    Row {
        spacing: Theme.pad
        Item {   // the label solos the track
            width: tag.implicitWidth; height: tag.implicitHeight
            anchors.verticalCenter: parent.verticalCenter
            Tag { id: tag; label: t.tr.label; jp: t.tr.jp }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.exec(t.tr.id) }
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: t.values.length === 0 ? "NO RECORD YET"
                : win.fmt(t.total, t.tr.unit) + "  ·  " + t.values.length + " DAYS"
            color: t.values.length === 0 ? Theme.faint : Theme.dim
            font.family: Theme.fontMono
            font.pixelSize: Theme.szMicro
        }
    }

    Item {
        width: 40 + 53 * win.step
        height: 7 * win.step

        // Weekday marks: M, W, F are enough to find any row.
        Repeater {
            model: [["M", 0], ["W", 2], ["F", 4]]
            Text {
                required property var modelData
                y: modelData[1] * win.step
                height: win.cell
                verticalAlignment: Text.AlignVCenter
                text: modelData[0]
                color: Theme.faint
                font.family: Theme.fontMono
                font.pixelSize: Theme.szMicro
            }
        }

        Repeater {
            model: win.days
            Rectangle {
                required property int index
                readonly property string date: win.iso(win.dateAt(index))
                readonly property bool future: date > win.alm.today
                readonly property int lv: t.level(t.tr.days[date])
                x: 40 + Math.floor(index / 7) * win.step
                y: (index % 7) * win.step
                width: win.cell
                height: win.cell
                radius: Theme.modern ? Math.min(3, win.cell / 4) : 0
                visible: !future
                color: lv === 0 ? Theme.socket : Theme.accent
                opacity: lv === 0 ? 1 : [0, 0.3, 0.55, 0.8, 1][lv]
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: win.sel = index
                    onEntered: win.hover = t.tr.label + "   " + parent.date + "   "
                                         + (t.tr.days[parent.date] ? win.fmt(t.tr.days[parent.date], t.tr.unit) : "NOTHING")
                    onExited: if (win.hover.startsWith(t.tr.label + "   " + parent.date)) win.hover = ""
                }
            }
        }

        // The selection is drawn over the grid, not on the cell: a cell's
        // opacity is its level, and would fade its own outline with it.
        Rectangle {
            visible: win.sel >= 0
            x: 40 + Math.floor(win.sel / 7) * win.step - 2
            y: (win.sel % 7) * win.step - 2
            width: win.cell + 4
            height: win.cell + 4
            radius: Theme.modern ? 5 : 0
            color: "transparent"
            border.width: 1
            border.color: Theme.text
        }
    }
}
