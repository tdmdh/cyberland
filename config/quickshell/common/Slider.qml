// A Meter you can drag. Same segments in the same socket, so a setting reads
// as the same instrument as the telemetry beside it. In Modern Cyber it is
// the meter's line with a square head at the value.
//
// Like Toggle, `value` is never assigned from inside: `moved` reports a
// snapped value and the owner decides what the meter shows. `pressed` says
// whether it is being dragged.
import QtQuick
import "."

Row {
    id: s

    property real   from: 0
    property real   to: 1
    property real   stepSize: 0.01
    property real   value: 0
    property int    decimals: 0
    property string unit: ""
    property int    segs: 24

    signal moved(real value)
    // Held: an owner that redraws live can save once, on release.
    readonly property bool pressed: drag.pressed

    spacing: Theme.pad
    activeFocusOnTab: true

    function snap(v) {
        v = Math.round((v - s.from) / s.stepSize) * s.stepSize + s.from;
        return Number(Math.max(s.from, Math.min(s.to, v)).toFixed(s.decimals));
    }

    Keys.onLeftPressed: s.moved(s.snap(s.value - s.stepSize))
    Keys.onRightPressed: s.moved(s.snap(s.value + s.stepSize))

    Item {
        width: meter.width
        height: 20
        anchors.verticalCenter: parent.verticalCenter

        Meter {
            id: meter
            anchors.verticalCenter: parent.verticalCenter
            segs: s.segs
            segWidth: 6
            segHeight: 14
            // A dragged meter follows the pointer; only jumps get the sweep.
            sweep: !drag.pressed
            pct: Math.round((s.value - s.from) / (s.to - s.from) * 100)
        }

        Rectangle {
            visible: Theme.modern
            anchors.verticalCenter: meter.verticalCenter
            x: Math.round(meter.width * meter.shown / 100) - width / 2
            width: 10; height: 10
            radius: 2
            color: s.activeFocus || drag.pressed ? Theme.accent : Theme.text
            Behavior on color { ColorAnimation { duration: Theme.easeFastMs } }
        }

        Rectangle {
            anchors.fill: meter
            anchors.margins: -3
            color: "transparent"
            border.width: 1
            border.color: Theme.accentEdge
            visible: s.activeFocus && !Theme.modern
        }

        MouseArea {
            id: drag
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            function at(x) {
                return s.snap(s.from + Math.max(0, Math.min(1, x / meter.width)) * (s.to - s.from));
            }
            onPressed: m => { s.forceActiveFocus(); s.moved(at(m.x)); }
            onPositionChanged: m => { if (pressed) s.moved(at(m.x)); }
        }
    }

    Text {
        anchors.verticalCenter: parent.verticalCenter
        // Fixed width, so a column of sliders keeps its meters aligned.
        width: 56
        horizontalAlignment: Text.AlignRight
        text: s.value.toFixed(s.decimals) + s.unit
        color: Theme.text
        font.family: Theme.fontMono
        font.pixelSize: Theme.szBody
        font.letterSpacing: Theme.trkTight
    }
}
