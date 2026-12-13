// Specter: PipeWire audio graph, node patchbay, routing and mixer.
//
// On the Signal Field direction: the field is a rack of audio nodes (Sinks,
// Sources, Streams) and active links. The lens shows the selected node's
// channels, gain, properties, and allows instant patching/unlinking.
// Orders travel through the conduit or headlessly via qs-do specter <order>.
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
    title: "Specter — Audio Patchbay & Matrix"
    color: "transparent"

    readonly property string tool: Quickshell.env("HOME") + "/.config/hypr/bin/specter"
    readonly property bool selftest: Qt.application.arguments.indexOf("--selftest") >= 0

    // ---- Data Snapshot ----------------------------------------------------
    property var snap: null
    property var sinks: snap ? (snap.sinks || []) : []
    property var sources: snap ? (snap.sources || []) : []
    property var streams: snap ? (snap.streams || []) : []
    property var links: snap ? (snap.links || []) : []
    property var defaults: snap ? (snap.defaults || {}) : ({})

    readonly property var allNodes: sinks.concat(sources).concat(streams)

    property int selId: 0
    property string filter: "all"        // "all" | "sinks" | "sources" | "streams"
    property string term: ""
    property string note: ""
    property bool noteBad: false

    function say(text, bad) { win.note = text; win.noteBad = !!bad; }

    Process {
        id: snapProc
        command: [win.tool, "snapshot"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    win.snap = JSON.parse(text);
                    if (win.selId === 0 && win.allNodes.length > 0) {
                        // Select default sink first, or top node
                        const def = win.allNodes.find(n => n.is_default) || win.allNodes[0];
                        if (def) win.selId = def.id;
                    }
                } catch (e) {}
            }
        }
    }

    Timer {
        interval: 2000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!snapProc.running) snapProc.running = true
    }

    // ---- Actions ----------------------------------------------------------
    Process {
        id: actProc
        property string label: ""
        stdout: StdioCollector { id: actOut }
        onExited: code => {
            const outText = actOut.text.trim();
            win.say(code === 0 ? actProc.label + " — OK" : (outText || actProc.label + " FAILED").toUpperCase(), code !== 0);
            snapProc.running = true;
        }
    }

    function runAction(label, args) {
        if (actProc.running || win.selftest) return;
        actProc.label = label;
        actProc.command = [win.tool, "run"].concat(args);
        actProc.running = true;
    }

    function setVolume(id, val) {
        win.runAction("VOL " + Math.round(val * 100) + "%", ["volume", "" + id, "" + val]);
    }

    function toggleMute(id) {
        win.runAction("MUTE " + id, ["mute", "" + id, "toggle"]);
    }

    function setDefault(id) {
        win.runAction("DEFAULT " + id, ["default", "" + id]);
    }

    function createLink(outP, inP) {
        win.runAction("LINK " + outP + " -> " + inP, ["link", outP, inP]);
    }

    function destroyLink(outP, inP) {
        win.runAction("UNLINK " + outP + " -> " + inP, ["unlink", outP, inP]);
    }

    function killProcess(pid) {
        win.runAction("KILL PID " + pid, ["kill", "" + pid]);
    }

    // Selected node object
    readonly property var cur: win.allNodes.find(n => n.id === win.selId) || null

    function matches(n) {
        if (win.filter === "sinks" && n.media_class !== "Audio/Sink") return false;
        if (win.filter === "sources" && n.media_class !== "Audio/Source") return false;
        if (win.filter === "streams" && n.media_class.indexOf("Stream") < 0 && !n.app) return false;
        if (win.term === "") return true;
        const q = win.term.toLowerCase();
        return (n.name && n.name.toLowerCase().indexOf(q) >= 0)
            || (n.nick && n.nick.toLowerCase().indexOf(q) >= 0)
            || (n.desc && n.desc.toLowerCase().indexOf(q) >= 0)
            || (n.app && n.app.toLowerCase().indexOf(q) >= 0);
    }

    // Filtered lists
    readonly property var filteredSinks: win.sinks.filter(win.matches)
    readonly property var filteredSources: win.sources.filter(win.matches)
    readonly property var filteredStreams: win.streams.filter(win.matches)

    // Remote integration for qs-do specter <order>
    Remote {
        app: "specter"
        ready: win.allNodes.length > 0
        onCommand: line => { win.exec(line); raise(); }
    }

    // Keyboard navigation
    Shortcut { sequence: "/"; onActivated: conduit.focusInput() }
    Shortcut { sequence: "Ctrl+1"; onActivated: win.exec("all") }
    Shortcut { sequence: "Ctrl+2"; onActivated: win.exec("sinks") }
    Shortcut { sequence: "Ctrl+3"; onActivated: win.exec("sources") }
    Shortcut { sequence: "Ctrl+4"; onActivated: win.exec("apps") }
    Shortcut {
        sequence: "m"
        onActivated: if (win.cur) win.toggleMute(win.cur.id)
    }
    Shortcut {
        sequence: "+"
        onActivated: if (win.cur) win.setVolume(win.cur.id, Math.min(1.5, win.cur.volume + 0.05))
    }
    Shortcut {
        sequence: "-"
        onActivated: if (win.cur) win.setVolume(win.cur.id, Math.max(0.0, win.cur.volume - 0.05))
    }

    // ---- Conduit Language -------------------------------------------------
    //   all | sinks | sources | apps
    //   vol <val> | vol <id> <val>
    //   mute | mute <id>
    //   default <id>
    //   link <out> <in>
    //   unlink <out> <in>
    //   ?term    filter nodes
    function exec(line) {
        const raw = line.trim();
        if (raw === "") return;
        win.say("", false);
        const parts = raw.split(/\s+/);
        const cmd = parts[0].toLowerCase();
        const arg1 = parts[1] || "";
        const arg2 = parts[2] || "";

        if (cmd === "all") { win.filter = "all"; win.term = ""; return; }
        if (cmd === "sinks" || cmd === "outputs") { win.filter = "sinks"; return; }
        if (cmd === "sources" || cmd === "inputs" || cmd === "mics") { win.filter = "sources"; return; }
        if (cmd === "apps" || cmd === "streams") { win.filter = "streams"; return; }
        if (cmd === "rescan" || cmd === "refresh") { snapProc.running = true; return; }

        if (cmd === "vol" || cmd === "volume") {
            if (arg2) {
                const targetId = parseInt(arg1) || (win.cur ? win.cur.id : 0);
                const val = parseFloat(arg2) || (parseInt(arg2) / 100.0);
                if (targetId) win.setVolume(targetId, val);
            } else if (arg1 && win.cur) {
                const val = parseFloat(arg1) || (parseInt(arg1) / 100.0);
                win.setVolume(win.cur.id, val);
            }
            return;
        }

        if (cmd === "mute") {
            const targetId = parseInt(arg1) || (win.cur ? win.cur.id : 0);
            if (targetId) win.toggleMute(targetId);
            return;
        }

        if (cmd === "default") {
            const targetId = parseInt(arg1) || (win.cur ? win.cur.id : 0);
            if (targetId) win.setDefault(targetId);
            return;
        }

        if (cmd === "link" && arg1 && arg2) {
            win.createLink(arg1, arg2);
            return;
        }

        if (cmd === "unlink" && arg1) {
            win.destroyLink(arg1, arg2);
            return;
        }

        if (cmd.startsWith("?")) {
            win.term = raw.slice(1).trim();
            return;
        }

        // Search term or name match
        const hit = win.allNodes.find(n => (n.nick && n.nick.toLowerCase().indexOf(raw.toLowerCase()) >= 0)
                                        || (n.app && n.app.toLowerCase().indexOf(raw.toLowerCase()) >= 0)
                                        || (n.name && n.name.toLowerCase().indexOf(raw.toLowerCase()) >= 0));
        if (hit) {
            win.selId = hit.id;
            win.say("SELECTED " + (hit.nick || hit.name).toUpperCase(), false);
        } else {
            win.term = raw;
        }
    }

    // ---- Drawing ----------------------------------------------------------
    // Modern Cyber: the slab; Hyprland rounds the window to Theme.radius (rules.lua).
    Rectangle { anchors.fill: parent; radius: Theme.radius; color: Theme.modern ? Theme.slab : Theme.card }

    // EdgeRuler Top Telemetry
    EdgeRuler {
        id: ruler
        width: parent.width
        cells: [
            ["SINKS", "" + win.sinks.length],
            ["SOURCES", "" + win.sources.length],
            ["STREAMS", "" + win.streams.length],
            ["LINKS", "" + win.links.length],
            ["DEFAULT", win.defaults.sink ? win.defaults.sink.split(".").slice(-1)[0] : "—"],
            ["FILTER", win.filter.toUpperCase()]
        ]
        readout: win.cur ? (win.cur.nick || win.cur.name) + "  [" + Math.round(win.cur.volume * 100) + "%" + (win.cur.muted ? " MUTED" : "") + "]" : ""
    }

    // Body: Matrix Field on Left, Lens on Right
    Item {
        id: body
        anchors { top: ruler.bottom; bottom: conduit.top; left: parent.left; right: parent.right }
        readonly property int lensW: 460

        // The Rack Signal Field
        Flickable {
            id: fieldScroll
            anchors { left: parent.left; right: lensBox.left; top: parent.top; bottom: parent.bottom; margins: Theme.gutter }
            contentHeight: rackCol.implicitHeight + 40
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: rackCol
                width: fieldScroll.width - 10
                spacing: Theme.gutter

                // Sinks Section
                Column {
                    width: parent.width
                    spacing: Theme.pad
                    visible: win.filteredSinks.length > 0

                    Row {
                        spacing: Theme.gap + 2
                        Badge { text: "OUTPUTS"; tint: Theme.accent }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "AUDIO SINKS (" + win.filteredSinks.length + ")"
                            color: Theme.dim
                            font.family: Theme.fontDisplay
                            font.pixelSize: Theme.szMicro
                            font.letterSpacing: Theme.trkLabel
                            font.capitalization: Theme.labelCase
                        }
                    }

                    Flow {
                        width: parent.width
                        spacing: Theme.pad
                        Repeater {
                            model: win.filteredSinks
                            NodeCard {
                                width: Math.max(340, Math.floor((rackCol.width - Theme.pad) / 2))
                                node: modelData
                                selected: win.selId === modelData.id
                                onClicked: win.selId = modelData.id
                            }
                        }
                    }
                }

                // Sources Section
                Column {
                    width: parent.width
                    spacing: Theme.pad
                    visible: win.filteredSources.length > 0

                    Row {
                        spacing: Theme.gap + 2
                        Badge { text: "INPUTS"; tint: Theme.accent2 }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "AUDIO SOURCES / MICROPHONES (" + win.filteredSources.length + ")"
                            color: Theme.dim
                            font.family: Theme.fontDisplay
                            font.pixelSize: Theme.szMicro
                            font.letterSpacing: Theme.trkLabel
                            font.capitalization: Theme.labelCase
                        }
                    }

                    Flow {
                        width: parent.width
                        spacing: Theme.pad
                        Repeater {
                            model: win.filteredSources
                            NodeCard {
                                width: Math.max(340, Math.floor((rackCol.width - Theme.pad) / 2))
                                node: modelData
                                selected: win.selId === modelData.id
                                onClicked: win.selId = modelData.id
                            }
                        }
                    }
                }

                // Streams Section
                Column {
                    width: parent.width
                    spacing: Theme.pad
                    visible: win.filteredStreams.length > 0

                    Row {
                        spacing: Theme.gap + 2
                        Badge { text: "STREAMS"; tint: Theme.warn }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "APPLICATION AUDIO STREAMS (" + win.filteredStreams.length + ")"
                            color: Theme.dim
                            font.family: Theme.fontDisplay
                            font.pixelSize: Theme.szMicro
                            font.letterSpacing: Theme.trkLabel
                            font.capitalization: Theme.labelCase
                        }
                    }

                    Flow {
                        width: parent.width
                        spacing: Theme.pad
                        Repeater {
                            model: win.filteredStreams
                            NodeCard {
                                width: Math.max(340, Math.floor((rackCol.width - Theme.pad) / 2))
                                node: modelData
                                selected: win.selId === modelData.id
                                onClicked: win.selId = modelData.id
                            }
                        }
                    }
                }

                Text {
                    visible: win.filteredSinks.length === 0 && win.filteredSources.length === 0 && win.filteredStreams.length === 0
                    text: "NO AUDIO NODES MATCHING FILTER"
                    color: Theme.faint
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.szBody
                    anchors.horizontalCenter: parent.horizontalCenter
                    topPadding: 40
                }
            }
        }

        // Side Lens Container
        Rectangle {
            id: lensBox
            anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
            width: body.lensW
            // Modern Cyber: the lens is the slab itself; space sets it apart.
            color: Theme.modern ? "transparent" : Theme.cardDark
            border.width: Theme.modern ? 0 : 1
            border.color: Theme.line2

            PatchLens {
                anchors.fill: parent
                node: win.cur
                allNodes: win.allNodes
                links: win.links
                defaults: win.defaults
                onSetVolume: (id, val) => win.setVolume(id, val)
                onToggleMute: id => win.toggleMute(id)
                onSetDefault: id => win.setDefault(id)
                onCreateLink: (outP, inP) => win.createLink(outP, inP)
                onDestroyLink: (outP, inP) => win.destroyLink(outP, inP)
                onKillProcess: pid => win.killProcess(pid)
            }
        }
    }

    // Bottom Conduit
    Conduit {
        id: conduit
        // Modern Cyber: a thin bar Theme.barInset inside the window.
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: Theme.modern ? Theme.barInset : 0 }
        verbs: [
            { key: "all",     label: "ALL",     active: win.filter === "all" },
            { key: "sinks",   label: "SINKS",   active: win.filter === "sinks" },
            { key: "sources", label: "SOURCES", active: win.filter === "sources" },
            { key: "apps",    label: "APPS",    active: win.filter === "streams" },
            { key: "vol 80%", label: "VOL",     inert: true },
            { key: "mute",    label: "MUTE",    active: win.cur && win.cur.muted },
            { key: "default", label: "DEFAULT", inert: true }
        ]
        status: win.note !== "" ? win.note : (win.cur ? (win.cur.nick || win.cur.name).toUpperCase() : "READY")
        onCommand: line => win.exec(line)
        onVerb: key => win.exec(key)
        onCleared: { win.term = ""; win.filter = "all"; win.say("", false); }
    }
}
