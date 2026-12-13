// The track as the window's bottom edge: a hairline the width of the window,
// filled as far as the song has played, with the time at both ends. Drag it
// to seek; the wheel over it is the volume.
import QtQuick
import "./common"

Item {
    id: e
    height: 22

    property real scrubAt: -1           // seconds while dragging, -1 otherwise
    readonly property real shownT: e.scrubAt >= 0 ? e.scrubAt : win.t
    readonly property real ratio: win.d > 0 ? Math.max(0, Math.min(1, e.shownT / win.d)) : 0
    readonly property bool hot: seek.containsMouse || e.scrubAt >= 0

    function fmt(s) {
        s = Math.max(0, Math.floor(s || 0));
        const r = s % 60;
        return Math.floor(s / 60) + ":" + (r < 10 ? "0" : "") + r;
    }

    Rectangle {
        anchors.bottom: parent.bottom
        width: parent.width
        height: e.hot ? 4 : 2
        radius: Theme.modern ? height / 2 : 0
        color: Theme.modern ? Theme.line2 : Theme.socket
        Rectangle {
            width: parent.width * e.ratio; height: parent.height; radius: parent.radius; color: win.tint
            Glow { on: win.playing; radius: parent.radius; color: win.tint; spread: 10; grow: 1; strength: 0.9 }
        }
    }
    Rectangle {
        visible: win.d > 0
        x: e.width * e.ratio - 1
        anchors.bottom: parent.bottom
        width: 3; height: e.hot ? 14 : 8
        color: Theme.text
    }
    Text {
        x: Theme.pad; y: 2
        text: e.fmt(e.shownT)
        color: win.item ? win.tint : Theme.dim
        font.family: Theme.fontMono
        font.pixelSize: Theme.szMicro
    }
    Text {
        anchors { right: parent.right; rightMargin: Theme.pad }
        y: 2
        text: (win.d > 0 ? e.fmt(win.d) : "--:--") + "   VOL " + Math.round(win.volume * 100)
        color: Theme.dim
        font.family: Theme.fontMono
        font.pixelSize: Theme.szMicro
    }

    MouseArea {
        id: seek
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: win.d > 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
        function at(x) { return Math.max(0, Math.min(1, x / width)) * win.d; }
        onPressed: m => { if (win.d > 0) e.scrubAt = at(m.x); }
        onPositionChanged: m => { if (pressed && e.scrubAt >= 0) e.scrubAt = at(m.x); }
        onReleased: {
            if (e.scrubAt < 0) return;
            win.call("seek", [e.scrubAt]);
            win.t = e.scrubAt;
            e.scrubAt = -1;
        }
        onWheel: w => win.call("volume", [Math.max(0, Math.min(1, win.volume + (w.angleDelta.y > 0 ? 0.05 : -0.05)))])
    }
}
