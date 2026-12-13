// Almanac: a year of what this machine knows about each day, one heatmap per
// source, all on the same 53-week grid so a column reads as one week across
// every track. hypr/bin/almanac-scan does the counting; this only draws.
//
// On the Signal Field direction (see depot/Main.qml): the tracks are the
// field, the selected week is a column through all of them, and the lens
// beside it zooms in -- that week day by day across every track, then the
// day itself. Orders go through the conduit. No chassis: the tile is the frame.
import QtQuick
import QtQuick.Window
import Quickshell
import Quickshell.Io
import "./common"

Window {
    id: win
    width: 1300
    height: 900
    visible: true
    title: "Almanac"
    color: "transparent"

    property var alm: null               // almanac-scan's output (not `data`: Window has one)
    property string scannedAt: ""
    property int sel: -1                 // selected day, as an index from data.from
    property string solo: ""             // a track id: the field lights only that track
    property string note: ""             // the conduit's answer to the last order
    property string hover: ""            // what the pointer is over, for the ruler

    // Cells fill the field's width, within reason: 53 columns plus the
    // weekday marks.
    readonly property int step: Math.max(10, Math.min(22, Math.floor((fieldBox.width - 40) / 53)))
    readonly property int cell: win.step - 3
    readonly property int days: 53 * 7

    Process {
        id: scan
        running: true
        command: [Quickshell.env("HOME") + "/.config/hypr/bin/almanac-scan"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { win.alm = JSON.parse(text); } catch (e) { return; }
                win.scannedAt = Qt.formatTime(new Date(), "HH:mm");
                if (win.sel < 0) win.sel = win.indexOf(win.alm.today);
            }
        }
    }

    // Local-calendar arithmetic only: a Date built from y/m/d+i never lands
    // on the wrong day across a DST change, an epoch-ms step can.
    function dateAt(i) {
        const p = win.alm.from.split("-").map(Number);
        return new Date(p[0], p[1] - 1, p[2] + i);
    }
    function iso(d) { return Qt.formatDate(d, "yyyy-MM-dd"); }
    function indexOf(s) {
        const p = s.split("-").map(Number), f = win.alm.from.split("-").map(Number);
        return Math.round((new Date(p[0], p[1] - 1, p[2]) - new Date(f[0], f[1] - 1, f[2])) / 86400000);
    }
    function move(by) {
        if (!win.alm) return;
        const t = win.indexOf(win.alm.today);
        win.sel = Math.max(0, Math.min(t, win.sel + by));
    }
    readonly property string selDate: win.alm && win.sel >= 0 ? win.iso(win.dateAt(win.sel)) : ""
    readonly property int week: win.sel >= 0 ? Math.floor(win.sel / 7) : -1

    // ISO 8601 week number: the week with the year's first Thursday is 1.
    function isoWeek(d) {
        const t = new Date(d.getFullYear(), d.getMonth(), d.getDate() + 3 - (d.getDay() + 6) % 7);
        const y1 = new Date(t.getFullYear(), 0, 4);
        return 1 + Math.round(((t - y1) / 86400000 - 3 + (y1.getDay() + 6) % 7) / 7);
    }

    function fmt(n, unit) {
        const v = unit === "H" ? n.toFixed(1) : "" + Math.round(n);
        return unit ? v + " " + unit : v;
    }
    function track(id) { return win.alm ? win.alm.tracks.find(t => t.id === id) : null; }

    // ---- the conduit's language --------------------------------------------
    //   today | busiest | rescan | all
    //   <track>              light only that track (again: all of them)
    //   2026-03-12 | 03-12   go to that day
    function exec(line) {
        const s = line.trim().toLowerCase();
        win.note = "";
        if (s === "" || !win.alm) return;
        if (s === "today") return win.move(win.indexOf(win.alm.today) - win.sel);
        if (s === "rescan") { scan.running = true; return; }
        if (s === "all") { win.solo = ""; return; }
        if (s === "busiest") {
            // The solo track's biggest day; with none, the day the most
            // tracks have anything on record.
            const t = win.track(win.solo), score = {};
            for (const tr of (t ? [t] : win.alm.tracks))
                for (const d in tr.days) score[d] = (score[d] || 0) + (t ? tr.days[d] : 1);
            const best = Object.keys(score).sort((a, b) => score[b] - score[a])[0];
            if (best) win.sel = win.indexOf(best);
            return;
        }
        if (win.track(s)) { win.solo = win.solo === s ? "" : s; return; }
        const m = s.match(/^(?:(\d{4})-)?(\d{1,2})-(\d{1,2})$/);
        if (m) {
            const today = win.alm.today.split("-").map(Number);
            let y = m[1] ? +m[1] : today[0];
            // A month-day with no year means the last one on record.
            if (!m[1] && (+m[2] > today[1] || (+m[2] === today[1] && +m[3] > today[2]))) y--;
            const i = win.indexOf(win.iso(new Date(y, +m[2] - 1, +m[3])));
            if (i >= 0 && i <= win.indexOf(win.alm.today)) { win.sel = i; return; }
            win.note = "OUTSIDE THE YEAR ON RECORD";
            return;
        }
        win.note = "NO TRACK OR DAY CALLED " + s.toUpperCase();
    }

    // Orders from anywhere: hypr/bin/qs-do almanac <order>
    Remote { app: "almanac"; ready: win.alm !== null; onCommand: line => { win.exec(line); raise(); } }

    Shortcut { sequence: "Left";   onActivated: win.move(-7) }
    Shortcut { sequence: "Right";  onActivated: win.move(7) }
    Shortcut { sequence: "Up";     onActivated: win.move(-1) }
    Shortcut { sequence: "Down";   onActivated: win.move(1) }
    Shortcut { sequence: "Ctrl+R"; onActivated: scan.running = true }
    Shortcut { sequence: "/";      onActivated: conduit.focusInput() }

    // ---- drawing ----------------------------------------------------------
    // Modern Cyber: the slab; Hyprland rounds the window to Theme.radius (rules.lua).
    Rectangle { anchors.fill: parent; radius: Theme.radius; color: Theme.modern ? Theme.slab : Theme.card }

    // Typing anywhere is an order.
    Item {
        id: keys
        focus: true
        Keys.onPressed: event => {
            if (event.text.length === 1 && event.text >= " " && !(event.modifiers & Qt.ControlModifier)) {
                conduit.text += event.text;
                conduit.focusInput();
                event.accepted = true;
            }
        }
    }

    EdgeRuler {
        id: ruler
        width: parent.width
        cells: win.alm ? [
            ["FROM", win.alm.from],
            ["TO", win.alm.today],
            ["TRACKS", win.solo ? win.solo.toUpperCase() : "" + win.alm.tracks.length],
            ["LENS", win.selDate ? "W" + win.isoWeek(win.dateAt(win.sel)) + " · " + win.selDate : "--"]
        ] : [["SCANNING", ""]]
        readout: win.hover
    }

    Item {
        id: body
        anchors { top: ruler.bottom; bottom: conduit.top; left: parent.left; right: parent.right }
        readonly property bool wide: win.width >= 1200
        readonly property int lensW: 440

        // ---- the field: every track -----------------------------------------
        Flickable {
            id: fieldBox
            x: Theme.gutter
            y: Theme.gutter
            width: body.wide ? body.width - body.lensW - 2 * Theme.gutter : body.width - 2 * Theme.gutter
            height: body.wide ? body.height - 2 * Theme.gutter : Math.round(body.height * 0.5) - Theme.gutter
            contentHeight: trackCol.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: trackCol
                width: fieldBox.width
                spacing: Theme.gutter

                // Month marks, over the column where each month starts.
                Item {
                    width: parent.width
                    height: 14
                    Repeater {
                        model: win.alm ? 53 : 0
                        Text {
                            required property int index
                            readonly property var d: win.dateAt(index * 7)
                            // The first column only if its month runs on a few
                            // weeks; otherwise it collides with the next label.
                            visible: index === 0 ? win.dateAt(21).getMonth() === d.getMonth()
                                                 : win.dateAt(index * 7 - 7).getMonth() !== d.getMonth()
                            x: 40 + index * win.step
                            text: Qt.formatDate(d, "MMM").toUpperCase()
                            color: Theme.dim
                            font.family: Theme.fontDisplay
                            font.pixelSize: Theme.szMicro
                            font.letterSpacing: Theme.trkLabel
                            font.capitalization: Theme.labelCase
                        }
                    }
                }

                Repeater {
                    model: win.alm ? win.alm.tracks : []
                    Track { required property var modelData; tr: modelData }
                }
            }

            // The lens's week: one column through every track.
            Rectangle {
                visible: win.week >= 0
                x: 40 + win.week * win.step - 3
                y: 14
                width: win.cell + 6
                height: trackCol.height - 14
                radius: Theme.modern ? 6 : 0
                color: Theme.accentWash
                border.width: Theme.modern ? 0 : 1
                border.color: Theme.accentEdge
                Behavior on x { NumberAnimation { duration: Theme.morphMs; easing.type: Easing.OutCubic } }
            }
        }

        // ---- the lens: the week, then the day --------------------------------
        Item {
            id: lensBox
            x: body.wide ? body.width - body.lensW : 0
            y: body.wide ? 0 : fieldBox.y + fieldBox.height + Theme.gutter
            width: body.wide ? body.lensW : body.width
            height: body.height - y

            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Theme.accentWash }
                    GradientStop { position: 0.4; color: "transparent" }
                }
            }
            Rectangle { width: body.wide ? 1 : parent.width; height: body.wide ? parent.height : 1; color: Theme.line2 }

            DayLens {
                anchors { fill: parent; margins: Theme.gutter }
                visible: win.alm !== null
            }
        }
    }

    Conduit {
        id: conduit
        // Modern Cyber: a thin bar Theme.barInset inside the window.
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: Theme.modern ? Theme.barInset : 0 }
        placeholder: "TYPE A TRACK, A DAY (03-12), TODAY OR BUSIEST"
        verbs: [
            { key: "today", label: "" },
            { key: "busiest", label: win.solo ? win.solo : "" },
            { key: "all", label: "", active: win.solo === "" }
        ].concat((win.alm ? win.alm.tracks : []).map(t => ({ key: t.id, label: "" + Object.keys(t.days).length, active: win.solo === t.id })))
         .concat([{ key: "rescan", label: win.scannedAt || "…" }])
        status: "← →  WEEK    ↑ ↓  DAY"
        tail: win.note !== "" ? win.note : scan.running ? "scanning" : "scanned " + win.scannedAt
        tailColor: win.note !== "" ? Theme.warn : Theme.dim
        onCommand: line => { win.exec(line); keys.forceActiveFocus(); }
        onVerb: key => win.exec(key)
        onCleared: { win.solo = ""; keys.forceActiveFocus(); }
    }

    // `qs-almanac --selftest` (apphost/selftest.sh): wait for one scan, check
    // the day arithmetic and the conduit's date parsing, quit.
    Timer {
        running: Qt.application.arguments.indexOf("--selftest") >= 0
        interval: 2500
        onTriggered: {
            if (!win.alm || win.alm.tracks.length === 0) console.error("selftest: almanac-scan gave nothing");
            else if (win.iso(win.dateAt(0)) !== win.alm.from || win.indexOf(win.alm.from) !== 0)
                console.error("selftest: day arithmetic is off");
            else {
                win.exec(win.alm.from);
                if (win.sel !== 0) console.error("selftest: a full date did not move the lens");
                win.exec(win.alm.today.slice(5));
                if (win.selDate !== win.alm.today) console.error("selftest: a month-day did not land on the last one on record");
                win.exec(win.alm.tracks[0].id);
                if (win.solo !== win.alm.tracks[0].id) console.error("selftest: a track name did not solo it");
                win.exec("busiest");
                if (win.isoWeek(new Date(2027, 0, 3)) !== 53 || win.isoWeek(new Date(2025, 11, 29)) !== 1)
                    console.error("selftest: ISO week numbers are off");
            }
            Qt.quit();
        }
    }
}
