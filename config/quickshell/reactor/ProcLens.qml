// The lens on one process: what it is, how hot it has run (the last 80
// seconds), where it lives (unit, cwd, ports), its children, and the signals
// you may send it. A signal is armed first and confirmed second; a process
// that is not yours shows why there is nothing to press.
import QtQuick
import Quickshell.Io
import "./common"

Flickable {
    id: lens
    contentHeight: col.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    readonly property var p: win.proc
    readonly property var hist: win.history[win.selPid] || []

    // The slow details, once per pick.
    property var info: null
    Process {
        id: infoProc
        command: [win.tool, "info", "" + win.selPid]
        stdout: StdioCollector { onStreamFinished: { try { lens.info = JSON.parse(text); } catch (e) {} } }
    }
    Connections { target: win; function onSelPidChanged() { lens.info = null; if (win.selPid) infoProc.running = true; } }
    Component.onCompleted: if (win.selPid) infoProc.running = true

    component Label: Text {
        color: Theme.dim
        font.family: Theme.fontDisplay
        font.pixelSize: Theme.szMicro
        font.letterSpacing: Theme.trkLabel
    }
    component Mono: Text {
        width: col.width
        wrapMode: Text.WrapAnywhere
        color: Theme.text
        font.family: Theme.fontMono
        font.pixelSize: Theme.szMicro
    }

    Column {
        id: col
        width: lens.width
        spacing: Theme.pad
        visible: lens.p !== null

        Tag { label: "LENS"; jp: "鏡" }
        GlitchText {
            width: col.width
            elide: Text.ElideRight
            text: lens.p ? lens.p.comm : ""
            color: Theme.text
            fontFamily: Theme.fontDisplay
            pixelSize: Theme.szLead * 2
            weight: Font.DemiBold
            letterSpacing: 0
        }
        Mono { text: lens.p ? lens.p.cmd : ""; color: Theme.dim; maximumLineCount: 3; elide: Text.ElideRight }

        Flow {
            width: col.width
            spacing: Theme.gutter
            Readout { anchors.verticalCenter: undefined; label: "PID"; value: lens.p ? "" + lens.p.pid : "" }
            Readout { anchors.verticalCenter: undefined; label: "PARENT"; value: lens.p ? "" + lens.p.ppid : "" }
            Readout { anchors.verticalCenter: undefined; label: "USER"; value: lens.p ? lens.p.user : "" }
            Readout { anchors.verticalCenter: undefined; label: "STATE"; value: lens.p ? lens.p.state : "" }
            Readout { anchors.verticalCenter: undefined; label: "THREADS"; value: lens.p ? "" + lens.p.threads : "" }
            Readout { anchors.verticalCenter: undefined; label: "NICE"; value: lens.p ? "" + lens.p.nice : "" }
        }

        // ---- heat: now, and the last 40 samples ------------------------------------
        Row {
            spacing: Theme.gutter * 2
            Cluster {
                label: "CPU"; jp: "演算"
                value: lens.p ? win.pct(lens.p.cpu) : "--"
                valueColor: lens.p ? Theme.level(Math.round(lens.p.cpu)) : Theme.text
                alwaysOn: true
            }
            Cluster { label: "MEMORY"; jp: "記憶"; value: lens.p ? Math.round(lens.p.rss / 1024) + " MB" : "--"; alwaysOn: true }
        }
        Item {
            width: col.width
            height: 44
            Rectangle { visible: !Theme.modern; anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.line2 }
            Repeater {
                model: lens.hist
                Rectangle {
                    required property real modelData
                    required property int index
                    readonly property real slot: col.width / 40
                    x: col.width - (lens.hist.length - index) * slot
                    width: Math.max(1, slot - 2)
                    height: Math.max(1, Math.min(1, modelData / 100) * 44)
                    anchors.bottom: parent.bottom
                    color: Theme.level(Math.round(modelData))
                    opacity: 0.8
                }
            }
            Label { anchors.right: parent.right; text: "80 S" }
        }

        // ---- where it lives ------------------------------------------------------------
        Section { width: col.width; label: "WHERE"; jp: "所在" }
        Row {
            spacing: Theme.pad
            visible: lens.p && lens.p.unit !== ""
            Label { text: "UNIT"; anchors.verticalCenter: parent.verticalCenter }
            Text {
                text: lens.p ? lens.p.unit : ""
                color: unitMouse.containsMouse ? Theme.accent : Theme.text
                font.family: Theme.fontMono
                font.pixelSize: Theme.szMicro
                font.underline: unitMouse.containsMouse
                MouseArea {
                    id: unitMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: lens.p && /\.service$/.test(lens.p.unit)
                    cursorShape: Qt.PointingHandCursor
                    onClicked: win.openUnit(lens.p.unit, lens.p.userUnit)
                }
            }
        }
        Mono { visible: !!lens.info && lens.info.cwd !== ""; text: lens.info ? "CWD  " + lens.info.cwd : "" }
        Mono {
            text: !lens.info ? "READING" : lens.info.ports.length ? "PORTS  " + lens.info.ports.join("   ") : "NO OPEN PORTS"
            color: lens.info && lens.info.ports.length ? Theme.accent : Theme.faint
        }
        Flow {
            width: col.width
            spacing: Theme.pad
            visible: !!lens.info && lens.info.children.length > 0
            Label { text: "CHILDREN" }
            Repeater {
                model: lens.info ? lens.info.children.slice(0, 24) : []
                Text {
                    required property int modelData
                    readonly property var c: win.procs.find(x => x.pid === modelData)
                    text: (c ? c.comm + " " : "") + modelData
                    color: cm.containsMouse ? Theme.accent : Theme.text
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.szMicro
                    MouseArea { id: cm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.pick("" + parent.modelData) }
                }
            }
        }

        // ---- signals ----------------------------------------------------------------
        Section { width: col.width; label: "SIGNALS"; jp: "信号" }
        Text {
            visible: lens.p && !lens.p.mine
            width: col.width
            wrapMode: Text.Wrap
            text: "NOT YOURS (" + (lens.p ? lens.p.user.toUpperCase() : "") + "): NOTHING HERE SENDS IT A SIGNAL. A SYSTEM SERVICE CAN BE RESTARTED FROM ITS UNIT."
            color: Theme.faint
            font.family: Theme.fontDisplay
            font.pixelSize: Theme.szMicro
            font.letterSpacing: Theme.trkLabel
            font.capitalization: Theme.labelCase
        }
        Row {
            visible: lens.p && lens.p.mine && win.arm === ""
            spacing: Theme.gap
            Btn { text: "TERM…"; jp: "終了"; onClicked: win.arm = "TERM" }
            Btn { text: "KILL…"; tint: Theme.alert; onClicked: win.arm = "KILL" }
            Btn { text: lens.p && lens.p.state === "T" ? "CONT" : "STOP"; onClicked: win.run((lens.p.state === "T" ? "Continue " : "Pause ") + lens.p.comm, ["signal", "" + lens.p.pid, lens.p.state === "T" ? "CONT" : "STOP"]) }
            Btn {
                text: "NICE +5"
                enabled: lens.p && lens.p.nice < 19
                onClicked: win.run("Renice " + lens.p.comm, ["renice", "" + lens.p.pid, "" + Math.min(19, lens.p.nice + 5)])
            }
        }
        Column {
            visible: lens.p && lens.p.mine && win.arm !== ""
            width: col.width
            spacing: Theme.gap + 2
            HazardTape { width: col.width; height: 4; stripeWidth: 3; gap: 3 }
            Text {
                width: col.width
                wrapMode: Text.Wrap
                text: win.arm === "KILL" ? "KILL ENDS IT AT ONCE: NO CHANCE TO SAVE OR CLEAN UP."
                    : "TERM ASKS IT TO QUIT; IT MAY SAVE FIRST, OR IGNORE IT."
                color: Theme.warn
                font.family: Theme.fontDisplay
                font.pixelSize: Theme.szMicro
                font.letterSpacing: Theme.trkLabel
                font.capitalization: Theme.labelCase
            }
            Row {
                spacing: Theme.gap
                Btn {
                    text: "CONFIRM " + win.arm + " " + (lens.p ? lens.p.pid : "")
                    tint: Theme.alert
                    active: true
                    onClicked: win.run(win.arm + " " + lens.p.comm, ["signal", "" + lens.p.pid, win.arm])
                }
                Btn { text: "CANCEL"; onClicked: win.arm = "" }
            }
        }
    }
    Text {
        anchors.centerIn: parent
        visible: lens.p === null
        text: "IT IS GONE"
        color: Theme.faint
        font.family: Theme.fontDisplay
        font.pixelSize: Theme.szBody
        font.letterSpacing: Theme.trkWide
        font.capitalization: Theme.labelCase
    }
}
