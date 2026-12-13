// The field: one lane per session, the bus's last half hour left to right,
// "now" at the right edge. A tool call is a tick where it finished, as tall as
// it was long (log scale: a 2-minute build must not flatten a 40ms read) and
// red if it failed; a call still running is a bar growing into now. Under
// each lane, a hairline fills with the session's context.
//
// The gate: anything in the island's approval queue drops a line across
// every lane at now, and the head of the queue sits beyond it, answerable.
// It is the one interruption in the design, and it leaves when answered.
import QtQuick
import "./common"

Item {
    id: f

    readonly property int labelW: 200
    readonly property int axisH: 18
    readonly property var  head: win.approvals.length ? win.approvals[0] : null
    readonly property int gateW: f.head ? Math.min(280, Math.round(f.width * 0.32)) : 0
    readonly property real trackX: f.labelW
    readonly property real trackW: Math.max(40, f.width - f.labelW - f.gateW - Theme.gutter)
    readonly property real nowX: f.trackX + f.trackW
    readonly property real laneH: Math.max(48, Math.min(96, (f.height - f.axisH) / Math.max(1, win.bays.length)))

    function xAt(t) { return f.trackX + Math.max(0, Math.min(1, 1 - (win.now - t) / win.span)) * f.trackW; }
    function waits(s) { return win.approvals.some(a => a.sess === s.sess); }

    Flickable {
        width: f.width
        height: f.height - f.axisH
        contentHeight: lanesCol.height
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: lanesCol
            width: f.width
            Repeater {
                model: win.bays
                Item {
                    id: lane
                    required property var modelData
                    readonly property var s: modelData
                    readonly property bool on: win.cur === s
                    readonly property real base: f.laneH - 12
                    width: f.width
                    height: f.laneH

                    Rectangle {
                        anchors.fill: parent
                        color: lane.on ? Theme.accentWash : "transparent"
                        Rectangle { width: 2; height: parent.height; color: Theme.accent; visible: lane.on }
                    }
                    Rectangle { visible: !Theme.modern; y: lane.height - 1; width: f.nowX; height: 1; color: Theme.edge }

                    // ---- who and what state ----------------------------------
                    Column {
                        x: Theme.pad
                        width: f.labelW - 2 * Theme.pad
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 3
                        Text {
                            width: parent.width
                            elide: Text.ElideRight
                            text: ((s) => Theme.modern ? s : s.toUpperCase())((lane.s.proj || "~"))
                            color: lane.s.state === "IDLE" ? Theme.dim : Theme.text
                            font.family: Theme.fontDisplay
                            font.pixelSize: Theme.szValue
                            font.letterSpacing: Theme.trkLabel
                            font.weight: Font.DemiBold
                        }
                        Row {
                            spacing: Theme.gap + 2
                            Pip {
                                running: lane.s.state === "RUN" || lane.s.state === "THINKING"
                                size: 5
                                color: lane.s.state === "WAITING" || f.waits(lane.s) ? Theme.warn
                                     : lane.s.state === "IDLE" ? Theme.dim : Theme.accent
                            }
                            Text {
                                text: lane.s.state + "  ·  " + lane.s.cli
                                color: lane.s.state === "WAITING" || f.waits(lane.s) ? Theme.warn : Theme.dim
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.szMicro
                            }
                        }
                    }

                    // ---- the half hour -----------------------------------------
                    Rectangle { visible: !Theme.modern; x: f.trackX; y: lane.base; width: f.trackW; height: 1; color: Theme.line2 }
                    Repeater {
                        model: lane.s.events || []
                        Rectangle {
                            required property var modelData
                            visible: win.now - modelData.t < win.span
                            width: 2
                            height: Math.min(lane.base - 6, 4 + 5 * Math.log(2 + Math.max(0, modelData.ms) / 100))
                            x: f.xAt(modelData.t) - 1
                            y: lane.base - height
                            color: modelData.err ? Theme.alert : Theme.accent
                            opacity: modelData.err ? 1 : 0.8
                        }
                    }
                    // A call in flight: from its start to now.
                    Rectangle {
                        visible: lane.s.state === "RUN"
                        x: f.xAt(lane.s.since)
                        y: lane.base - 4
                        width: Math.max(2, f.nowX - x)
                        height: 4
                        color: Theme.accent
                    }
                    Text {
                        visible: lane.s.state === "RUN"
                        x: f.nowX - 6 - width
                        y: Theme.gap
                        width: Math.min(implicitWidth, f.trackW - 12)
                        horizontalAlignment: Text.AlignRight
                        elide: Text.ElideMiddle
                        text: lane.s.tool + "  " + lane.s.arg
                        color: Theme.text
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.szMicro
                    }
                    // Context, out of Claude's 200K (other CLIs report none).
                    Rectangle {
                        visible: lane.s.ctx > 0
                        x: f.trackX
                        y: lane.base + 4
                        width: f.trackW * Math.min(1, lane.s.ctx / 200000)
                        height: 2
                        color: Theme.level(Math.round(lane.s.ctx / 2000))
                    }

                    MouseArea {
                        anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                        width: f.nowX
                        cursorShape: Qt.PointingHandCursor
                        onClicked: win.sel = lane.s.key
                    }
                }
            }
        }
    }

    // ---- time axis and now --------------------------------------------------
    Repeater {
        model: [30, 20, 10, 0]
        Text {
            required property var modelData
            x: f.trackX + (1 - modelData * 60000 / win.span) * f.trackW - (modelData === 0 ? implicitWidth : implicitWidth / 2)
            y: f.height - f.axisH + 4
            text: modelData === 0 ? "NOW" : "−" + modelData + "M"
            color: Theme.dim
            font.family: Theme.fontMono
            font.pixelSize: Theme.szMicro
        }
    }
    Rectangle {
        x: f.nowX
        width: f.head ? 2 : 1
        height: f.height - f.axisH
        color: f.head ? Theme.warn : Theme.accentEdge
    }

    // ---- the gate -----------------------------------------------------------
    Item {
        id: gateBox
        visible: f.head !== null
        x: f.nowX + 2
        width: f.width - x
        height: f.height - f.axisH

        readonly property var who: f.head ? win.bays.find(b => b.sess === f.head.sess) : null

        Rectangle { anchors.fill: parent; color: Theme.warn; opacity: 0.07 }
        Column {
            id: gate
            anchors { fill: parent; leftMargin: Theme.pad; rightMargin: Theme.pad; topMargin: Theme.pad }
            spacing: Theme.pad

            HazardTape { width: gate.width; height: 4; stripeWidth: 3; gap: 3 }
            Tag { label: "GATE"; jp: "承認"; size: Theme.szBody }
            Text {
                width: gate.width
                elide: Text.ElideRight
                text: (gateBox.who ? ((s) => Theme.modern ? s : s.toUpperCase())((gateBox.who.proj || "~")) : "A SESSION") + " WANTS"
                color: Theme.dim
                font.family: Theme.fontDisplay
                font.pixelSize: Theme.szMicro
                font.letterSpacing: Theme.trkLabel
            }
            Text {
                width: gate.width
                elide: Text.ElideRight
                text: f.head ? f.head.tool : ""
                color: Theme.text
                font.family: Theme.fontDisplay
                font.pixelSize: Theme.szLead
                font.weight: Font.DemiBold
            }
            Text {
                width: gate.width
                wrapMode: Text.WrapAnywhere
                maximumLineCount: 6
                elide: Text.ElideRight
                text: f.head ? f.head.arg : ""
                color: Theme.text
                font.family: Theme.fontMono
                font.pixelSize: Theme.szMicro
            }
            Row {
                spacing: Theme.gap
                Btn { text: "Y  ALLOW"; onClicked: win.answer("allow") }
                Btn { text: "N  DENY"; tint: Theme.alert; onClicked: win.answer("deny") }
            }
            Text {
                visible: win.approvals.length > 1
                text: "+" + (win.approvals.length - 1) + " QUEUED BEHIND IT"
                color: Theme.faint
                font.family: Theme.fontDisplay
                font.pixelSize: Theme.szMicro
                font.letterSpacing: Theme.trkLabel
                font.capitalization: Theme.labelCase
            }
        }
    }
}
