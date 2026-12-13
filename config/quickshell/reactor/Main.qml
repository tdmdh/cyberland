// Reactor: every process and systemd unit on this machine as one field.
// hypr/bin/reactor reads /proc and systemd; this samples it every two
// seconds, works out each process's share of a core from the tick deltas,
// and draws. Signals reach only your own processes; a system unit's
// start/stop/restart asks for root on the island's password card.
//
// On the Signal Field direction (see depot/Main.qml): the field is the
// processes (or the units), heat for CPU or memory; the lens is one process
// or one unit, or the hottest few when nothing is picked. A destructive order
// -- typed, or from anywhere through qs-do -- only arms its action in the
// lens: killing anything always takes a second, deliberate confirm.
import QtQuick
import QtQuick.Window
import Quickshell
import Quickshell.Io
import "./common"

Window {
    id: win
    width: 1300
    height: 860
    visible: true
    title: "Reactor"
    color: "transparent"

    readonly property string tool: Quickshell.env("HOME") + "/.config/hypr/bin/reactor"
    readonly property bool selftest: Qt.application.arguments.indexOf("--selftest") >= 0

    // ---- sampling ------------------------------------------------------------
    property var    procs: []           // the last snapshot's processes, each with `cpu` (% of one core)
    property var    snapInfo: null      // load, mem, ncpu
    property var    prevTicks: ({})
    property real   prevTotal: 0
    property var    history: ({})       // pid -> the last 40 cpu samples
    property int    samples: 0

    Process {
        id: snapProc
        command: [win.tool, "snapshot"]
        stdout: StdioCollector {
            onStreamFinished: {
                let d;
                try { d = JSON.parse(text); } catch (e) { return; }
                const dt = d.total - win.prevTotal, ticks = {}, hist = {};
                for (const p of d.procs) {
                    const before = win.prevTicks[p.pid];
                    // Per core, the way top counts: 100 is one core flat out.
                    p.cpu = before !== undefined && dt > 0 && win.prevTotal > 0 ? Math.max(0, (p.ticks - before) / dt * d.ncpu * 100) : 0;
                    ticks[p.pid] = p.ticks;
                    hist[p.pid] = (win.history[p.pid] || []).concat([p.cpu]).slice(-40);
                }
                win.prevTicks = ticks;
                win.prevTotal = d.total;
                win.history = hist;              // the dead drop out here
                win.snapInfo = { load: d.load, mem: d.mem, ncpu: d.ncpu };
                win.procs = d.procs;
                win.samples++;
            }
        }
    }
    Timer { interval: 2000; running: true; repeat: true; triggeredOnStart: true; onTriggered: if (!snapProc.running) snapProc.running = true }

    property var units: []              // user and system services
    Process {
        id: unitsProc
        command: [win.tool, "units"]
        stdout: StdioCollector {
            onStreamFinished: { try { const d = JSON.parse(text); win.units = d.user.concat(d.system); } catch (e) {} }
        }
    }
    Timer {
        interval: win.mode === "units" ? 3000 : 10000
        running: true; repeat: true; triggeredOnStart: true
        onTriggered: if (!unitsProc.running) unitsProc.running = true
    }
    readonly property var failed: win.units.filter(u => u.active === "failed")

    // ---- what the field shows -------------------------------------------------
    property string mode: "procs"       // procs | units
    property string heat: "cpu"         // cpu | mem
    property bool   showKernel: false
    property string term: ""            // ?term: lights matches, dims the rest
    property int    selPid: 0
    property var    selUnit: null       // { name, user }
    property string arm: ""             // an action waiting for its confirm: "TERM", "KILL", "stop", "restart"
    property string note: ""
    property bool   noteBad: false

    function say(t, bad) { win.note = t; win.noteBad = !!bad; }

    readonly property var proc: win.procs.find(p => p.pid === win.selPid) || null
    readonly property real memTotal: win.snapInfo ? win.snapInfo.mem.total : 1

    function heatOf(p) {
        return win.heat === "cpu" ? Math.min(1, p.cpu / 100)
             : Math.min(1, Math.log(1 + p.rss / 1024) / Math.log(1 + 4096));    // 4 GB of resident memory is full heat
    }
    function matches(s) { return win.term === "" || s.toLowerCase().indexOf(win.term) >= 0; }

    readonly property var shown: win.procs
        .filter(p => win.showKernel || !p.kernel)
        .map(p => ({ p: p, band: p.kernel ? "KERNEL" : p.mine ? "YOURS" : "SYSTEM" }))
        .sort((a, b) => ({ YOURS: 0, SYSTEM: 1, KERNEL: 2 }[a.band] - { YOURS: 0, SYSTEM: 1, KERNEL: 2 }[b.band])
                        || a.p.unit.localeCompare(b.p.unit) || a.p.pid - b.p.pid)

    readonly property var cells: win.mode === "procs"
        ? win.shown.map(x => ({
            key: "" + x.p.pid, band: x.band,
            hollow: x.p.state === "Z" || x.p.state === "T",
            color: x.p.state === "Z" ? Theme.alert : x.p.state === "T" ? Theme.dim
                 : win.heat === "cpu" ? Theme.level(Math.round(x.p.cpu)) : Theme.accent,
            alpha: x.p.cpu > 0 || win.heat === "mem" ? 0.12 + 0.88 * win.heatOf(x.p) : 0,
            lit: win.matches(x.p.comm + " " + x.p.cmd + " " + x.p.unit)
          }))
        : win.units.map(u => ({
            key: (u.user ? "u:" : "s:") + u.name, band: u.user ? "USER" : "SYSTEM",
            hollow: u.active === "inactive",
            color: u.active === "failed" ? Theme.alert : u.active === "activating" || u.active === "deactivating" ? Theme.warn
                 : u.active === "inactive" ? Theme.dim : Theme.text,
            alpha: u.active === "failed" ? 1 : u.sub === "running" ? 0.75 : 0.3,
            lit: win.matches(u.name + " " + u.desc)
          }))

    readonly property string selKey: win.mode === "procs" ? (win.selPid ? "" + win.selPid : "")
                                   : win.selUnit ? (win.selUnit.user ? "u:" : "s:") + win.selUnit.name : ""
    function pick(key) {
        win.arm = "";
        if (win.mode === "procs") { win.selPid = parseInt(key) || 0; return; }
        const u = win.units.find(x => (x.user ? "u:" : "s:") + x.name === key);
        win.selUnit = u ? { name: u.name, user: u.user } : null;
    }
    function openUnit(name, user) {
        win.mode = "units";
        win.selUnit = { name: name, user: user };
        win.arm = "";
    }

    readonly property string lens: win.mode === "procs" ? (win.proc ? "ProcLens.qml" : "TopLens.qml")
                                 : win.selUnit ? "UnitLens.qml" : "TopLens.qml"

    // ---- doing ---------------------------------------------------------------------
    // One action at a time through `reactor run`; what it said goes to the note.
    Process {
        id: act
        property string label: ""
        stdout: StdioCollector { id: actOut }
        onExited: code => {
            const said = actOut.text.trim();
            win.say(code === 0 ? act.label + " — DONE" : (said || act.label + " — FAILED (" + code + ")").toUpperCase(), code !== 0);
            snapProc.running = true;
            unitsProc.running = true;
        }
    }
    function run(label, args) {
        if (act.running || win.selftest) return;
        win.arm = "";
        act.label = label;
        act.command = [win.tool, "run"].concat(args);
        act.running = true;
    }

    // ---- the conduit's language ----------------------------------------------------
    //   procs | units | cpu | mem | kernel | failed | all
    //   ?term                          light the matches
    //   kill | term <pid or name>      arm a signal in the lens (KILL or TERM)
    //   restart | stop | start <unit>  arm it in the lens
    //   anything else                  the lens to the first process (or unit) it names
    function findProc(s) {
        if (/^\d+$/.test(s)) return win.procs.find(p => p.pid === parseInt(s)) || null;
        const own = win.procs.filter(p => !p.kernel && (p.comm.toLowerCase().startsWith(s) || p.cmd.toLowerCase().indexOf(s) >= 0));
        // Yours first, the busiest of those.
        return own.sort((a, b) => (b.mine - a.mine) || (b.cpu - a.cpu))[0] || null;
    }
    function findUnit(s) {
        return win.units.find(u => u.name === s || u.name === s + ".service")
            || win.units.find(u => u.name.toLowerCase().startsWith(s)) || null;
    }
    function exec(line) {
        const raw = line.trim(), w = raw.toLowerCase().split(/\s+/), v = w[0], arg = w.slice(1).join(" ");
        win.say("", false);
        if (raw === "") return;
        if (raw[0] === "?") { win.term = raw.slice(1).trim().toLowerCase(); return; }
        if (v === "procs" || v === "units") { win.mode = v; win.arm = ""; return; }
        if (v === "cpu" || v === "mem") { win.heat = v; win.mode = "procs"; return; }
        if (v === "kernel") { win.showKernel = !win.showKernel; win.mode = "procs"; return; }
        if (v === "all") { win.term = ""; return; }
        if (v === "failed") {
            win.mode = "units";
            if (win.failed.length) win.selUnit = { name: win.failed[0].name, user: win.failed[0].user };
            else win.say("NO FAILED UNITS", false);
            return;
        }
        if (v === "kill" || v === "term") {
            const p = win.findProc(arg);
            if (!p) { win.say("NO PROCESS CALLED " + arg.toUpperCase(), true); return; }
            win.mode = "procs";
            win.selPid = p.pid;
            win.arm = v === "kill" ? "KILL" : "TERM";
            return;
        }
        if (v === "restart" || v === "stop" || v === "start") {
            const u = win.findUnit(arg);
            if (!u) { win.say("NO UNIT CALLED " + arg.toUpperCase(), true); return; }
            win.openUnit(u.name, u.user);
            win.arm = v;
            return;
        }
        if (win.mode === "units") {
            const u = win.findUnit(raw.toLowerCase());
            if (u) { win.selUnit = { name: u.name, user: u.user }; win.arm = ""; return; }
        }
        const p = win.findProc(raw.toLowerCase());
        if (p) { win.mode = "procs"; win.selPid = p.pid; win.arm = ""; return; }
        const u = win.findUnit(raw.toLowerCase());
        if (u) { win.openUnit(u.name, u.user); return; }
        win.say("NOTHING CALLED " + raw.toUpperCase(), true);
    }

    // Orders from anywhere: hypr/bin/qs-do reactor <order>
    Remote { app: "reactor"; ready: win.samples > 0; onCommand: line => { win.exec(line); raise(); } }

    Shortcut { sequence: "Left";  onActivated: field.move(-1) }
    Shortcut { sequence: "Right"; onActivated: field.move(1) }
    Shortcut { sequence: "Up";    onActivated: field.move(-field.cols) }
    Shortcut { sequence: "Down";  onActivated: field.move(field.cols) }
    Shortcut { sequence: "/";     onActivated: conduit.focusInput() }
    Shortcut { sequence: "Ctrl+1"; onActivated: win.exec("procs") }
    Shortcut { sequence: "Ctrl+2"; onActivated: win.exec("units") }

    // ---- drawing ---------------------------------------------------------------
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
        Keys.onEscapePressed: conduit.cleared()
    }

    function pct(n) { return Math.round(n) + "%"; }
    readonly property real cpuTotal: win.snapInfo ? win.procs.reduce((a, p) => a + p.cpu, 0) / win.snapInfo.ncpu : 0

    EdgeRuler {
        id: ruler
        width: parent.width
        cells: win.snapInfo ? [
            ["PROCS", "" + win.procs.filter(p => !p.kernel).length],
            ["CPU", win.pct(win.cpuTotal)],
            ["LOAD", win.snapInfo.load[0].toFixed(2)],
            ["MEM", win.pct((1 - win.snapInfo.mem.avail / win.snapInfo.mem.total) * 100)],
            ["UNITS", "" + win.units.length],
            ["FAILED", "" + win.failed.length],
            ["HEAT", win.heat.toUpperCase()]
        ] : [["SAMPLING", ""]]
        readout: {
            const k = field.hover;
            if (k === "") return "";
            if (win.mode === "procs") {
                const p = win.procs.find(x => "" + x.pid === k);
                return p ? p.comm + "   " + p.pid + "   " + win.pct(p.cpu) + " CPU   " + Math.round(p.rss / 1024) + " MB   " + p.user : "";
            }
            const u = win.units.find(x => (x.user ? "u:" : "s:") + x.name === k);
            return u ? u.name + "   " + u.active + "/" + u.sub + (u.user ? "   USER" : "   SYSTEM") : "";
        }
    }

    Item {
        id: body
        anchors { top: ruler.bottom; bottom: conduit.top; left: parent.left; right: parent.right }
        readonly property bool wide: win.width >= 1100
        readonly property int lensW: 520

        Flickable {
            id: fieldBox
            x: Theme.gutter
            y: Theme.gutter
            width: body.wide ? body.width - body.lensW - 2 * Theme.gutter : body.width - 2 * Theme.gutter
            height: body.wide ? body.height - 2 * Theme.gutter : Math.round(body.height * 0.4) - Theme.gutter
            contentHeight: field.contentHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            CellField {
                id: field
                width: fieldBox.width
                height: fieldBox.height
                cells: win.cells
                sel: win.selKey
                onPicked: key => win.pick(key)
            }
            Text {
                anchors.centerIn: parent
                visible: win.cells.length === 0
                text: win.samples === 0 ? "SAMPLING" : "NOTHING HERE"
                color: Theme.dim
                font.family: Theme.fontDisplay
                font.pixelSize: Theme.szBody
                font.letterSpacing: Theme.trkWide
                font.capitalization: Theme.labelCase
            }
        }

        Item {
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
            Loader {
                anchors { fill: parent; margins: Theme.gutter }
                source: win.lens
            }
        }
    }

    Conduit {
        id: conduit
        // Modern Cyber: a thin bar Theme.barInset inside the window.
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: Theme.modern ? Theme.barInset : 0 }
        placeholder: "A NAME OR PID, ?FILTER, KILL FIREFOX, RESTART PIPEWIRE"
        verbs: [
            { key: "procs", label: "", active: win.mode === "procs" },
            { key: "units", label: "" + win.units.length, active: win.mode === "units" },
            { key: "cpu", label: "", active: win.heat === "cpu" },
            { key: "mem", label: "", active: win.heat === "mem" },
            { key: "kernel", label: win.showKernel ? "shown" : "hidden", active: win.showKernel },
            { key: "failed", label: "" + win.failed.length, active: false },
            { key: "?", label: win.term ? win.term : "filter", active: win.term !== "" }
        ]
        status: "← → ↑ ↓  MOVE    CTRL+1 / 2  PROCS / UNITS"
        tail: win.note !== "" ? win.note
            : act.running ? act.label.toLowerCase() + " …"
            : "signals reach only your own processes  ·  a system unit asks for root on the island"
        tailColor: win.noteBad ? Theme.alert : win.note !== "" ? Theme.accent : Theme.dim
        onCommand: line => { win.exec(line); keys.forceActiveFocus(); }
        onVerb: key => {
            if (key === "?") { conduit.text = "?"; conduit.focusInput(); }
            else { win.exec(key); keys.forceActiveFocus(); }
        }
        onCleared: {
            if (win.arm !== "") win.arm = "";
            else if (win.term !== "") win.term = "";
            else if (win.selPid || win.selUnit) { win.selPid = 0; win.selUnit = null; }
            keys.forceActiveFocus();
        }
    }

    // `qs-reactor --selftest` (apphost/selftest.sh): two samples, every lens,
    // the conduit's parsing; never sends a signal or touches a unit.
    Timer {
        running: win.selftest
        interval: 2300
        repeat: true
        property int i: 0
        onTriggered: {
            const steps = [
                () => { if (win.procs.length === 0) console.error("selftest: no snapshot"); },
                () => {
                    if (!win.procs.some(p => p.cpu > 0)) console.error("selftest: no cpu deltas after two samples");
                    win.exec("kill " + win.procs.find(p => p.mine && !p.kernel).comm);
                    if (win.arm !== "KILL" || !win.proc) console.error("selftest: kill did not arm in the lens");
                },
                () => { win.exec("units"); if (win.units.length === 0) console.error("selftest: no units"); win.pick(win.cells[0].key); },
                () => { win.exec("mem"); win.exec("?zzz-nothing"); if (win.cells.some(c => c.lit)) console.error("selftest: a filter lit a non-match"); },
                () => Qt.quit()
            ];
            steps[i++]();
        }
    }
}
