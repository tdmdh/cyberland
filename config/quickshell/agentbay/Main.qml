// Agent Bay: the island's agent card at full size. Every session on the agent
// bus -- what it is doing, what it has done, what it touched, how full its
// context is -- and the island's approval queue, answerable from here.
//
// State comes from ../frame/agents.js, the same reducer the island runs, so
// the two can never disagree about whether a session is RUN or WAITING.
//
// On the Signal Field direction (see depot/Main.qml): the field is one lane
// per session over the bus's last half hour (Lanes), the lens is the selected
// session in full (Bay), and a pending approval drops a gate across every
// lane at "now" -- the one thing in the design allowed to interrupt.
import QtQuick
import QtQuick.Window
import Quickshell
import Quickshell.Io
import "./common"
import "../frame/agents.js" as Agents

Window {
    id: win
    width: 1300
    height: 800
    visible: true
    title: "Agent Bay"
    color: "transparent"

    property var map: ({})
    property double now: Date.now()
    property var approvals: []          // island queue, oldest (= answerable) first
    property string sel: ""             // the session under the lens, by key
    property string note: ""
    readonly property int span: Agents.FORGET_MS   // a session silent longer is gone anyway

    readonly property var order: ({ WAITING: 0, RUN: 1, THINKING: 2, IDLE: 3 })
    readonly property var bays: Object.keys(win.map).map(k => win.map[k])
        .filter(s => win.now - s.last < Agents.FORGET_MS)
        .sort((a, b) => (win.order[a.state] - win.order[b.state]) || (b.last - a.last))
    readonly property int waiting: win.bays.filter(s => s.state === "WAITING").length
    // With nothing picked, or the pick gone, the lens is on the top lane.
    readonly property var cur: win.bays.find(s => s.key === win.sel) || win.bays[0] || null

    Timer { interval: 1000; running: true; repeat: true; onTriggered: win.now = Date.now() }

    // ---- the bus ----------------------------------------------------------
    // From the top of the file, so the bays open with what happened since boot
    // (the bus is on tmpfs). Lines are folded in batches: the replay is a few
    // thousand lines, and one reassignment per line would rebuild every bay
    // a few thousand times.
    property var pending: []
    Process {
        running: true
        command: ["tail", "-F", "-n", "+1", Quickshell.env("XDG_RUNTIME_DIR") + "/agentbus.jsonl"]
        stdout: SplitParser {
            onRead: line => { try { win.pending.push(JSON.parse(line)); } catch (e) {} }
        }
    }
    Timer {
        interval: 120; running: true; repeat: true
        onTriggered: {
            if (win.pending.length === 0) return;
            const batch = win.pending;
            win.pending = [];
            let m = win.map;
            for (const e of batch) m = Agents.reduce(m, e, Date.now());
            win.map = m;
        }
    }

    // ---- approvals ----------------------------------------------------------
    // Polled from the island; fast while anything is waiting on you.
    Process {
        id: queueProc
        command: ["qs", "-c", "frame", "ipc", "call", "island", "queue"]
        stdout: StdioCollector {
            onStreamFinished: { try { win.approvals = JSON.parse(text); } catch (e) { win.approvals = []; } }
        }
    }
    Timer {
        interval: (win.waiting > 0 || win.approvals.length > 0) ? 1000 : 4000
        running: true; repeat: true; triggeredOnStart: true
        onTriggered: queueProc.running = true
    }
    // The island only ever answers the head of its queue, after its arming
    // delay; this goes through the same door as SUPER+CTRL+Y / N.
    function answer(verdict) {
        if (win.approvals.length === 0) return;
        Quickshell.execDetached(["qs", "-c", "frame", "ipc", "call", "island", verdict]);
        win.approvals = win.approvals.slice(1);
        refresh.restart();
    }
    Timer { id: refresh; interval: 300; onTriggered: queueProc.running = true }

    function move(by) {
        if (win.bays.length === 0) return;
        const i = Math.max(0, win.bays.indexOf(win.cur));
        win.sel = win.bays[Math.max(0, Math.min(win.bays.length - 1, i + by))].key;
    }

    // ---- the conduit's language --------------------------------------------
    //   y | allow, n | deny       answer the gate (the head of the queue)
    //   gate                      the lens to the session the gate is for
    //   anything else             the lens to the session whose project or id starts with it
    function exec(line) {
        const s = line.trim().toLowerCase();
        win.note = "";
        if (s === "") return;
        if (s === "y" || s === "allow" || s === "n" || s === "deny") {
            if (win.approvals.length === 0) { win.note = "NOTHING AT THE GATE"; return; }
            return win.answer(s[0] === "y" || s === "allow" ? "allow" : "deny");
        }
        if (s === "gate") {
            const g = win.approvals.length ? win.bays.find(b => b.sess === win.approvals[0].sess) : null;
            if (g) win.sel = g.key; else win.note = "NOTHING AT THE GATE";
            return;
        }
        const hit = win.bays.find(b => (b.proj || "").toLowerCase().startsWith(s) || b.sess.startsWith(s));
        if (hit) win.sel = hit.key; else win.note = "NO SESSION CALLED " + s.toUpperCase();
    }

    // Orders from anywhere: hypr/bin/qs-do agents <order>
    Remote {
        app: "agentbay"
        // Answering the gate from elsewhere stays quiet.
        onCommand: line => { win.exec(line); if (!/^(y|n|allow|deny)$/i.test(line.trim())) raise(); }
    }

    Shortcut { sequence: "Y"; enabled: win.approvals.length > 0; onActivated: win.answer("allow") }
    Shortcut { sequence: "N"; enabled: win.approvals.length > 0; onActivated: win.answer("deny") }
    Shortcut { sequence: "Up";   onActivated: win.move(-1) }
    Shortcut { sequence: "Down"; onActivated: win.move(1) }
    Shortcut { sequence: "/";    onActivated: conduit.focusInput() }

    // ---- formatting -------------------------------------------------------
    function tok(n) { return n <= 0 ? "--" : n >= 1000 ? (n / 1000).toFixed(n < 10000 ? 1 : 0) + "K" : "" + n; }
    function dur(ms) {
        if (ms < 1000) return Math.max(0, ms) + "ms";
        if (ms < 60000) return (ms / 1000).toFixed(1) + "s";
        if (ms < 3600000) return Math.floor(ms / 60000) + "m " + Math.floor(ms / 1000 % 60) + "s";
        return Math.floor(ms / 3600000) + "h " + Math.floor(ms / 60000 % 60) + "m";
    }

    // ---- drawing ----------------------------------------------------------
    // Modern Cyber: the slab; Hyprland rounds the window to Theme.radius (rules.lua).
    Rectangle { anchors.fill: parent; radius: Theme.radius; color: Theme.modern ? Theme.slab : Theme.card }

    // Typing anywhere is an order (Y and N, with something at the gate, answer it).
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
        cells: [
            ["SESSIONS", "" + win.bays.length],
            ["RUN", "" + win.bays.filter(s => s.state === "RUN").length],
            ["WAITING", "" + win.waiting],
            ["GATE", "" + win.approvals.length],
            ["WINDOW", Math.round(win.span / 60000) + "M"]
        ]
        readout: win.cur ? (win.cur.proj || "~") + "   " + win.cur.cli + "·" + win.cur.sess + "   CTX " + win.tok(win.cur.ctx) : ""
    }

    Item {
        id: body
        anchors { top: ruler.bottom; bottom: conduit.top; left: parent.left; right: parent.right }
        readonly property bool wide: win.width >= 1200
        readonly property int lensW: 440

        Lanes {
            id: lanes
            x: Theme.gutter
            y: Theme.gutter
            width: body.wide ? body.width - body.lensW - 2 * Theme.gutter : body.width - 2 * Theme.gutter
            height: body.wide ? body.height - 2 * Theme.gutter : Math.round(body.height * 0.45) - Theme.gutter
        }

        Column {
            anchors.centerIn: lanes
            spacing: Theme.pad
            visible: win.bays.length === 0
            Tag { anchors.horizontalCenter: parent.horizontalCenter; label: "NO AGENTS ON THE BUS"; jp: "空"; size: Theme.szValue }
            Text {
                width: Math.min(implicitWidth, lanes.width)
                wrapMode: Text.Wrap
                horizontalAlignment: Text.AlignHCenter
                text: "SESSIONS APPEAR AS CLAUDE CODE AND ANTIGRAVITY HOOKS WRITE TO $XDG_RUNTIME_DIR/agentbus.jsonl"
                color: Theme.faint
                font.family: Theme.fontDisplay
                font.pixelSize: Theme.szMicro
                font.letterSpacing: Theme.trkLabel
                font.capitalization: Theme.labelCase
            }
        }

        // ---- the lens: one session in full ----------------------------------
        Item {
            x: body.wide ? body.width - body.lensW : 0
            y: body.wide ? 0 : lanes.y + lanes.height + Theme.gutter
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

            Loader {
                anchors { fill: parent; margins: Theme.gutter }
                active: win.cur !== null
                sourceComponent: Bay { session: win.cur || ({ cli: "", sess: "", state: "IDLE", events: [], files: {} }) }
            }
        }
    }

    Conduit {
        id: conduit
        // Modern Cyber: a thin bar Theme.barInset inside the window.
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: Theme.modern ? Theme.barInset : 0 }
        placeholder: "TYPE A PROJECT TO MOVE THE LENS" + (win.approvals.length ? ", OR Y / N FOR THE GATE" : "")
        verbs: (win.approvals.length ? [{ key: "y", label: "allow", active: true }, { key: "n", label: "deny" },
                                        { key: "gate", label: "" + win.approvals.length }] : [])
            .concat(win.bays.map(s => ({ key: s.proj || s.sess, label: s.state.toLowerCase(), active: win.cur === s })))
        status: "↑ ↓  SESSION"
        tail: win.note !== "" ? win.note
            : win.approvals.length ? win.approvals.length + " AT THE GATE · THE ISLAND ANSWERS OLDEST FIRST"
            : win.bays.length + " SESSIONS · " + win.waiting + " WAITING"
        tailColor: win.note !== "" || win.approvals.length ? Theme.warn : Theme.dim
        onCommand: line => { win.exec(line); keys.forceActiveFocus(); }
        onVerb: key => { win.exec(key); keys.forceActiveFocus(); }
        onCleared: keys.forceActiveFocus()
    }

    // `qs-agentbay --selftest` (apphost/selftest.sh): fold a fake session and
    // check the lens and the conduit follow it, then quit.
    Timer {
        running: Qt.application.arguments.indexOf("--selftest") >= 0
        interval: 1500
        onTriggered: {
            const t = Date.now();
            let m = win.map;
            m = Agents.reduce(m, { cli: "claude", sess: "selftest0", ev: "SessionStart", cwd: "/tmp/zzselftest", t: t - 60000 }, t);
            m = Agents.reduce(m, { cli: "claude", sess: "selftest0", ev: "PreToolUse", tool: "Bash", arg: "true", t: t - 1000 }, t);
            win.map = m;
            win.exec("zzself");
            if (!win.cur || win.cur.sess !== "selftest0") console.error("selftest: the conduit did not move the lens");
            Qt.quit();
        }
    }
}
