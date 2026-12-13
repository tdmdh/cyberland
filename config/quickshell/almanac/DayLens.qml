// The lens, zoomed in two steps from the year: the selected week day by day
// across every track, then the selected day itself, line by line. A cell in
// the week is lit against that track's busiest day of the week, not of the
// year: zoomed in, the question is how the days compare to each other.
import QtQuick
import "./common"

Flickable {
    id: lens
    contentHeight: col.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    readonly property int week0: win.week * 7
    readonly property int today: win.alm ? win.indexOf(win.alm.today) : 0
    readonly property int labelW: 92
    readonly property real cellW: (lens.width - lens.labelW) / 7

    Column {
        id: col
        width: lens.width
        spacing: Theme.pad

        Tag { label: "LENS"; jp: "鏡" }
        Column {
            spacing: 2
            Text {
                text: win.selDate ? ((s) => Theme.modern ? s : s.toUpperCase())(Qt.formatDate(win.dateAt(win.sel), "dddd")) : ""
                color: Theme.dim
                font.family: Theme.fontDisplay
                font.pixelSize: Theme.szBody
                font.letterSpacing: Theme.trkWide
            }
            GlitchText {
                text: win.selDate ? ((s) => Theme.modern ? s : s.toUpperCase())(Qt.formatDate(win.dateAt(win.sel), "d MMMM yyyy")) : ""
                color: Theme.text
                fontFamily: Theme.fontDisplay
                pixelSize: Theme.szLead * 2
                weight: Font.DemiBold
                letterSpacing: 0
            }
        }

        // ---- the week -------------------------------------------------------
        Section {
            width: col.width
            label: win.selDate ? "WEEK " + win.isoWeek(win.dateAt(win.sel)) + "  ·  "
                   + Qt.formatDate(win.dateAt(lens.week0), "d MMM").toUpperCase() + " – "
                   + Qt.formatDate(win.dateAt(lens.week0 + 6), "d MMM").toUpperCase() : ""
            jp: "週"
        }
        Row {
            x: lens.labelW
            Repeater {
                model: 7
                Text {
                    required property int index
                    width: lens.cellW
                    horizontalAlignment: Text.AlignHCenter
                    text: win.selDate ? Qt.formatDate(win.dateAt(lens.week0 + index), "ddd d").toUpperCase() : ""
                    color: lens.week0 + index === win.sel ? Theme.text : Theme.dim
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.szMicro
                }
            }
        }
        Repeater {
            model: win.alm ? win.alm.tracks : []
            Row {
                id: wrow
                required property var modelData
                readonly property var vals: [0, 1, 2, 3, 4, 5, 6].map(i => lens.week0 + i <= lens.today
                    ? (modelData.days[win.iso(win.dateAt(lens.week0 + i))] || 0) : -1)
                readonly property real peak: Math.max.apply(null, wrow.vals.concat([0]))
                opacity: win.solo === "" || win.solo === modelData.id ? 1 : 0.3
                Text {
                    width: lens.labelW
                    height: 22
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideRight
                    text: wrow.modelData.label
                    color: Theme.dim
                    font.family: Theme.fontDisplay
                    font.pixelSize: Theme.szMicro
                    font.letterSpacing: Theme.trkLabel
                }
                Repeater {
                    model: 7
                    Item {
                        required property int index
                        readonly property real v: wrow.vals[index]
                        width: lens.cellW
                        height: 22
                        visible: v >= 0
                        Rectangle {
                            anchors { fill: parent; margins: 1 }
                            radius: Theme.modern ? 3 : 0
                            color: parent.v > 0 ? Theme.accent : Theme.socket
                            opacity: parent.v > 0 ? 0.2 + 0.8 * parent.v / wrow.peak : 1
                        }
                        Rectangle {
                            anchors.fill: parent
                            visible: lens.week0 + index === win.sel
                            radius: Theme.modern ? 4 : 0
                            color: "transparent"
                            border.width: 1
                            border.color: Theme.text
                        }
                        Text {
                            anchors.centerIn: parent
                            visible: parent.v > 0
                            text: wrow.modelData.unit === "H" ? parent.v.toFixed(1) : "" + Math.round(parent.v)
                            color: parent.v / wrow.peak > 0.6 ? Theme.onAccent : Theme.text
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.szMicro
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.sel = lens.week0 + parent.index
                        }
                    }
                }
            }
        }

        // ---- the day --------------------------------------------------------
        Section { width: col.width; label: "THE DAY"; jp: "日" }
        Repeater {
            model: win.alm ? win.alm.tracks : []
            Column {
                required property var modelData
                readonly property real n: modelData.days[win.selDate] || 0
                readonly property var lines: modelData.detail[win.selDate] || []
                width: col.width
                spacing: 3
                visible: n > 0
                Row {
                    spacing: Theme.pad
                    Tag { label: modelData.label; jp: modelData.jp }
                    Text {
                        text: win.fmt(n, modelData.unit)
                        color: Theme.accent
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.szBody
                        font.weight: Font.Bold
                    }
                }
                Repeater {
                    model: lines
                    Text {
                        required property string modelData
                        width: col.width
                        elide: Text.ElideRight
                        text: modelData
                        color: Theme.dim
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.szMicro
                    }
                }
            }
        }
        Text {
            visible: win.alm !== null && win.alm.tracks.every(t => !t.days[win.selDate])
            text: "NOTHING ON RECORD"
            color: Theme.faint
            font.family: Theme.fontDisplay
            font.pixelSize: Theme.szMicro
            font.letterSpacing: Theme.trkLabel
            font.capitalization: Theme.labelCase
        }
    }
}
