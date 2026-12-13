// Agent mode's instrument: Agent Bay's lanes, at strip size. One lane per
// live session (up to four), the last ten minutes left to right, now at the
// right edge. A finished tool call is a tick, taller the longer it ran (log
// scale) and red if it failed; a call in flight is a bar growing into now; a
// session waiting on you ends in an amber block. Data only: it moves when an
// event lands, or when `now` steps, which happens only while it is shown.
import QtQuick
import "./common"

Item {
    id: al

    property var  sessions: []
    property bool active: false
    property real span: 600000
    property real now: Date.now()

    readonly property var shown: (al.sessions || []).slice(0, 4)
    readonly property int laneGap: 2
    readonly property real laneH: Math.min(8, (al.height - al.laneGap * Math.max(0, al.shown.length - 1)) / Math.max(1, al.shown.length))

    function xAt(t) { return Math.max(0, Math.min(1, 1 - (al.now - t) / al.span)) * al.width; }
    function tickH(ms) { return Math.min(al.laneH, 2 + Math.log(2 + Math.max(0, ms) / 100)); }

    implicitWidth: 120
    implicitHeight: 22
    width: implicitWidth
    height: implicitHeight
    anchors.verticalCenter: parent ? parent.verticalCenter : undefined

    // A tick moves 1px every 5s at this width and span; faster is waste.
    Timer {
        interval: 5000; repeat: true; running: al.active
        onTriggered: al.now = Date.now()
    }
    onActiveChanged: if (active) al.now = Date.now()
    onSessionsChanged: al.now = Date.now()

    Column {
        anchors.verticalCenter: parent.verticalCenter
        width: al.width
        spacing: al.laneGap
        Repeater {
            model: al.shown
            Item {
                id: lane
                required property var modelData
                readonly property var s: modelData
                width: al.width
                height: al.laneH

                Rectangle { visible: !Theme.modern; anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.line2 }
                Repeater {
                    model: lane.s.events || []
                    Rectangle {
                        required property var modelData
                        visible: al.now - modelData.t < al.span
                        x: al.xAt(modelData.t) - 1
                        width: 2
                        height: al.tickH(modelData.ms)
                        anchors.bottom: parent.bottom
                        color: modelData.err ? Theme.alert : Theme.accent
                    }
                }
                Rectangle {     // in flight
                    visible: lane.s.state === "RUN"
                    x: al.xAt(lane.s.since)
                    width: Math.max(2, al.width - x)
                    height: Math.min(3, lane.height)
                    anchors.bottom: parent.bottom
                    color: Theme.accent
                }
                Rectangle {     // waiting on you
                    visible: lane.s.state === "WAITING"
                    anchors.right: parent.right
                    width: 4
                    height: lane.height
                    color: Theme.warn
                }
            }
        }
    }
}
