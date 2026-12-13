// The field: every installed package as one cell, in pacman's name order,
// with the AUR as its own band below. One Canvas draws them all -- 1,300
// Rectangles would be 1,300 items to lay out for what is a picture. Hover and
// the selection are items over it, so the crosshair can travel without the
// field repainting under it.
//
// A cell says what the package is by shape and brightness: lit = has an
// update, bright = installed by you, dim = pulled in as a dependency, hollow =
// orphan. A filter lights its set and dims everything else rather than
// hiding it, so a cell never moves.
import QtQuick
import "./common"

Item {
    id: f

    property var    packages: []        // depot installed
    property var    updates: ({})       // name -> { old, new }
    property var    lit: null           // name -> true for the filter's set; null: all of them
    property string sel: ""
    readonly property string hover: hoverIndex >= 0 ? f.at(hoverIndex).name : ""
    property int    hoverIndex: -1

    signal picked(string name)
    signal typed(string text)           // a printable key while the field has focus

    readonly property var repo: f.packages.filter(p => !p.aur)
    readonly property var aur: f.packages.filter(p => p.aur)
    readonly property var index: {
        const m = {};
        f.repo.forEach((p, i) => m[p.name] = i);
        f.aur.forEach((p, i) => m[p.name] = f.repo.length + i);
        return m;
    }
    readonly property int count: f.packages.length
    readonly property int band: f.aur.length > 0 ? 24 : 0   // the gap and label above the AUR band

    // The largest cell that fits every row in the height we were given;
    // below 6px the field scrolls instead.
    readonly property int step: {
        for (let s = 22; s > 6; s--) {
            const c = Math.floor(f.width / s);
            if (c > 0 && (Math.ceil(f.repo.length / c) + Math.ceil(f.aur.length / c)) * s + f.band <= f.height) return s;
        }
        return 6;
    }
    readonly property int cell: f.step - (f.step >= 12 ? 3 : 2)
    readonly property int cols: Math.max(1, Math.floor(f.width / f.step))
    readonly property int repoRows: Math.ceil(f.repo.length / f.cols)
    readonly property int contentHeight: (f.repoRows + Math.ceil(f.aur.length / f.cols)) * f.step + f.band

    function at(i) { return i < f.repo.length ? f.repo[i] : f.aur[i - f.repo.length]; }
    function pos(i) {
        if (i < f.repo.length) return Qt.point(i % f.cols * f.step, Math.floor(i / f.cols) * f.step);
        const j = i - f.repo.length;
        return Qt.point(j % f.cols * f.step, (f.repoRows + Math.floor(j / f.cols)) * f.step + f.band);
    }
    function indexAt(x, y) {
        const c = Math.floor(x / f.step);
        if (x < 0 || c >= f.cols) return -1;
        if (y < f.repoRows * f.step) {
            const i = Math.floor(y / f.step) * f.cols + c;
            return i < f.repo.length ? i : -1;
        }
        const r = Math.floor((y - f.repoRows * f.step - f.band) / f.step);
        const j = r * f.cols + c;
        return r >= 0 && j < f.aur.length ? f.repo.length + j : -1;
    }
    // Arrow keys: one cell, or one row. The two bands are one sequence.
    function move(by) {
        if (f.count === 0) return;
        const i = f.sel in f.index ? f.index[f.sel] : 0;
        f.picked(f.at(Math.max(0, Math.min(f.count - 1, i + by))).name);
    }

    // Everything the picture depends on; any change repaints it once.
    readonly property var paintKey: [Theme.modern, f.packages, f.updates, f.lit, f.cols, f.step,
                                     Theme.accent, Theme.text, Theme.dim, Theme.layer3]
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
            for (let i = 0; i < f.count; i++) {
                const p = f.at(i), pt = f.pos(i);
                const on = !f.lit || f.lit[p.name] === true;
                if (p.orphan && !f.updates[p.name]) {
                    g.globalAlpha = on ? 0.9 : 0.2;
                    g.strokeStyle = Theme.dim;
                    g.lineWidth = 1;
                    cell(pt.x + 0.5, pt.y + 0.5, c - 1, true);
                    continue;
                }
                // Unfiltered, brightness says why a package is here; under a
                // filter it says only whether the package is in the set.
                const up = !!f.updates[p.name], bright = up || p.explicit || (f.lit && on);
                g.globalAlpha = (on ? 1 : 0.16) * (up || (f.lit && on) ? 1 : p.explicit ? 0.62 : 1);
                g.fillStyle = up ? Theme.accent : bright ? Theme.text : Theme.layer3;
                cell(pt.x, pt.y, c, false);
            }
        }
    }

    Tag {
        visible: f.aur.length > 0
        y: f.repoRows * f.step + (f.band - height) / 2
        label: "AUR  " + f.aur.length
        jp: "利用者"
    }

    // ---- hover ------------------------------------------------------------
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

    // ---- the lens's position: a crosshair to both edges -------------------
    Item {
        id: mark
        visible: f.sel in f.index
        readonly property point p: visible ? f.pos(f.index[f.sel]) : Qt.point(0, 0)
        x: p.x; y: p.y
        Behavior on x { NumberAnimation { duration: Theme.morphMs; easing.type: Easing.OutCubic } }
        Behavior on y { NumberAnimation { duration: Theme.morphMs; easing.type: Easing.OutCubic } }

        Rectangle { x: -mark.x; y: f.cell / 2; width: f.cols * f.step; height: 1; color: Theme.accent; opacity: 0.3 }
        Rectangle { x: f.cell / 2; y: -mark.y; width: 1; height: f.contentHeight; color: Theme.accent; opacity: 0.3 }
        Rectangle {
            x: -3; y: -3
            width: f.cell + 6; height: f.cell + 6
            radius: Theme.modern ? 6 : 0
            color: "transparent"
            border.width: 1
            border.color: Theme.text
        }
    }

    MouseArea {
        anchors.fill: canvas
        hoverEnabled: true
        cursorShape: f.hoverIndex >= 0 ? Qt.PointingHandCursor : Qt.CrossCursor
        onPositionChanged: mouse => f.hoverIndex = f.indexAt(mouse.x, mouse.y)
        onExited: f.hoverIndex = -1
        onClicked: mouse => {
            const i = f.indexAt(mouse.x, mouse.y);
            f.forceActiveFocus();
            if (i >= 0) f.picked(f.at(i).name);
        }
    }

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Left) f.move(-1);
        else if (event.key === Qt.Key_Right) f.move(1);
        else if (event.key === Qt.Key_Up) f.move(-f.cols);
        else if (event.key === Qt.Key_Down) f.move(f.cols);
        else if (event.text.length === 1 && event.text >= " " && !(event.modifiers & Qt.ControlModifier)) f.typed(event.text);
        else return;
        event.accepted = true;
    }
}
