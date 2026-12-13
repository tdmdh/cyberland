// The field: one cell per thing, in bands. Main decides what a cell is (a
// process, a unit) and how it looks; this lays the cells out, draws them on
// one Canvas, and reports hover and clicks. The largest cell that fits every
// row in the height; a crosshair to both edges marks the lens.
//
//   cells: [{ key, band, color, alpha, hollow, lit }]   in display order
import QtQuick
import "./common"

Item {
    id: f

    property var    cells: []
    property string sel: ""
    readonly property string hover: f.hoverIndex >= 0 && f.hoverIndex < f.cells.length ? f.cells[f.hoverIndex].key : ""
    property int    hoverIndex: -1
    signal picked(string key)

    // Bands: consecutive runs of the same `band`, each under a label row.
    readonly property int labelH: 22
    readonly property var bands: {
        const out = [];
        f.cells.forEach((c, i) => {
            if (!out.length || out[out.length - 1].label !== c.band) out.push({ label: c.band, start: i, count: 0 });
            out[out.length - 1].count++;
        });
        return out;
    }
    function rowsFor(cols) { return f.bands.reduce((a, b) => a + Math.ceil(b.count / cols), 0); }
    readonly property int step: {
        for (let s = 30; s > 7; s--) {
            const c = Math.floor(f.width / s);
            if (c > 0 && f.rowsFor(c) * s + f.bands.length * f.labelH <= f.height) return s;
        }
        return 7;
    }
    readonly property int cell: f.step - (f.step >= 14 ? 3 : 2)
    readonly property int cols: Math.max(1, Math.floor(f.width / f.step))
    // Where each band's first row starts.
    readonly property var bandY: {
        const ys = [];
        let y = 0;
        for (const b of f.bands) { ys.push(y + f.labelH); y += f.labelH + Math.ceil(b.count / f.cols) * f.step; }
        ys.push(y);
        return ys;
    }
    readonly property int contentHeight: f.bandY.length ? f.bandY[f.bandY.length - 1] : 0
    readonly property var index: { const m = {}; f.cells.forEach((c, i) => m[c.key] = i); return m; }

    function bandOf(i) { for (let b = f.bands.length - 1; b >= 0; b--) if (i >= f.bands[b].start) return b; return 0; }
    function pos(i) {
        const b = f.bandOf(i), j = i - f.bands[b].start;
        return Qt.point(j % f.cols * f.step, f.bandY[b] + Math.floor(j / f.cols) * f.step);
    }
    function indexAt(x, y) {
        const c = Math.floor(x / f.step);
        if (x < 0 || c >= f.cols) return -1;
        for (let b = 0; b < f.bands.length; b++) {
            const top = f.bandY[b], rows = Math.ceil(f.bands[b].count / f.cols);
            if (y >= top && y < top + rows * f.step) {
                const j = Math.floor((y - top) / f.step) * f.cols + c;
                return j < f.bands[b].count ? f.bands[b].start + j : -1;
            }
        }
        return -1;
    }
    function move(by) {
        if (!f.cells.length) return;
        const i = f.sel in f.index ? f.index[f.sel] : 0;
        f.picked(f.cells[Math.max(0, Math.min(f.cells.length - 1, i + by))].key);
    }

    readonly property var paintKey: [Theme.modern, f.cells, f.cols, f.step, Theme.layer3]
    onPaintKeyChanged: canvas.requestPaint()

    Canvas {
        id: canvas
        width: f.width
        height: f.contentHeight
        onPaint: {
            const g = getContext("2d");
            g.reset();
            const c = f.cell;
            // Modern Cyber draws each cell a little rounded.
            const r = Theme.modern ? Math.min(3, c / 4) : 0;
            const cell = (x, y, s, stroke) => {
                if (r <= 0) { stroke ? g.strokeRect(x, y, s, s) : g.fillRect(x, y, s, s); return; }
                g.beginPath(); g.roundedRect(x, y, s, s, r, r);
                stroke ? g.stroke() : g.fill();
            };
            for (let i = 0; i < f.cells.length; i++) {
                const it = f.cells[i], pt = f.pos(i), dim = it.lit === false ? 0.18 : 1;
                if (it.hollow) {
                    g.globalAlpha = 0.9 * dim;
                    g.strokeStyle = it.color;
                    g.lineWidth = 1;
                    cell(pt.x + 0.5, pt.y + 0.5, c - 1, true);
                    continue;
                }
                // The socket, then the heat over it.
                g.globalAlpha = dim;
                g.fillStyle = Theme.layer3;
                cell(pt.x, pt.y, c, false);
                if (it.alpha > 0.01) {
                    g.globalAlpha = it.alpha * dim;
                    g.fillStyle = it.color;
                    cell(pt.x, pt.y, c, false);
                }
            }
        }
    }

    Repeater {
        model: f.bands
        Tag {
            required property var modelData
            required property int index
            y: f.bandY[index] - f.labelH + 4
            label: modelData.label + "  " + modelData.count
        }
    }

    Rectangle {
        visible: f.hoverIndex >= 0 && f.hover !== f.sel
        readonly property point p: f.hoverIndex >= 0 ? f.pos(f.hoverIndex) : Qt.point(0, 0)
        x: p.x - 2; y: p.y - 2
        width: f.cell + 4; height: f.cell + 4
        radius: Theme.modern ? 5 : 0
        color: "transparent"
        border.width: 1
        border.color: Theme.accentEdge
    }
    Item {
        id: mark
        visible: f.sel in f.index
        readonly property point p: visible ? f.pos(f.index[f.sel]) : Qt.point(0, 0)
        x: p.x; y: p.y
        Behavior on x { NumberAnimation { duration: Theme.morphMs; easing.type: Easing.OutCubic } }
        Behavior on y { NumberAnimation { duration: Theme.morphMs; easing.type: Easing.OutCubic } }
        Rectangle { x: -mark.x; y: f.cell / 2; width: f.cols * f.step; height: 1; color: Theme.accent; opacity: 0.3 }
        Rectangle { x: f.cell / 2; y: -mark.y; width: 1; height: f.contentHeight; color: Theme.accent; opacity: 0.3 }
        Rectangle { x: -3; y: -3; width: f.cell + 6; height: f.cell + 6; radius: Theme.modern ? 6 : 0; color: "transparent"; border.width: 1; border.color: Theme.text }
    }

    MouseArea {
        anchors.fill: canvas
        hoverEnabled: true
        cursorShape: f.hoverIndex >= 0 ? Qt.PointingHandCursor : Qt.CrossCursor
        onPositionChanged: mouse => f.hoverIndex = f.indexAt(mouse.x, mouse.y)
        onExited: f.hoverIndex = -1
        onClicked: mouse => {
            const i = f.indexAt(mouse.x, mouse.y);
            if (i >= 0) f.picked(f.cells[i].key);
        }
    }
}
