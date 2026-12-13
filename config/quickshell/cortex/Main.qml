// Cortex: the local agent's own window. One panel -- what Cortex says: the
// session being asked into, as output, the latest turn at full contrast and
// the ones before it fading back, tool calls as dim lines between. Nothing to
// type into on it. Everything else is a modal a key brings up and that goes
// again once it has done its one thing:
//
//   SPACE  ask        one line; Enter sends it and the modal goes -- the reply streams onto the panel
//   S      sessions   pick which one to ask into (the panel follows), Del clears it
//   M      memory     filter the facts, "+ a fact" remembers, Del forgets
//   R      reminders  Del cancels, "+ when and what" asks Cortex to set one
//   (approval)        comes up by itself when a tool waits for a yes: Y / N
//
// Every modal closes on Esc, on a click outside, and after its commit. Del only
// arms; a second Del does it. Talks to the daemon through the CLI (the shim
// has no sockets): `cortex prompt --raw --approve-stdin` for asking, answering
// approvals on its stdin, and `cortex tool` to edit memory and reminders
// without the model. Reads the daemon's own files in ~/.local/share/cortex;
// never writes them (the daemon would write over it).
import QtQuick
import QtQuick.Window
import Quickshell
import Quickshell.Io
import "./common"

Window {
    id: win
    width: 1300
    height: 800
    visible: true
    title: "Cortex"
    color: "transparent"

    readonly property string home: Quickshell.env("HOME")
    readonly property string runtime: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"
    readonly property bool   selftest: Qt.application.arguments.indexOf("--selftest") >= 0
    readonly property string bin: win.home + "/.local/bin/cortex"
    readonly property string dataDir: win.selftest ? win.runtime + "/qs-cortex-selftest"
                                    : (Quickshell.env("XDG_DATA_HOME") || win.home + "/.local/share") + "/cortex"
    property double now: Date.now()
    Timer { interval: 30000; running: true; repeat: true; onTriggered: win.now = Date.now() }

    // ---- what the daemon holds ----------------------------------------------------
    property var sessions: ({})
    property var facts: []
    property var reminders: []
    property bool loaded: false

    function parse(t, fallback) { try { return JSON.parse(t) || fallback; } catch (e) { return fallback; } }
    // Go writes nanoseconds; Date.parse takes milliseconds at most.
    function ms(s) { return Date.parse(String(s).replace(/(\.\d{3})\d+/, "$1")) || 0; }

    FileView {
        id: sessFile
        path: win.dataDir + "/sessions.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { win.sessions = win.parse(text(), {}); win.loaded = true; win.settle(); }
    }
    FileView {
        id: memFile
        path: win.dataDir + "/memory.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: win.facts = win.parse(text(), [])
    }
    FileView {
        id: remFile
        path: win.dataDir + "/reminders.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: win.reminders = win.parse(text(), [])
    }
    function reloadAll() { sessFile.reload(); memFile.reload(); remFile.reload(); }
    // A file that did not exist yet has no watch on it; this finds it.
    Timer { interval: 15000; running: !win.selftest; repeat: true; onTriggered: win.reloadAll() }

    property bool up: false
    Process {
        id: ping
        command: ["test", "-S", win.runtime + "/cortex.sock"]
        onExited: code => win.up = code === 0
    }
    Timer { interval: 10000; running: !win.selftest; repeat: true; triggeredOnStart: true; onTriggered: ping.running = true }

    readonly property var sessList: Object.keys(win.sessions)
        .map(k => ({ name: k, used: win.ms(win.sessions[k].used), messages: win.sessions[k].messages || [] }))
        .sort((a, b) => b.used - a.used)
    readonly property var factList: win.facts.map(f => ({ text: f.text, at: win.ms(f.at) })).sort((a, b) => b.at - a.at)
    readonly property var remList: win.reminders.map(r => ({ id: r.id, text: r.text, at: win.ms(r.at) })).sort((a, b) => a.at - b.at)

    function ago(t) {
        const d = (win.now - t) / 60000, f = d < 0, a = Math.abs(d);
        const s = a < 1 ? "NOW" : a < 60 ? Math.round(a) + "M" : a < 1440 ? Math.round(a / 60) + "H" : Math.round(a / 1440) + "D";
        return s === "NOW" ? s : f ? "IN " + s : s + " AGO";
    }
    function when(t) { return Qt.formatDateTime(new Date(t), "ddd HH:mm").toUpperCase() + "  ·  " + win.ago(t); }

    // ---- the output -----------------------------------------------------------------
    // The panel is the target session as the daemon saved it, plus the turn in
    // flight. That live turn stays until the daemon's save of it lands (the
    // session's `used` moves on); a turn that failed is never saved, so its
    // error stays on screen until the next ask.
    property string target: "cortex"          // the session asked into (the bus keeps 8 characters of it)
    readonly property bool shared: ["island", "phone", "qs-plot"].indexOf(win.target) >= 0
    property bool   live: false
    property string liveTarget: ""
    property string liveFrom: ""              // the session's `used` when the ask went out
    property string asked: ""
    property var    feed: []                  // [{ kind: text|tool|result|error|ok, text }]
    property var    gate: null                // an approval chunk waiting for Y or N
    property string lastModel: ""
    property int    lastMs: 0
    property string lastTool: ""

    function settle() {
        const s = win.sessions[win.liveTarget];
        if (win.live && !askProc.running && s && s.used !== win.liveFrom) win.live = false;
    }

    function argLine(a) {
        if (!a) return "";
        for (const k of ["command", "target", "action", "expr", "query", "chat", "fact", "match", "text"])
            if (a[k] !== undefined) return String(a[k]);
        return JSON.stringify(a);
    }
    function firstLine(s) { const l = String(s || "").trim().split("\n")[0]; return l.length > 160 ? l.slice(0, 159) + "…" : l; }
    // Replies are Markdown, and Qt's Markdown also takes raw HTML and fetches
    // images -- so a reply repeating a web page or a chat could make this app
    // load a URL. A zero-width space after every "<" means no tag can start,
    // and one inside "![" turns an image into a plain link. Invisible on
    // screen, code blocks included; no parsing to get wrong.
    function md(s) { return String(s).replace(/</g, "<​").replace(/!\[/g, "!​["); }
    // A click opens the web or mail, nothing else: a file: or app link from a
    // model is not something to run on one click.
    property string link: ""
    function follow(url) { if (/^(https?:|mailto:)/i.test(url)) Qt.openUrlExternally(url); else win.say("NOT OPENED: " + url, true); }

    // A session as segments, each with the turn (user message) it belongs to.
    function transcript(name) {
        const s = win.sessions[name], out = [];
        let turn = 0;
        for (const m of (s && s.messages) || []) {
            if (m.role === "user") out.push({ kind: "you", text: m.content, turn: ++turn });
            else if (m.role === "assistant") {
                if (m.content) out.push({ kind: "text", text: m.content, turn: turn });
                for (const tc of m.tool_calls || []) out.push({ kind: "tool", text: tc.function.name + "  " + win.argLine(tc.function.arguments), turn: turn });
            } else if (m.role === "tool") out.push({ kind: "result", text: win.firstLine(m.content), turn: turn });
        }
        return out;
    }
    readonly property var output: {
        const out = win.transcript(win.target);
        if (win.live && win.liveTarget === win.target) {
            const turn = (out.length ? out[out.length - 1].turn : 0) + 1;
            out.push({ kind: "you", text: win.asked, turn: turn });
            for (const s of win.feed) out.push({ kind: s.kind, text: s.text, turn: turn });
        }
        return [].concat(...out.map(s => s.kind === "text" ? win.fences(s.text).map(b => Object.assign(b, { turn: s.turn })) : [s]));
    }
    // A reply's fenced code blocks come out as their own "code" segments, drawn
    // plain on a panel; Qt's Markdown gives them no background, so a command
    // would read as prose. An unclosed fence (mid-stream) runs to the end.
    function fences(text) {
        const out = [], prose = [];
        let code = null;
        const flush = () => { if (prose.join("").trim() !== "") out.push({ kind: "text", text: prose.join("\n") }); prose.length = 0; };
        for (const line of String(text).split("\n")) {
            const f = /^ {0,3}(`{3,}|~{3,})/.exec(line);
            if (code === null && f) { flush(); code = { fence: f[1], lines: [] }; }
            else if (code !== null && f && f[1][0] === code.fence[0] && f[1].length >= code.fence.length && line.trim() === f[1]) {
                out.push({ kind: "code", text: code.lines.join("\n") });
                code = null;
            } else (code ? code.lines : prose).push(line);
        }
        if (code !== null) out.push({ kind: "code", text: code.lines.join("\n") });
        flush();
        return out;
    }
    readonly property int lastTurn: win.output.length ? win.output[win.output.length - 1].turn : 0

    function push(kind, text) { win.feed = win.feed.concat([{ kind: kind, text: text }]); }
    function onChunk(line) {
        let c;
        try { c = JSON.parse(line); } catch (e) { return; }
        if (c.type === "token") {
            const last = win.feed[win.feed.length - 1];
            if (last && last.kind === "text") {
                const next = win.feed.slice();
                next[next.length - 1] = { kind: "text", text: last.text + c.content };
                win.feed = next;
            } else win.push("text", c.content.replace(/^\s+/, ""));
        } else if (c.type === "tool_call") {
            win.lastTool = c.tool;
            win.push("tool", c.tool + "  " + win.argLine(c.args));
        } else if (c.type === "tool_result") win.push("result", win.firstLine(c.result));
        else if (c.type === "approval") {
            win.gate = c;
            win.openModal("approve");             // the one modal that comes up by itself
        } else if (c.type === "done") {
            win.lastModel = c.model || win.lastModel;
            win.lastMs = c.total_duration_ms || 0;
        } else if (c.type === "error") win.push("error", c.error);
    }
    function answer(yes) {
        if (!win.gate) return;
        askProc.write(yes ? "y\n" : "n\n");
        win.push(yes ? "ok" : "error", (yes ? "ALLOWED  " : "DENIED  ") + win.gate.subject);
        win.gate = null;
        if (win.open === "approve") win.close();
    }

    Process {
        id: askProc
        stdinEnabled: true
        stdout: SplitParser { onRead: line => win.onChunk(line) }
        onExited: code => {
            if (code !== 0 && !win.feed.some(s => s.kind === "text" || s.kind === "error"))
                win.push("error", win.up ? "CORTEX STOPPED (" + code + ")" : "CORTEX IS NOT RUNNING: systemctl --user start cortex");
            win.gate = null;
            if (win.open === "approve") win.close();
            win.lastTool = "";
            win.reloadAll();
        }
    }
    function ask(text) {
        text = text.trim();
        if (text === "" || askProc.running) return;
        const s = win.sessions[win.target];
        win.liveTarget = win.target;
        win.liveFrom = s ? s.used : "";
        win.asked = text;
        win.feed = [];
        win.gate = null;
        win.lastMs = 0;
        win.live = true;
        out.follow = true;
        if (win.selftest) return;
        askProc.command = [win.bin, "prompt", "--raw", "--approve-stdin", "--session", win.target, text];
        askProc.running = true;
    }
    function stop() {
        if (!askProc.running) return;
        askProc.running = false;                  // the hang-up is the daemon's stop
        win.push("error", "STOPPED");
    }

    // ---- editing without the model ----------------------------------------------
    property string note: ""
    property bool   noteBad: false
    property var    toolLog: []               // what the selftest would have run
    function say(t, bad) { win.note = t; win.noteBad = !!bad; noteClear.restart(); }
    Timer { id: noteClear; interval: 6000; onTriggered: win.note = "" }

    Process {
        id: runProc
        property string label: ""
        stdout: StdioCollector { id: runOut }
        onExited: code => {
            win.say(code === 0 ? (runOut.text.trim() || runProc.label) : runProc.label + " FAILED", code !== 0);
            win.reloadAll();
        }
    }
    function run(cmd, label) {
        win.toolLog = win.toolLog.concat([cmd]);
        if (win.selftest || runProc.running) return;
        runProc.label = label;
        runProc.command = [win.bin].concat(cmd);
        runProc.running = true;
    }
    function tool(name, args, label) { win.run(["tool", name, JSON.stringify(args)], label); }

    // ---- modals --------------------------------------------------------------------
    property string open: ""                  // "" | ask | approve | sessions | memory | reminders
    property string arm: ""                   // the row whose Del waits for its second press

    function rowsFor(name) { return ({ sessions: sessRows, memory: memRows, reminders: remRows })[name] || null; }
    function openModal(name, key) {
        win.open = name;
        win.arm = "";
        const r = win.rowsFor(name);
        if (r) { r.reset(); if (key) r.pick(key); r.focusInput(); }
        else if (name === "ask") askInput.forceActiveFocus();
        else if (name === "approve") gateKeys.forceActiveFocus();
    }
    function close() {
        if (win.gate) { win.openModal("approve"); return; }   // a waiting yes is never left behind a closed modal
        win.open = "";
        win.arm = "";
        keys.forceActiveFocus();
    }
    // Del: the first press arms the row, a second on the same row does it.
    function armed(key) {
        if (win.arm === key) { win.arm = ""; return true; }
        win.arm = key;
        return false;
    }
    function slug(s) { return s.toLowerCase().replace(/[^a-z0-9-]+/g, "-").replace(/^-+/, "").slice(0, 8).replace(/-+$/, ""); }

    // ---- orders from anywhere: qs-do cortex <order> ---------------------------------
    //   ask <words> (or just words) · session <name> · sessions · memory · reminders
    function exec(line) {
        const raw = line.trim(), v = raw.split(/\s+/)[0].toLowerCase(), rest = raw.slice(v.length).trim();
        if (raw === "") return;
        if (v === "sessions" || v === "memory" || v === "reminders") { win.openModal(v); return; }
        if (v === "session" && rest !== "") { win.target = win.slug(rest) || win.target; return; }
        win.ask(v === "ask" ? rest : raw);
    }
    Remote { app: "cortex"; ready: win.loaded; onCommand: line => { win.exec(line); raise(); } }

    // ---- the panel -------------------------------------------------------------------
    // Modern Cyber: the slab; Hyprland rounds the window to Theme.radius (rules.lua).
    Rectangle { anchors.fill: parent; radius: Theme.radius; color: Theme.modern ? Theme.slab : Theme.card }

    Item {
        id: keys
        focus: true
        Keys.onPressed: event => {
            if (win.open !== "") return;
            const k = event.text.toLowerCase(), ctrl = event.modifiers & Qt.ControlModifier;
            if (ctrl && event.key === Qt.Key_C) win.stop();
            else if (ctrl || (event.modifiers & Qt.AltModifier)) return;
            else if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter || k === "/") win.openModal("ask");
            else if (k === "s") win.openModal("sessions");
            else if (k === "m") win.openModal("memory");
            else if (k === "r") win.openModal("reminders");
            else if (event.key === Qt.Key_Up || event.key === Qt.Key_PageUp) out.scroll(event.key === Qt.Key_Up ? -60 : -out.height * 0.8);
            else if (event.key === Qt.Key_Down || event.key === Qt.Key_PageDown) out.scroll(event.key === Qt.Key_Down ? 60 : out.height * 0.8);
            else if (event.key === Qt.Key_Home) out.scroll(-out.contentHeight);
            else if (event.key === Qt.Key_End) out.scroll(out.contentHeight);
            else return;
            event.accepted = true;
        }
    }

    EdgeRuler {
        id: ruler
        width: parent.width
        cells: [
            ["CORTEX", win.up ? "UP" : "DOWN"],
            ["SESSION", win.target],
            ["TURNS", "" + win.lastTurn],
            ["MODEL", win.lastModel || "—"],
            ["MEMORY", win.facts.length + "/60"],
            ["REMINDERS", "" + win.remList.length]
        ]
        readout: win.shared ? "SHARED SESSION: TWO ASKS AT ONCE LOSE A TURN" : ""
    }

    // What Cortex said. A column a comfortable read wide, the newest turn at
    // the bottom; it follows the stream unless scrolled back.
    Flickable {
        id: out
        anchors { top: ruler.bottom; bottom: strip.top; left: parent.left; right: parent.right }
        contentHeight: outCol.implicitHeight + 2 * Theme.bay
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        property bool follow: true
        function maxY() { return Math.max(0, out.contentHeight - out.height); }
        function scroll(d) { out.contentY = Math.max(0, Math.min(out.maxY(), out.contentY + d)); out.follow = out.contentY >= out.maxY() - 4; }
        onMovementEnded: out.follow = out.contentY >= out.maxY() - 4
        onContentHeightChanged: if (out.follow) out.contentY = out.maxY()
        onHeightChanged: if (out.follow) out.contentY = out.maxY()

        Column {
            id: outCol
            width: Math.min(920, out.width - 2 * Theme.bay)
            x: Math.round((out.width - width) / 2)
            y: Math.max(Theme.bay, out.height - implicitHeight - Theme.bay)   // short output sits low, near where the next reply lands
            spacing: Theme.gap + 4
            Repeater {
                model: win.output
                Text {
                    id: seg
                    required property var modelData
                    required property int index
                    readonly property bool latest: modelData.turn === win.lastTurn
                    readonly property bool streaming: latest && askProc.running && index === win.output.length - 1 && (modelData.kind === "text" || modelData.kind === "code")
                    width: outCol.width
                    readonly property bool code: modelData.kind === "code"
                    topPadding: code ? Theme.pad : modelData.kind === "you" && index > 0 ? Theme.gutter : 0
                    bottomPadding: code ? Theme.pad : 0
                    leftPadding: code ? Theme.pad : 0
                    rightPadding: code ? Theme.pad : 0
                    Rectangle {                         // the code panel, under the text
                        z: -1
                        anchors.fill: parent
                        visible: seg.code
                        // Modern Cyber: a light ground, so code reads apart from the prose.
                        radius: Theme.modern ? 6 : 0
                        color: Theme.modern ? Theme.raised : Theme.socket
                        border.width: Theme.modern ? 0 : 1
                        border.color: Theme.line2
                    }
                    wrapMode: Text.Wrap
                    // A reply is Markdown (through md(), never as it came); prompts and tool lines stay plain.
                    textFormat: modelData.kind === "text" ? Text.MarkdownText : Text.PlainText
                    text: modelData.kind === "text" ? win.md(modelData.text) + (streaming ? " ▍" : "")
                        : code ? modelData.text + (streaming ? " ▍" : "")
                        : ({ you: "▸ ", tool: "→ ", result: "  ← " }[modelData.kind] || "") + modelData.text
                    linkColor: Theme.accent
                    onLinkActivated: url => win.follow(url)
                    onHoveredLinkChanged: win.link = hoveredLink
                    HoverHandler { cursorShape: seg.hoveredLink !== "" ? Qt.PointingHandCursor : Qt.ArrowCursor }
                    color: ({ you: Theme.accent, text: Theme.text, code: Theme.text, tool: Theme.dim, result: Theme.faint, error: Theme.alert, ok: Theme.accent })[modelData.kind]
                    opacity: latest ? 1 : modelData.turn === win.lastTurn - 1 ? 0.55 : 0.32
                    font.family: Theme.fontMono
                    font.pixelSize: modelData.kind === "text" ? (latest ? Theme.szValue + 1 : Theme.szBody + 1) : Theme.szBody
                    lineHeight: modelData.kind === "text" ? 1.3 : 1.1
                }
            }
        }

        Column {
            anchors.centerIn: parent
            visible: win.output.length === 0
            spacing: Theme.pad
            GlitchText { anchors.horizontalCenter: parent.horizontalCenter; text: "CORTEX"; pixelSize: Theme.szLead
                         fontFamily: Theme.fontTitle; letterSpacing: Theme.trkTitle; weight: Theme.modern ? Font.Normal : Font.Medium }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: win.up ? "SPACE TO ASK  ·  SESSION " + win.target.toUpperCase() : "THE DAEMON IS DOWN: systemctl --user start cortex"
                color: win.up ? Theme.faint : Theme.alert
                font.family: Theme.fontDisplay
                font.pixelSize: Theme.szBody
                font.letterSpacing: Theme.trkLabel
                font.capitalization: Theme.labelCase
            }
        }
    }

    Conduit {
        id: strip
        // Modern Cyber: a thin bar Theme.barInset inside the window.
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: Theme.modern ? Theme.barInset : 0 }
        typing: false
        verbs: [
            { key: "SPACE", label: "ask", active: win.open === "ask" },
            { key: "S", label: "sessions", active: win.open === "sessions" },
            { key: "M", label: "memory", active: win.open === "memory" },
            { key: "R", label: "reminders", active: win.open === "reminders" },
            { key: "CTRL+C", label: "stop", active: false, inert: !askProc.running }
        ]
        tail: win.note !== "" ? win.note
            : win.link !== "" ? win.link
            : win.gate ? "waiting for your yes: " + win.gate.subject
            : askProc.running ? "cortex … " + (win.lastTool || "thinking")
            : win.lastMs > 0 ? win.lastModel + "  ·  " + (win.lastMs / 1000).toFixed(1) + " s"
            : win.up ? "↑ ↓ scroll" : "the daemon is down: systemctl --user start cortex"
        tailColor: win.noteBad || (!win.up && win.note === "") ? Theme.alert : win.note !== "" || askProc.running ? Theme.accent : Theme.dim
        onVerb: key => key === "CTRL+C" ? win.stop() : win.openModal({ SPACE: "ask", S: "sessions", M: "memory", R: "reminders" }[key])
    }

    // ---- ask: one line, then gone ----------------------------------------------------
    Modal {
        shown: win.open === "ask"
        title: "ASK"
        side: "SESSION " + win.target + (win.shared ? "  ·  SHARED" : "")
        sideColor: win.shared ? Theme.warn : Theme.dim
        hint: askProc.running ? "CORTEX IS STILL ANSWERING    ESC CLOSE" : "ENTER SENDS    ESC CLOSE"
        onDismissed: win.close()
        Item {
            width: parent.width
            height: 22
            Text {
                id: askCaret
                anchors.verticalCenter: parent.verticalCenter
                text: "▸"
                color: Theme.accent
                font.family: Theme.fontMono
                font.pixelSize: Theme.szValue
            }
            TextInput {
                id: askInput
                anchors { left: askCaret.right; leftMargin: Theme.pad; right: parent.right; verticalCenter: parent.verticalCenter }
                clip: true
                color: Theme.text
                selectionColor: Theme.accentDim
                selectedTextColor: Theme.text
                font.family: Theme.fontMono
                font.pixelSize: Theme.szValue
                Keys.onEscapePressed: win.close()
                Keys.onReturnPressed: send()
                Keys.onEnterPressed: send()
                function send() {
                    if (askProc.running || askInput.text.trim() === "") return;
                    Sfx.play("order");
                    win.ask(askInput.text);
                    askInput.text = "";
                    win.close();
                }
            }
            Text {
                anchors { left: askInput.left; verticalCenter: parent.verticalCenter }
                visible: askInput.text === ""
                text: "ANYTHING: THE SYSTEM, FILES, MUSIC, CHATS, MATHS, A REMINDER"
                color: Theme.faint
                font.family: Theme.fontDisplay
                font.pixelSize: Theme.szMicro
                font.letterSpacing: Theme.trkLabel
                font.capitalization: Theme.labelCase
            }
        }
    }

    // ---- approve: comes up by itself, goes on the answer -------------------------------
    // Hazard tape, because a yes acts on your behalf.
    Modal {
        shown: win.open === "approve"
        title: "APPROVE"
        side: win.gate ? String(win.gate.tool).toUpperCase() : ""
        sideColor: Theme.warn
        hint: "Y ALLOW    N DENY    ESC DENIES"
        onDismissed: win.answer(false)
        Item {
            id: gateKeys
            width: parent.width
            height: gateCol.implicitHeight
            Keys.onPressed: event => {
                const k = event.text.toLowerCase();
                if (k === "y") win.answer(true);
                else if (k === "n" || event.key === Qt.Key_Escape) win.answer(false);
                event.accepted = true;
            }
            Column {
                id: gateCol
                width: parent.width
                spacing: Theme.gap + 2
                HazardTape { width: parent.width; height: 8 }
                Text {
                    width: parent.width
                    wrapMode: Text.Wrap
                    textFormat: Text.PlainText
                    text: win.gate ? win.gate.subject : ""
                    color: Theme.warn
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.szValue
                }
                Text {
                    width: parent.width
                    visible: text !== ""
                    wrapMode: Text.Wrap
                    textFormat: Text.PlainText
                    text: win.gate && win.gate.detail ? win.gate.detail : ""
                    color: Theme.dim
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.szBody
                }
            }
        }
    }

    // ---- sessions -----------------------------------------------------------------
    Modal {
        shown: win.open === "sessions"
        title: "SESSIONS"
        side: "ASKING INTO " + win.target
        hint: "ENTER SHOW AND ASK INTO IT    DEL CLEAR    + A NEW NAME    ESC CLOSE"
        onDismissed: win.close()
        Rows {
            id: sessRows
            placeholder: "FILTER    + A NEW SESSION"
            empty: "NO SESSIONS YET"
            armed: win.arm
            armLabel: "DEL AGAIN: CLEARS IT"
            rows: {
                const r = win.sessList.map(s => ({ key: s.name, text: s.name, lit: s.name === win.target,
                                                   meta: s.messages.filter(m => m.role === "user").length + " TURNS  ·  " + win.ago(s.used) }));
                if (!win.sessions[win.target]) r.unshift({ key: win.target, text: win.target, lit: true, meta: "NEW" });
                return r;
            }
            onSelChanged: win.arm = ""
            onDismiss: win.close()
            onEnter: (typed, row) => {
                const name = typed[0] === "+" ? win.slug(typed.slice(1)) : row ? row.key : "";
                if (name === "") return;
                win.target = name;
                out.follow = true;
                win.close();
            }
            onRemove: row => {
                if (!win.sessions[row.key]) return;
                if (!win.armed(row.key)) return;
                win.run(["clear", "-s", row.key], "CLEARED " + row.key.toUpperCase());
                win.close();
            }
        }
    }

    // ---- memory ---------------------------------------------------------------------
    Modal {
        shown: win.open === "memory"
        title: "MEMORY"
        side: win.facts.length + " / 60  ·  EVERY FACT RIDES IN EVERY PROMPT"
        hint: "↑ ↓ PICK    DEL FORGET    + A NEW FACT, ENTER    ESC CLOSE"
        onDismissed: win.close()
        Rows {
            id: memRows
            placeholder: "FILTER    + A NEW FACT"
            empty: memRows.text === "" ? "NOTHING REMEMBERED YET" : memRows.text[0] === "+" ? "ENTER REMEMBERS IT" : "NO FACT MATCHES"
            armed: win.arm
            // forget removes every fact containing the text, so say how many.
            armLabel: {
                const c = memRows.current;
                const n = c ? win.factList.filter(f => f.text.toLowerCase().indexOf(c.text.toLowerCase()) >= 0).length : 0;
                return n > 1 ? "DEL AGAIN: FORGETS " + n : "DEL AGAIN: FORGETS IT";
            }
            rows: win.factList.map(f => ({ key: "f:" + f.text, text: f.text, meta: win.ago(f.at) }))
            onSelChanged: win.arm = ""
            onDismiss: win.close()
            onEnter: (typed, row) => {
                if (typed[0] === "+" && typed.slice(1).trim() !== "")
                    win.tool("remember", { fact: typed.slice(1).trim() }, "REMEMBERED");
                win.close();
            }
            onRemove: row => {
                if (!win.armed(row.key)) return;
                win.tool("forget", { match: row.text }, "FORGOTTEN");
                win.close();
            }
        }
    }

    // ---- reminders ----------------------------------------------------------------
    Modal {
        shown: win.open === "reminders"
        title: "REMINDERS"
        side: win.remList.length ? "NEXT " + win.when(win.remList[0].at) : ""
        hint: "↑ ↓ PICK    DEL CANCEL    + WHEN AND WHAT, ENTER (CORTEX SETS IT)    ESC CLOSE"
        onDismissed: win.close()
        Rows {
            id: remRows
            placeholder: "FILTER    + IN 20 MINUTES STRETCH"
            empty: remRows.text[0] === "+" ? "ENTER ASKS CORTEX TO SET IT" : "NOTHING PLANNED"
            armed: win.arm
            armLabel: "DEL AGAIN: CANCELS IT"
            rows: win.remList.map(r => ({ key: "r:" + r.id, text: r.text, meta: win.when(r.at) }))
            onSelChanged: win.arm = ""
            onDismiss: win.close()
            onEnter: (typed, row) => {
                if (typed[0] === "+" && typed.slice(1).trim() !== "") win.ask("Set a reminder: " + typed.slice(1).trim());
                win.close();
            }
            onRemove: row => {
                if (!win.armed(row.key)) return;
                win.tool("reminder", { action: "cancel", id: row.key.slice(2) }, "CANCELLED");
                win.close();
            }
        }
    }

    // `qs-cortex --selftest` (apphost/selftest.sh): fixture files in a runtime
    // dir, the output (saved turns plus the live one, and the hand-over when
    // the daemon's save lands), the stream parser and the approval modal,
    // every modal's commit and two-step Del. Never starts cortex.
    Process { id: mk; command: ["mkdir", "-p", win.dataDir] }
    Timer {
        running: win.selftest
        interval: 300
        repeat: true
        property int i: 0
        function fail(m) { console.error("selftest: " + m); }
        function iso(dms) { return new Date(Date.now() + dms).toISOString().replace("Z", "123456Z"); }
        readonly property var saved: ({
            cortex: { used: iso(-2 * 3600000), messages: [
                { role: "user", content: "what is playing" },
                { role: "assistant", content: "", tool_calls: [{ function: { name: "media_control", arguments: { action: "status" } } }] },
                { role: "tool", content: "Nothing playing\nsecond line" },
                { role: "assistant", content: "Nothing is playing." }] },
            phone: { used: iso(-72 * 3600000), messages: [{ role: "user", content: "hey" }] } })
        onTriggered: {
            const H = 3600000, steps = [
                () => mk.running = true,
                () => {
                    sessFile.setText(JSON.stringify(saved));
                    memFile.setText(JSON.stringify([
                        { text: "Jay is the user's brother", at: iso(-240 * H) }, { text: "prefers metric", at: iso(-H) },
                        { text: "likes tea", at: iso(-5 * H) }, { text: "likes tea with honey", at: iso(-4 * H) }]));
                    remFile.setText(JSON.stringify([{ id: "r1", text: "stretch", at: iso(H / 3) }]));
                    win.reloadAll();
                },
                () => {
                    if (win.sessList[0].name !== "cortex" || !win.sessList[0].used) fail("sessions not newest first, or a nanosecond time did not parse");
                    const k = win.output.map(s => s.kind + s.turn).join(",");
                    if (k !== "you1,tool1,result1,text1" || win.output[2].text !== "Nothing playing") fail("output: " + JSON.stringify(win.output));
                    // No tag and no image survives md(), whatever a reply carries.
                    const bad = win.md('hi <img src="http://x/?d"> ![a](http://x/p.png) ![r][ref] </b><!-- --> `Vec<T>`\n```\n<script>\n```');
                    if (/<[a-z\/!?]/i.test(bad) || /!\[/.test(bad)) fail("md() let markup through: " + JSON.stringify(bad));
                    const fb = JSON.stringify(win.fences("a\n```sh\nls <x>\n  ```  \n````\n```\n````\nb\n~~~\nstill streaming"));
                    if (fb !== '[{"kind":"text","text":"a"},{"kind":"code","text":"ls <x>"},{"kind":"code","text":"```"},{"kind":"text","text":"b"},{"kind":"code","text":"still streaming"}]')
                        fail("fences: " + fb);
                    if (bad.replace(/​/g, "") !== 'hi <img src="http://x/?d"> ![a](http://x/p.png) ![r][ref] </b><!-- --> `Vec<T>`\n```\n<script>\n```') fail("md() changed visible text");
                },
                () => {
                    win.ask("hello");
                    win.onChunk('{"type":"token","content":" Hel"}');
                    win.onChunk('{"type":"token","content":"lo"}');
                    win.onChunk('{"type":"tool_call","tool":"run_command","args":{"command":"touch x"}}');
                    win.onChunk('{"type":"approval","id":"a1","tool":"Bash","subject":"touch x"}');
                    if (win.open !== "approve" || !win.gate) fail("an approval did not bring up its modal");
                    win.close();
                    if (win.open !== "approve") fail("a waiting approval was closed without an answer");
                    win.answer(false);
                    if (win.open !== "" || win.gate) fail("the answer did not close the approval");
                    win.onChunk('not json');
                    win.onChunk('{"type":"done","model":"gemma4:12b","total_duration_ms":900}');
                    const k = win.output.slice(4).map(s => s.kind + s.turn).join(",");
                    if (k !== "you2,text2,tool2,error2" || win.output[5].text !== "Hello" || win.lastModel !== "gemma4:12b") fail("live turn: " + JSON.stringify(win.output));
                    // The daemon's save lands: the live turn hands over to the file.
                    const next = JSON.parse(JSON.stringify(saved));
                    next.cortex.used = iso(0);
                    next.cortex.messages.push({ role: "user", content: "hello" }, { role: "assistant", content: "Hello" });
                    sessFile.setText(JSON.stringify(next));
                    sessFile.reload();
                },
                () => {
                    if (win.live || win.output.length !== 6 || win.lastTurn !== 2) fail("the saved turn did not replace the live one: " + JSON.stringify(win.output));
                    win.openModal("memory");
                    memRows.text = "tea";
                    if (memRows.shown.length !== 2) fail("filter: " + memRows.shown.length);
                    memRows.sel = 1;                // "likes tea", which "likes tea with honey" contains
                    memRows.remove(memRows.current);
                    if (win.arm === "" || win.toolLog.length) fail("one Del did more than arm");
                    if (memRows.armLabel !== "DEL AGAIN: FORGETS 2") fail("arm label: " + memRows.armLabel);
                    memRows.remove(memRows.current);
                    if (win.open !== "" || win.toolLog[0][2] !== '{"match":"likes tea"}') fail("a second Del did not forget and close: " + JSON.stringify(win.toolLog));
                    win.openModal("memory");
                    memRows.text = "+likes rain";
                    memRows.enter(memRows.text.trim(), memRows.current);
                    if (win.toolLog[1][2] !== '{"fact":"likes rain"}' || win.open !== "") fail("+ did not remember: " + JSON.stringify(win.toolLog));
                },
                () => {
                    win.openModal("sessions", "phone");
                    if (sessRows.current.key !== "phone") fail("a picked session was not under the cursor");
                    sessRows.enter("", sessRows.current);
                    if (win.target !== "phone" || win.open !== "" || win.output[0].text !== "hey") fail("picking a session did not show it");
                    win.openModal("sessions");
                    sessRows.text = "+My Test Session";
                    sessRows.enter(sessRows.text.trim(), sessRows.current);
                    if (win.target !== "my-test" || win.output.length !== 0) fail("+ did not start a session: " + win.target);
                    win.exec("session cortex");
                    win.openModal("reminders", "r:r1");
                    remRows.remove(remRows.current);
                    remRows.remove(remRows.current);
                    const c = win.toolLog[win.toolLog.length - 1];
                    if (c[1] !== "reminder" || c[2] !== '{"action":"cancel","id":"r1"}') fail("cancel: " + JSON.stringify(c));
                    win.exec("ask what time is it");
                    if (win.asked !== "what time is it" || !win.live || win.open !== "") fail("qs-do ask");
                },
                () => Qt.quit()
            ];
            steps[i++]();
        }
    }
}
