// The lens on one systemd unit: its state, how often it has restarted, its
// memory, the tail of its journal (read again every few seconds while open),
// and start/stop/restart. Stop and restart are armed first; a system unit's
// order asks for root on the island's password card.
import QtQuick
import Quickshell.Io
import "./common"

Item {
    id: lens

    property var u: null
    readonly property var pr: lens.u ? lens.u.props : ({})
    function load() {
        if (!win.selUnit || unitProc.running) return;
        unitProc.command = [win.tool, "unit", win.selUnit.name].concat(win.selUnit.user ? ["--user"] : []);
        unitProc.running = true;
    }
    Process {
        id: unitProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text);
                    if (win.selUnit && d.name === win.selUnit.name) lens.u = d;
                } catch (e) {}
            }
        }
    }
    Connections { target: win; function onSelUnitChanged() { lens.u = null; lens.load(); } }
    Timer { interval: 3000; running: lens.visible; repeat: true; triggeredOnStart: true; onTriggered: lens.load() }

    readonly property string st: lens.pr.ActiveState || "--"
    readonly property bool system: win.selUnit && !win.selUnit.user
    function order(verb) {
        win.run(verb.charAt(0).toUpperCase() + verb.slice(1) + " " + win.selUnit.name,
                ["unit", verb, win.selUnit.name].concat(win.selUnit.user ? ["--user"] : []));
    }

    Column {
        id: head
        width: parent.width
        spacing: Theme.pad

        Tag { label: "LENS · " + (lens.system ? "SYSTEM UNIT" : "USER UNIT"); jp: "鏡" }
        GlitchText {
            width: parent.width
            elide: Text.ElideMiddle
            text: win.selUnit ? win.selUnit.name : ""
            color: Theme.text
            fontFamily: Theme.fontDisplay
            pixelSize: Theme.szLead * 1.6
            weight: Font.DemiBold
            letterSpacing: 0
        }
        Text {
            width: parent.width
            wrapMode: Text.Wrap
            text: lens.pr.Description || ""
            color: Theme.dim
            font.family: Theme.fontDisplay
            font.pixelSize: Theme.szBody
        }
        Flow {
            width: parent.width
            spacing: Theme.gutter
            Readout {
                anchors.verticalCenter: undefined
                label: "STATE"
                value: lens.st + (lens.pr.SubState ? "/" + lens.pr.SubState : "")
                valueColor: lens.st === "failed" ? Theme.alert : Theme.text
            }
            Readout { anchors.verticalCenter: undefined; label: "PID"; value: lens.pr.MainPID && lens.pr.MainPID !== "0" ? lens.pr.MainPID : "--" }
            Readout { anchors.verticalCenter: undefined; label: "RESTARTS"; value: lens.pr.NRestarts || "0" }
            Readout {
                anchors.verticalCenter: undefined
                label: "MEMORY"
                value: /^\d+$/.test(lens.pr.MemoryCurrent || "") ? Math.round(parseInt(lens.pr.MemoryCurrent) / 1048576) + " MB" : "--"
            }
            Readout { anchors.verticalCenter: undefined; label: "AT BOOT"; value: lens.pr.UnitFileState || "--" }
        }

        // ---- orders ------------------------------------------------------------------
        Row {
            visible: win.arm === ""
            spacing: Theme.gap
            Btn { text: "RESTART…"; jp: "再起動"; onClicked: win.arm = "restart" }
            Btn { text: "STOP…"; enabled: lens.st === "active"; onClicked: win.arm = "stop" }
            Btn { text: "START"; enabled: lens.st !== "active"; onClicked: lens.order("start") }
            Btn {
                text: "ITS PROCESS"
                enabled: !!lens.pr.MainPID && lens.pr.MainPID !== "0"
                onClicked: { win.mode = "procs"; win.selPid = parseInt(lens.pr.MainPID); }
            }
        }
        Column {
            visible: win.arm === "restart" || win.arm === "stop" || win.arm === "start"
            width: parent.width
            spacing: Theme.gap + 2
            HazardTape { width: parent.width; height: 4; stripeWidth: 3; gap: 3; visible: win.arm !== "start" }
            Text {
                width: parent.width
                wrapMode: Text.Wrap
                text: (win.arm === "stop" ? "STOP ENDS IT UNTIL SOMETHING STARTS IT AGAIN." : win.arm === "restart" ? "RESTART STOPS IT, THEN STARTS IT." : "START IT.")
                      + (lens.system ? "  A SYSTEM UNIT: ROOT IS ASKED ON THE ISLAND." : "")
                color: win.arm === "start" ? Theme.dim : Theme.warn
                font.family: Theme.fontDisplay
                font.pixelSize: Theme.szMicro
                font.letterSpacing: Theme.trkLabel
                font.capitalization: Theme.labelCase
            }
            Row {
                spacing: Theme.gap
                Btn { text: "CONFIRM " + win.arm.toUpperCase(); tint: win.arm === "start" ? Theme.accent : Theme.alert; active: true; onClicked: lens.order(win.arm) }
                Btn { text: "CANCEL"; onClicked: win.arm = "" }
            }
        }
        Section { width: parent.width; label: "JOURNAL"; jp: "記録" }
    }

    ListView {
        id: journal
        anchors { top: head.bottom; topMargin: Theme.pad; left: parent.left; right: parent.right; bottom: parent.bottom }
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: lens.u ? lens.u.journal : []
        onCountChanged: positionViewAtEnd()
        delegate: Text {
            required property string modelData
            width: journal.width
            wrapMode: Text.WrapAnywhere
            // "2026-10-11T10:49:26+02:00 host unit[pid]: message" -> "10:49:26  unit[pid]: message"
            text: { const m = /^(\S+)\s+\S+\s+(.*)$/.exec(modelData); return m ? m[1].slice(11, 19) + "  " + m[2] : modelData; }
            color: /error|fail|fatal|denied/i.test(modelData) ? Theme.alert : /warn/i.test(modelData) ? Theme.warn : Theme.dim
            font.family: Theme.fontMono
            font.pixelSize: Theme.szMicro
        }
        Text {
            visible: journal.count === 0
            text: lens.u ? "NOTHING IN THE JOURNAL" : "READING"
            color: Theme.faint
            font.family: Theme.fontDisplay
            font.pixelSize: Theme.szMicro
            font.letterSpacing: Theme.trkLabel
            font.capitalization: Theme.labelCase
        }
    }
}
