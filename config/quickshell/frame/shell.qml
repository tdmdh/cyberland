// The persistent desktop frame -- Smart Dynamic Cyber Island.
//
// All perimeter corner nodes have been unified into ONE intelligent, context-aware
// Dynamic Cyber Island sitting at top-center on WlrLayer.Bottom.
//
// ONE GRAMMAR FOR EVERY MODE:
//
//   [WS 03 tape] | [LABEL 日本] [HERO] [instrument] [context] | [RAIL]
//
// - WS is on screen in every mode but the media strip, where the cover takes
//   its slot and the cover's tint (trackmeta) takes the outline. RAIL (disk,
//   mouse, mic/cast/rec, build) is on screen in every mode and nothing hides
//   it -- music used to, which hid a hot mic mid-call.
// - Ornament only where it carries data (the Signal Field rule the apps and
//   the deck follow). The one glyph left is the music spectrum (Glyph.qml),
//   which is the audio; a mode whose meter already says its number has no
//   face beside it. Agent mode's instrument is AgentLanes: Agent Bay's lanes
//   at strip size.
// - LABEL is 10px dim + JP in accent, decrypting once (GlitchText) on entry.
//   HERO is the one 15px mono value a mode has. Meters are cells, never bars.
// - The strip is always 36px. Only the island itself bounces (OutBack); its
//   contents crossfade. Warn/alert colour the outline, glyph and hero; the
//   fill stays dark so labels stay legible on any wallpaper.
// - The satellite pill carries media only, while another mode holds the strip.
// - With synced lyrics (LRCLIB, via trackmeta) the current line replaces the
//   title in the media strip, and the open media card shows three lines.
//
// The island is the ONLY part of the frame that takes input: the mask is the
// hover zone around it, so the rest of the full-screen surface stays
// click-through over the desktop. Sharp corners (radius: 0), wallpaper reactive.
//
// Modern Cyber: no hairline; the island floats 6px below the edge as a
// capsule (radius half its height, 20 once open), its cards nested at 20 - 12;
// warn, alert and the media tint glow on its edge instead of colouring an
// outline. The strip's pieces follow the deck's: round beads, a line meter,
// lowercase labels, space where the dividers were.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Services.Pipewire
import Quickshell.Services.Mpris
import "./common"

ShellRoot {
    id: root

    readonly property int bandTop: 44
    readonly property int bandBottom: 14
    readonly property int gap: 5
    readonly property int inset: 8
    readonly property int pad: 14
    readonly property int islandY: 6
    readonly property int islandH: 28

    // Startup arming guard: prevents transient morphs on boot
    property bool armed: false
    Timer { interval: 900; running: true; onTriggered: root.armed = true }

    SystemClock { id: clock; precision: SystemClock.Minutes }

    // ---- Audio & OSD Service ---------------------------------------------
    PwObjectTracker { objects: [Pipewire.defaultAudioSink] }
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property real volume: (sink && sink.audio) ? sink.audio.volume : 0
    readonly property bool muted:  (sink && sink.audio) ? sink.audio.muted  : false

    property string osdLabel: "VOL"
    property string osdReadout: "0%"
    property real   osdMeter: 0
    property string osdKind: "volume" // "volume" | "brightness"

    Timer { id: osdTimer; interval: 1500 }

    function triggerOsd(kind, label, readout, meter) {
        if (!root.armed) return;
        root.osdKind = kind;
        root.osdLabel = label;
        root.osdReadout = readout;
        root.osdMeter = meter;
        osdTimer.restart();
    }

    onVolumeChanged: {
        root.triggerOsd("volume", "VOL", Math.round(root.volume * 100) + "%", root.volume);
    }
    onMutedChanged: {
        root.triggerOsd("volume", root.muted ? "MUTED" : "VOL",
                        root.muted ? "—" : Math.round(root.volume * 100) + "%",
                        root.muted ? 0 : root.volume);
    }

    // Quick Audio Output Sink Cycler (keybind or IPC)
    Process {
        id: sinkCycleProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(text);
                    if (data && (data.label || data.nick)) {
                        root.triggerOsd("sink", "OUTPUT", data.label || data.nick, (data.volume || 100) / 100);
                    }
                } catch (e) {}
            }
        }
    }

    function cycleAudioSink(): void {
        if (!sinkCycleProc.running) {
            sinkCycleProc.command = [Quickshell.env("HOME") + "/.config/hypr/bin/audioprobe", "cycle-sink"];
            sinkCycleProc.running = true;
        }
    }

    IpcHandler {
        target: "audio"
        function cycle(): void { root.cycleAudioSink(); }
        function cycleSink(): void { root.cycleAudioSink(); }
    }

    // Public hook for brightness triggers (e.g. from hyprland binds or scripts)
    function showBrightness(pct) {
        const val = Math.max(0, Math.min(100, Math.round(pct)));
        root.triggerOsd("brightness", "BRI", val + "%", val / 100);
    }

    // ---- MPRIS Media Service & CAVA Telemetry ---------------------------
    readonly property var player: Mpris.players.values.find(p => p.isPlaying)
                               ?? (Mpris.players.values[0] ?? null)
    readonly property string trackTitle: (player && player.trackTitle) ? player.trackTitle : ""
    readonly property string trackArtist: (player && (player.trackArtist || player.trackArtists))
                                         ? String(player.trackArtist || player.trackArtists) : ""
    readonly property string trackArtUrl: (player && player.trackArtUrl) ? player.trackArtUrl : ""
    readonly property bool isPlaying: player !== null && player.isPlaying
    property string lastTrack: ""

    Timer { id: trackTimer; interval: 2200 }

    onTrackTitleChanged: {
        if (root.armed && root.trackTitle !== "" && root.trackTitle !== root.lastTrack && root.isPlaying) {
            root.lastTrack = root.trackTitle;
            trackTimer.restart();
        }
    }

    property var cavaLevels: [0, 0, 0, 0, 0, 0]
    property int openIslands: 0     // windows whose island is expanded

    Process {
        id: cavaProc
        // The bars are live wherever they show, and they show only while playing.
        // ponytail: this holds the desktop at full composite rate for as long as
        // music plays (~25 points of GPU, measured 2026-09-12). Chosen on purpose;
        // gate on root.openIslands again if that cost starts to matter.
        running: root.isPlaying
        command: ["cava", "-p", Quickshell.shellDir + "/cava.conf"]
        stdout: SplitParser {
            onRead: line => {
                if (!line) return;
                const parts = line.split(";");
                if (parts.length >= 6) {
                    const b = [];
                    for (let i = 0; i < 6; i++) {
                        const v = parseInt(parts[i]);
                        b.push(isNaN(v) ? 0 : Math.max(0, Math.min(100, v)));
                    }
                    root.cavaLevels = b;
                }
            }
        }
    }

    // ---- Track metadata: cover, cover tint, synced lyrics -----------------
    // hypr/bin/trackmeta does the work once per track: downloads the cover,
    // runs wallust on it for the media tint (lifted to the accent's 7:1, or ""
    // for a grey cover), and fetches time-synced lyrics from LRCLIB. Both are
    // cached on disk, so a replayed track costs nothing.
    property string trackArt: ""          // local cover file, "" until fetched
    property string trackTint: ""         // "#RRGGBB" from the cover, "" = none
    property var    lyrics: []            // [[seconds, line], ...] or []
    readonly property color mediaTint: root.trackTint !== "" ? root.trackTint : Theme.accent
    readonly property bool  hasLyrics: root.lyrics.length > 0

    // Spotify sends title, artist and art as separate updates; settle first.
    readonly property string trackKey: root.trackArtUrl + "\n" + root.trackArtist + "\n" + root.trackTitle
    onTrackKeyChanged: { root.lyrics = []; metaSettle.restart(); }
    Timer {
        id: metaSettle
        interval: 400
        onTriggered: {
            metaProc.running = false;
            if (root.trackTitle === "" && root.trackArtUrl === "") return;
            metaProc.command = [Quickshell.env("HOME") + "/.config/hypr/bin/trackmeta",
                                "--bg", Theme.bg.toString(),
                                root.trackArtUrl, root.trackArtist, root.trackTitle,
                                (root.player && root.player.trackAlbum) || "",
                                String(root.player && root.player.lengthSupported ? root.player.length : 0)];
            metaProc.running = true;
        }
    }
    Process {
        id: metaProc
        stdout: StdioCollector {
            onStreamFinished: {
                let d;
                try { d = JSON.parse(text); } catch (e) { return; }
                // A killed run for the previous track can still land here.
                if (d.title !== root.trackTitle || d.artist !== root.trackArtist) return;
                root.trackArt = d.art || "";
                root.trackTint = d.tint || "";
                root.lyrics = d.lyrics || [];
            }
        }
    }

    // The current lyric. The player's position is polled 4x a second, and
    // only while synced lyrics are playing; cava already holds the compositor
    // at full rate then, so this adds no frames, and the text commits only
    // when the line changes.
    property real lyricPos: 0
    Timer {
        interval: 250; repeat: true
        running: root.isPlaying && root.hasLyrics
        onTriggered: {
            root.player.positionChanged();
            root.lyricPos = root.player.position;
        }
    }
    // Index of the line being sung, -1 before the first. The 0.15s lead
    // covers the poll. The expanded card reads the index for its three lines.
    readonly property int lyricIndex: {
        const l = root.lyrics;
        let idx = -1;
        for (let i = 0; i < l.length && l[i][0] <= root.lyricPos + 0.15; i++) idx = i;
        return idx;
    }
    // "" before the first line and through instrumental breaks (LRCLIB marks
    // them ♪): the strip shows the title there instead.
    readonly property string lyricLine: {
        const line = root.lyricIndex >= 0 ? root.lyrics[root.lyricIndex][1] : "";
        return line === "♪" ? "" : line;
    }

    // ---- Workspaces ------------------------------------------------------
    readonly property int focusedWsId: Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : 1
    // Ids of workspaces with windows. Re-evaluates as windows open, close
    // and move, because the binding reads every workspace's toplevels.
    readonly property var occupiedWs: Hyprland.workspaces.values
        .filter(w => w.toplevels.values.length > 0).map(w => w.id)

    // ---- Agent Activity Telemetry ----------------------------------------
    property string busyTool: ""
    property double busyAt: 0
    property int    busyErrs: 0

    Process {
        running: true
        command: ["tail", "-F", "-n", "0",
                  (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/agentbus.jsonl"]
        stdout: SplitParser {
            onRead: line => {
                let e; try { e = JSON.parse(line); } catch (err) { return; }
                approve.onBus(e);
                agents.ingest(e);
                if (e.ev === "PreToolUse") {
                    root.busyTool = e.tool || "?"; root.busyAt = Date.now();
                } else if (e.ev === "UserPromptSubmit") {
                    root.busyTool = "thinking"; root.busyAt = Date.now();
                } else if (e.ev === "PostToolUse") {
                    root.busyAt = Date.now();
                    if (e.err) root.busyErrs++;
                } else if (e.ev === "Stop" || e.ev === "SessionEnd") {
                    root.busyTool = ""; root.busyErrs = 0;
                }
            }
        }
    }
    Timer {
        interval: 2000; running: true; repeat: true
        onTriggered: {
            if (root.busyTool !== "" && Date.now() - root.busyAt > 6000)
                root.busyTool = "";
            agents.sweep();
        }
    }

    // ---- Approval Card ---------------------------------------------------
    // Claude Code permission requests parked by hypr/bin/qs-approve. See Approve.qml.
    Approve { id: approve }

    // ---- Capture: mic / cast tags and the instant-replay recorder --------
    // See Capture.qml. Replay confirmations reuse the OSD below.
    Capture {
        id: cap
        onOsd: (kind, label, readout, meter) => root.triggerOsd(kind, label, readout, meter)
    }

    // ---- Focus session -----------------------------------------------------
    // See Focus.qml. The end is announced on the OSD and as a notification,
    // since the OSD's 1.5s is easy to miss if you are heads-down.
    Focus {
        id: focusSess
        onDone: {
            root.triggerOsd("clip", "FOCUS", "DONE · " + focusSess.total + "m", 1);
            Quickshell.execDetached(["notify-send", "-a", "Focus", "Focus session done",
                                     focusSess.total + " minutes. Take a break."]);
        }
    }

    // ---- Notifications -----------------------------------------------------
    // The notify module owns the server and the history; the island draws the
    // popups. notify rewrites this file whenever its live set changes (see the
    // end of notify/shell.qml), and the island answers over notify's IPC.
    property var notifs: []      // newest first: { id, app, summary, body, crit, actions }
    FileView {
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/notify-popups.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { root.notifs = JSON.parse(text()) || []; } catch (e) { root.notifs = []; } }
        onLoadFailed: root.notifs = []
    }
    function notifyCall(fn: string, id: int, action: string): void {
        Quickshell.execDetached(["qs", "-c", "notify", "ipc", "call", "notify", fn, String(id)]
                                .concat(action !== "" ? [action] : []));
    }

    // ---- Agent sessions, for the hover card ------------------------------
    // See Agents.qml; fed from the agent bus tail above.
    Agents { id: agents }

    // ---- Hover expansion, pinned -----------------------------------------
    // Holds every island open. Hover cannot be driven from a script, so this is
    // how the cards get checked, and it is handy from a keybind:
    //   qs -c frame ipc call expand toggle
    property bool pinExpand: false
    IpcHandler {
        target: "expand"
        function toggle(): void { root.pinExpand = !root.pinExpand; }
    }

    // ---- Cortex Neural Agent Integration ---------------------------------
    property string cortexPrompt: ""
    property string cortexResponse: ""
    property string cortexTool: ""
    property string cortexToolResult: ""
    property string cortexStatus: "IDLE"
    property bool cortexActive: false
    property bool cortexAutoExpand: false
    property string cortexError: ""
    property bool cortexVoiceActive: false
    property real cortexVoiceLevel: 0   // mic loudness 0..1 from `cortex voice`, sent only on change

    function askCortex(promptText: string): void {
        const p = promptText.trim();
        if (p === "" || !Sys.cortex) return;

        root.stopVoice();

        root.cortexPrompt = p;
        root.cortexResponse = "";
        root.cortexTool = "";
        root.cortexToolResult = "";
        root.cortexError = "";
        root.cortexStatus = "THINKING";
        root.cortexActive = true;
        root.cortexAutoExpand = true;

        cortexProc.running = false;
        cortexProc.command = [
            Quickshell.env("HOME") + "/.config/hypr/bin/cortex",
            "prompt",
            "--session", "island",
            "--raw",
            p
        ];
        cortexProc.running = true;
    }

    function toggleVoice(): void {
        if (root.cortexVoiceActive) {
            root.stopVoice();
        } else {
            root.startVoice();
        }
    }

    function startVoice(): void {
        if (!Sys.cortex) return;
        root.cortexPrompt = "Listening…";
        root.cortexResponse = "";
        root.cortexTool = "";
        root.cortexToolResult = "";
        root.cortexError = "";
        root.cortexStatus = "LISTENING";
        root.cortexActive = true;
        root.cortexAutoExpand = true;
        root.cortexVoiceActive = true;
        root.cortexVoiceLevel = 0;

        cortexProc.running = false;
        cortexVoiceProc.running = false;
        cortexVoiceProc.command = [
            Quickshell.env("HOME") + "/.config/hypr/bin/cortex",
            "voice",
            "--raw"
        ];
        cortexVoiceProc.running = true;
    }

    function stopVoice(): void {
        root.cortexVoiceActive = false;
        cortexVoiceProc.running = false;
        root.dismissCortex();
    }

    function dismissCortex(): void {
        root.cortexActive = false;
        root.cortexAutoExpand = false;
        root.cortexVoiceActive = false;
        cortexProc.running = false;
        cortexVoiceProc.running = false;
        Quickshell.execDetached([
            Quickshell.env("HOME") + "/.config/hypr/bin/cortex",
            "clear", "--session", "island"
        ]);
    }

    Process {
        id: cortexProc
        stdout: SplitParser {
            onRead: line => {
                if (!line.trim()) return;
                try {
                    const chunk = JSON.parse(line);
                    root.handleCortexChunk(chunk);
                } catch (e) {
                    root.cortexResponse += line + "\n";
                }
            }
        }
        stderr: SplitParser {
            onRead: line => {}
        }
        onExited: {
            if (root.cortexActive && root.cortexStatus !== "DONE" && root.cortexStatus !== "ERROR") {
                root.cortexStatus = "DONE";
            }
        }
    }

    Process {
        id: cortexVoiceProc
        stdout: SplitParser {
            onRead: line => {
                if (!line.trim()) return;
                try {
                    const chunk = JSON.parse(line);
                    root.handleCortexChunk(chunk);
                } catch (e) {
                    // ignore non-json log lines
                }
            }
        }
        stderr: SplitParser {
            onRead: line => {}
        }
        onExited: {
            root.cortexVoiceActive = false;
            if (root.cortexActive && root.cortexStatus !== "ERROR") {
                root.cortexStatus = "DONE";
            }
        }
    }

    function handleCortexChunk(chunk: var): void {
        if (!chunk || !chunk.type) return;
        switch (chunk.type) {
        case "voice_user":
            root.cortexPrompt = chunk.text;
            root.cortexResponse = "";
            root.cortexStatus = "THINKING";
            break;
        case "voice_status":
            root.cortexStatus = chunk.status;
            break;
        case "voice_level":
            root.cortexVoiceLevel = chunk.level;
            break;
        case "token":
            root.cortexResponse += chunk.content;
            root.cortexStatus = "STREAMING";
            break;
        case "tool_call":
            root.cortexTool = chunk.tool || "tool";
            root.cortexStatus = "TOOL";
            break;
        case "tool_result":
            root.cortexToolResult = String(chunk.result || "");
            break;
        case "done":
            root.cortexStatus = "DONE";
            break;
        case "error":
            root.cortexStatus = "ERROR";
            // cortex sends the text as `error`; `content` is from older builds.
            root.cortexError = chunk.error || chunk.content || "Inference error";
            break;
        }
    }

    IpcHandler {
        target: "cortex"
        function ask(prompt: string): void { root.askCortex(prompt); }
        function dismiss(): void { root.dismissCortex(); }
        function close(): void { root.dismissCortex(); }
        function voice(): void { root.toggleVoice(); }
        function toggle_voice(): void { root.toggleVoice(); }
    }

    // ---- Compute Load State (Schmitt trigger + dwell) --------------------
    // Lives on root, not per-window: one machine for every monitor's island.
    //
    // A single threshold was flicker. sysbus pushes every 2s, so a CPU sitting
    // on 70 morphed the island in and out on every tick, each morph carrying a
    // 1.15 OutBack overshoot. Enter on the hot band, leave only once below the
    // cool band, and hold 4s past the last hot reading so a two-second build
    // does not flash the readout and vanish.
    // ponytail: thresholds and the 4s dwell are hand-tuned against this box's
    // sysbus cadence, and nothing drives them in a test -- checking them would
    // mean an IpcHandler existing only to be poked. Re-tune here if the island
    // twitches; add the handler only if this stops being obvious by reading.
    property bool isHighCompute: false
    readonly property bool computeHot:  (Sys.cpu >= 70 || Sys.gpu >= 60 || Sys.temp >= 75)
    readonly property bool computeCool: (Sys.cpu <  60 && Sys.gpu <  50 && Sys.temp <  70)

    onComputeHotChanged: if (root.computeHot) {
        root.isHighCompute = true;
        computeDwell.restart();
    }

    Timer {
        id: computeDwell
        interval: 4000
        // Fires 4s after the last hot reading. Below the cool band -> drop it.
        // Still in the dead zone between the bands -> keep holding and recheck,
        // rather than dropping into the flicker the two bands exist to prevent.
        onTriggered: {
            if (root.computeCool) root.isHighCompute = false;
            else computeDwell.restart();
        }
    }

    // ---- Peripheral Hardware Telemetry (Mouse Battery) -------------------
    property string mouseBat: ""
    readonly property bool mouseLow: root.mouseBat === "Low" || root.mouseBat === "Critical"
    FileView {
        id: mouseFile
        path: "/sys/class/power_supply/hidpp_battery_0/capacity_level"
        onLoaded: root.mouseBat = text().trim()
        onLoadFailed: root.mouseBat = ""
    }
    Timer {
        interval: 300000; running: true; repeat: true; triggeredOnStart: true
        onTriggered: mouseFile.reload()
    }

    Component.onCompleted: {
        void Sys.cpu;
    }

    // ---- Micro Components ------------------------------------------------
    // A still status square. Chips that can stay lit for hours (disk, mouse,
    // a whole gaming session in compute mode) must not blink: one looping
    // animation holds the desktop at full composite rate. Colour is the signal.
    component Bead: Rectangle {
        width: 5
        height: 5
        radius: Theme.modern ? 2.5 : 0
        anchors.verticalCenter: parent.verticalCenter
    }

    // The island's spring: bounces on the way out, settles flat on the way in.
    // An overshoot while shrinking dips the box inside its own content -- a
    // closing card took the box ~12px under the strip. Driven from a handler,
    // not a Behavior, so the direction is read before the animation starts.
    component Morph: NumberAnimation {
        duration: Theme.morphMs
        function go(v: real): void {
            stop();
            easing.type = v > target[property] ? Easing.OutBack : Easing.OutCubic;
            to = v;
            start();
        }
    }

    component Divider: Rectangle {
        width: 1
        height: 12
        radius: 0
        anchors.verticalCenter: parent.verticalCenter
        color: Theme.edge
        opacity: Theme.modern ? 0 : 1   // Modern Cyber: the space stays, the rule goes
    }

    // ---- The strip grammar ------------------------------------------------
    // LABEL: EN decrypts once when its mode takes the strip (`live` going true),
    // a 120ms transient in GlitchText, then sits still.
    component ModeLabel: Row {
        id: ml
        property string en
        property string jp
        property bool   live: false
        property color  tint: Theme.dim
        spacing: 5
        anchors.verticalCenter: parent.verticalCenter
        onLiveChanged: if (live) glitch.trigger()
        GlitchText {
            id: glitch
            anchors.verticalCenter: parent.verticalCenter
            text: ml.en
            color: ml.tint
            pixelSize: Theme.szMicro
            letterSpacing: Theme.trkLabel
            weight: Font.Bold
            capitalization: Theme.labelCase
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: ml.jp !== "" && Theme.showJP
            text: ml.jp
            color: Theme.accent
            opacity: Theme.opacityJP
            font.family: Theme.fontJP
            font.pixelSize: Theme.szMicro
        }
    }

    // HERO: the one number (or name) a mode is about.
    component Hero: Text {
        color: Theme.text
        font.family: Theme.fontMono
        font.pixelSize: Theme.szValue
        font.weight: Font.DemiBold
        anchors.verticalCenter: parent.verticalCenter
    }

    // Context after the hero: small, dim, mono.
    component Micro: Text {
        color: Theme.dim
        font.family: Theme.fontMono
        font.pixelSize: Theme.szMicro
        anchors.verticalCenter: parent.verticalCenter
    }

    // Instrument: a cell meter, same idiom as the lock screen and focus tape.
    component Cells: Row {
        id: cm
        property int   n: 20
        property real  frac: 0
        property color tint: Theme.accent
        readonly property int lit: Math.round(Math.max(0, Math.min(1, cm.frac)) * cm.n)
        spacing: 2
        anchors.verticalCenter: parent.verticalCenter
        // Modern Cyber: one rounded line as long as the cells were, lit to
        // the value, glowing.
        Item {
            visible: Theme.modern
            anchors.verticalCenter: parent.verticalCenter
            width: cm.n * 5 - 2
            height: 10
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width; height: 3; radius: 1.5
                color: Theme.line2
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width * Math.max(0, Math.min(1, cm.frac)); height: 3; radius: 1.5
                color: cm.tint
                Glow { on: parent.width > 0; radius: 1.5; color: cm.tint; spread: 10; grow: 1; strength: 0.9 }
            }
        }
        Repeater {
            model: Theme.modern ? 0 : cm.n
            Rectangle {
                required property int index
                width: 3; height: 10; radius: 0
                color: index < cm.lit ? cm.tint : Theme.socket
                border.width: index < cm.lit ? 0 : 1
                border.color: Theme.edge
            }
        }
    }

    // ---- The spectrum glyph (see Glyph.qml) --------------------------------
    // Cells are row-major from the top-left. Plain functions, no state.
    function gCols(a: int, b: int, d: int): var {  // three column heights, 0-3
        const h = [a, b, d];
        const c = [0, 0, 0, 0, 0, 0, 0, 0, 0];
        for (let col = 0; col < 3; col++)
            for (let r = 0; r < Math.min(3, h[col]); r++) c[(2 - r) * 3 + col] = 1;
        return c;
    }
    function lvl3(pct: real): int { return pct <= 0 ? 0 : Math.min(3, Math.ceil(pct / 100 * 3)); }

    // Playing: cava's six bands folded into three columns, never below one
    // cell so the glyph reads as "playing" through a quiet passage.
    readonly property var gSpectrum: {
        const l = root.cavaLevels;
        const col = (a, b) => Math.max(1, root.lvl3(Math.max(l[a] || 0, l[b] || 0)));
        return root.gCols(col(0, 1), col(2, 3), col(4, 5));
    }

    // Workspaces 1-10 as a tape: here is tall and accent, held (has windows)
    // is mid and dim, empty is a dot. The number changing in place is the
    // feedback for a switch. Used by the strip and by Cortex's header.
    component WsSeg: Row {
        spacing: 8
        anchors.verticalCenter: parent.verticalCenter

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: ("0" + root.focusedWsId).slice(-2)
            color: Theme.accent
            font.family: Theme.fontMono
            font.pixelSize: Theme.szValue
            font.weight: Font.DemiBold
        }

        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3
            Repeater {
                model: 10
                Rectangle {
                    required property int index
                    readonly property bool here: index + 1 === root.focusedWsId
                    readonly property bool held: root.occupiedWs.indexOf(index + 1) >= 0
                    anchors.bottom: parent.bottom
                    width: Theme.modern ? 4 : 3
                    height: here ? 12 : (held ? 8 : (Theme.modern ? 4 : 3))
                    radius: Theme.modern ? 2 : 0
                    color: here ? Theme.accent : (held ? Theme.dim : Theme.line)
                    Glow { on: parent.here; radius: 2; spread: 10; grow: 1; strength: 0.9 }
                    Behavior on height { NumberAnimation { duration: Theme.easeFastMs; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: Theme.easeFastMs } }
                }
            }
        }
    }

    // ---- Desktop Surface -------------------------------------------------
    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: win
            required property var modelData
            screen: modelData

            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            exclusiveZone: 0
            // A waiting approval goes to Overlay: Top still draws under a
            // fullscreen window, and the request would sit there unseen.
            // A notification likewise: it is meant to cover a window.
            WlrLayershell.layer: (win.approving || win.notifOn) ? WlrLayer.Overlay
                               : (win.raised ? WlrLayer.Top : WlrLayer.Bottom)
            // Input only where the island is. Everything else on this
            // full-screen surface stays click-through to the desktop.
            mask: Region { item: hoverZone }

            // Window Area Perimeter Hairline
            Rectangle {
                id: hair
                x: root.inset
                y: root.bandTop - root.gap - 1
                width: win.width - root.inset * 2
                height: win.height - y - (root.bandBottom - root.gap - 1)
                visible: !Theme.modern   // Modern Cyber: space defines the area, not a rule
                color: "transparent"
                border.width: 1
                border.color: Theme.line2
            }

            // =================================================================
            // ---- THE ISLAND -------------------------------------------------
            // =================================================================
            // A tab hanging from the top edge of the screen, chamfered at the
            // bottom corners.
            // The left segment is the workspace, in every mode; the rest is
            // whichever mode is answering. Only the outline takes colour, and
            // only for warn and alert.
            readonly property bool isDiskWarn: Sys.disk >= 80
            readonly property bool isDiskCrit: Sys.disk >= 90
            readonly property bool isAlert: isDiskCrit || (Sys.temp >= 85) || (root.busyErrs > 0)
                                            || root.notifs.some(n => n.crit)
            readonly property bool isWarn: isDiskWarn || (Sys.cpu >= 75) || (Sys.temp >= 75) || root.mouseLow || approve.count > 0 || focusSess.closing

            readonly property string activeMode: {
                if (approve.count > 0) return "approve";
                if (osdTimer.running) return "osd";
                if (root.notifs.length > 0) return "notif";
                if (trackTimer.running) return "track";
                if (root.cortexActive) return "cortex";
                if (root.busyTool !== "") return "agent";
                if (focusSess.on) return "focus";
                if (root.isHighCompute) return "compute";
                return "resting";
            }

            // ---- Hover expansion ------------------------------------------
            // With media playing or an agent running, hovering the island opens
            // it downward and a little wider into a card (MediaCard, AgentCard, CortexCard),
            // like a phone's dynamic island. With neither, hover does nothing.
            readonly property bool mediaOn: root.isPlaying
            // The strip itself is about the music (resting or the track banner):
            // the cover takes the workspace slot and the tint takes the outline.
            readonly property bool mediaStrip: root.isPlaying
                && (activeMode === "resting" || activeMode === "track")
            readonly property bool agentOn: agents.live.length > 0
            readonly property bool cortexOn: root.cortexActive
            // An approval outranks Cortex: its strip and card stand aside while one waits.
            readonly property bool approving: activeMode === "approve"
            readonly property bool cortexView: cortexOn && !approving
            // Hovering a pending request opens its preview (ApproveCard) -- if the
            // hook sent one beyond the subject the strip already shows.
            readonly property bool previewOn: approving && approve.top !== null && approve.top.detail !== ""
            readonly property bool isAgentOrCortex: cortexOn || agentOn || activeMode === "cortex" || activeMode === "agent"
            // A notification opens the island by itself, showing only its own
            // card; hover or pin it and the media and agent cards join it.
            readonly property bool notifOn: root.notifs.length > 0
            readonly property bool notifPeek: notifOn && !approving && !(hoverZone.containsMouse || root.pinExpand)
            readonly property bool showMedia: mediaOn && !approving && !notifPeek
            readonly property bool showAgent: agentOn && !approving && !notifPeek
            // The approval card is a decision: nothing but its own preview may
            // grow around it.
            readonly property bool expandable: approving ? previewOn : (mediaOn || agentOn || cortexOn || notifOn)
            readonly property bool wantExpand: ((hoverZone.containsMouse || root.pinExpand) && expandable)
                                            || (cortexView && root.cortexAutoExpand)
                                            || (notifOn && !approving)
            property bool expanded: false

            // Slower out than in. Brushing the top edge on the way to something
            // else must not open it, and a pointer that grazes the edge while you
            // read must not snap it shut. The interval is set in the handler, not
            // bound, so it is decided before the timer restarts.
            onWantExpandChanged: {
                expandTimer.interval = wantExpand ? 140 : 260;
                expandTimer.restart();
            }
            Timer { id: expandTimer; onTriggered: win.expanded = win.wantExpand }

            // Taller than the band it hangs from, the island has to draw over
            // windows, and the Bottom layer sits under them. Up to Top while it is
            // open and while it shrinks, back down once it has settled.
            property bool raised: false
            onExpandedChanged: {
                root.openIslands += expanded ? 1 : -1;
                if (expanded) { lowerTimer.stop(); raised = true; }
                else lowerTimer.restart();
            }
            Timer { id: lowerTimer; interval: Theme.morphMs + 150; onTriggered: win.raised = false }

            Item {
                id: island
                anchors.horizontalCenter: parent.horizontalCenter
                // y -1 pushes the top stroke off-screen, so the tab reads as part
                // of the bezel rather than a box floating in the band. Modern
                // Cyber's capsule floats instead: 6 + the 36px strip fits the band.
                y: Theme.modern ? 6 : -1
                // The strip: the island as it was before it could expand. One
                // height for every mode, so a mode change moves width only; the
                // band's hairline sits at 38, the most the strip could take.
                readonly property int compactH: 36
                // Open, it hangs the card below the strip (2 above it, 10 under it,
                // and the chamfer needs at least 8) and widens to hold it.
                readonly property int cardW: win.approving ? 620 : (win.cortexView ? 520 : 440)
                readonly property real extra: win.expanded ? cards.want + 12 : 0
                readonly property int cut: 8
                readonly property int pad: 12
                readonly property real wantH: island.compactH + island.extra
                readonly property real wantW: Math.max(activeContentRow.implicitWidth + 2 * (island.pad + island.cut),
                                                       (win.expanded || win.cortexView) ? island.cardW : 0)

                readonly property color stroke: win.isAlert ? Theme.alert
                                              : (win.isWarn ? Theme.warn
                                              : (win.mediaStrip && root.trackTint !== ""
                                                 ? Qt.rgba(root.mediaTint.r, root.mediaTint.g, root.mediaTint.b, 0.6)
                                                 : Theme.line))

                // The island is the one object on the desktop allowed to bounce,
                // and only as it grows (see Morph).
                Component.onCompleted: { width = wantW; height = wantH; }
                onWantWChanged: wMorph.go(wantW)
                onWantHChanged: hMorph.go(wantH)
                Morph { id: wMorph; target: island; property: "width"; easing.overshoot: 1.15 }
                Morph { id: hMorph; target: island; property: "height"; easing.overshoot: 1.12 }

                // Modern Cyber's capsule: the slab, half its height round until it
                // opens (then the deck's 20); state glows on its edge.
                Rectangle {
                    id: capsule
                    visible: Theme.modern
                    anchors.fill: parent
                    radius: Math.min(height / 2, Theme.radius)
                    color: win.raised ? Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 1.0) : Theme.slab
                    Behavior on color { ColorAnimation { duration: Theme.easeMs } }
                    Glow {
                        edge: true; radius: capsule.radius; spread: 14
                        color: island.stroke
                        on: win.isAlert || win.isWarn || (win.mediaStrip && root.trackTint !== "")
                    }
                }

                ChamferBox {
                    anchors.fill: parent
                    plain: Theme.modern
                    cut: island.cut
                    cutTopLeft: false
                    cutTopRight: false
                    cutBottomLeft: true
                    cutBottomRight: true
                    strokeColor: island.stroke
                    // Dark in every state: a warn/alert wash over a warm wallpaper
                    // turned the dim labels to mush. Colour lives on the outline,
                    // the glyph and the hero instead. Raised, the island is over
                    // windows, and a translucent fill shows their text through the
                    // card, so it goes solid.
                    fillColor: win.raised ? Qt.tint(Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 1.0), Theme.cardDark)
                                          : Theme.cardDark
                    Behavior on strokeColor { ColorAnimation { duration: Theme.easeMs } }
                    Behavior on fillColor { ColorAnimation { duration: Theme.easeMs } }
                }

                Item {
                    id: cortexHeader
                    z: 2
                    visible: win.cortexView
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: root.pad + island.cut
                    anchors.rightMargin: root.pad + island.cut
                    height: head.height
                    y: (head.height - height) / 2 + 1

                    // The strip grammar, left-aligned because the × sits right:
                    // WS | LABEL HERO=status [mic level, while listening]
                    Row {
                        id: cortexRow
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 9

                        WsSeg {}
                        Divider {}

                        ModeLabel {
                            en: root.cortexVoiceActive ? "VOICE" : "CORTEX"
                            jp: root.cortexVoiceActive ? "音声" : "皮質"
                            live: win.cortexView
                        }

                        Hero {
                            text: root.cortexStatus === "TOOL" ? "RUNNING TOOL" : root.cortexStatus
                            color: root.cortexStatus === "TOOL" ? Theme.warn
                                 : (root.cortexStatus === "ERROR" ? Theme.alert
                                 : (root.cortexStatus === "DONE" || root.cortexStatus === "IDLE" ? Theme.dim : Theme.accent))
                        }

                        // The mic level while it listens: real, so it draws only when
                        // the level changes. Thinking and speaking used to play
                        // made-up waves here; the hero already says which it is.
                        Row {
                            id: voiceHeaderIndicator
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2
                            visible: root.cortexVoiceActive && root.cortexStatus === "LISTENING"
                            readonly property var levelProfile: [0.55, 0.8, 1, 0.8, 0.55]
                            Repeater {
                                model: 5
                                Rectangle {
                                    required property int index
                                    width: 2.5
                                    height: 3 + Math.round(root.cortexVoiceLevel * 11 * voiceHeaderIndicator.levelProfile[index])
                                    anchors.verticalCenter: parent.verticalCenter
                                    color: Theme.accent
                                }
                            }
                        }
                    }

                    Rectangle {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: 18
                        height: 18
                        radius: Theme.modern ? 9 : 0
                        color: Theme.modern ? (dismissMouse.containsMouse ? Theme.raisedHi : Theme.raised)
                             : dismissMouse.containsMouse ? Theme.cardHover : "transparent"
                        border.width: Theme.modern ? 0 : 1
                        border.color: dismissMouse.containsMouse ? Theme.accentEdge : Theme.edge

                        Text {
                            anchors.centerIn: parent
                            text: "×"
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.szBody
                            font.weight: Font.Bold
                            color: dismissMouse.containsMouse ? Theme.accent : Theme.dim
                        }

                        MouseArea {
                            id: dismissMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.dismissCortex()
                        }
                    }
                }

                Row {
                    id: activeContentRow
                    z: 1
                    visible: !win.cortexView
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.verticalCenter: head.verticalCenter
                    spacing: 8

                    // ---------------------------------------------------------
                    // 0. WORKSPACE SEGMENT (every mode, all day)
                    // ---------------------------------------------------------
                    // On screen all day, so nothing in it may loop -- see
                    // frame/selftest.sh. The ticks ease on a switch and stop.
                    // While the strip is about the music the cover takes this
                    // slot instead; in every other mode, music or not, it stays.
                    WsSeg { id: wsSeg; visible: !win.mediaStrip }

                    MiniArt {
                        visible: win.mediaStrip
                        size: 26
                        source: root.trackArt !== "" ? "file://" + root.trackArt : root.trackArtUrl
                        border.color: Qt.rgba(root.mediaTint.r, root.mediaTint.g, root.mediaTint.b, 0.6)
                    }

                    Divider {}

                    Item {
                        id: contentSlot
                        anchors.verticalCenter: parent.verticalCenter
                        implicitWidth: currentContentItem ? currentContentItem.implicitWidth : 0
                        implicitHeight: currentContentItem ? currentContentItem.implicitHeight : 22
                        width: implicitWidth
                        height: implicitHeight

                        readonly property Item currentContentItem: {
                            if (win.activeMode === "approve") return approveContent;
                            if (win.activeMode === "osd") return osdContent;
                            if (win.activeMode === "notif") return notifContent;
                            if (win.activeMode === "track") return trackContent;
                            if (win.activeMode === "cortex") return null;  // cortexHeader has the strip
                            if (win.activeMode === "agent") return agentContent;
                            if (win.activeMode === "focus") return focusContent;
                            if (win.activeMode === "compute") return computeContent;
                            return restingContent;
                        }

                        // Every mode below is one Row in the strip grammar:
                        // GLYPH, LABEL (decrypts on entry), HERO, then instrument
                        // and context. They crossfade; only the island bounces.

                        // ---------------------------------------------------------
                        // 1. OSD MODE (Volume / Brightness Morph)
                        // ---------------------------------------------------------
                        Row {
                            id: osdContent
                            anchors.centerIn: parent
                            spacing: 9
                            opacity: (contentSlot.currentContentItem === this) ? 1.0 : 0.0
                            visible: opacity > 0.01
                            Behavior on opacity { NumberAnimation { duration: Theme.easeMs; easing.type: Easing.OutCubic } }

                            readonly property bool silent: root.osdKind === "volume" && root.muted

                            ModeLabel {
                                en: root.osdLabel
                                jp: ({ volume: "音量", brightness: "輝度", sink: "出力", clip: "記録" })[root.osdKind] || ""
                                tint: osdContent.silent ? Theme.alert : Theme.dim
                                live: contentSlot.currentContentItem === osdContent
                            }

                            Hero {
                                text: root.osdReadout
                                color: osdContent.silent ? Theme.alert : Theme.text
                                width: Math.min(implicitWidth, 300)
                                elide: Text.ElideRight
                            }

                            Cells {
                                visible: root.osdKind !== "sink" && root.osdKind !== "clip"
                                frac: root.osdMeter
                                tint: osdContent.silent ? Theme.dim : Theme.accent
                            }
                        }

                        // ---------------------------------------------------------
                        // 1b. NOTIFICATION (the newest of notify's live popups)
                        // ---------------------------------------------------------
                        // The island opens on it by itself; NotifCard below carries
                        // the summary and body, so the strip says only who and how many.
                        Row {
                            id: notifContent
                            anchors.centerIn: parent
                            spacing: 9
                            opacity: (contentSlot.currentContentItem === this) ? 1.0 : 0.0
                            visible: opacity > 0.01
                            Behavior on opacity { NumberAnimation { duration: Theme.easeMs; easing.type: Easing.OutCubic } }

                            readonly property var newest: root.notifs.length > 0 ? root.notifs[0] : null
                            readonly property bool crit: newest !== null && newest.crit

                            ModeLabel {
                                en: "NOTIFY"; jp: "通知"
                                tint: notifContent.crit ? Theme.alert : Theme.dim
                                live: contentSlot.currentContentItem === notifContent
                            }

                            Hero {
                                text: notifContent.newest ? (notifContent.newest.app || "NOTICE").toUpperCase() : ""
                                color: notifContent.crit ? Theme.alert : Theme.accent
                                width: Math.min(implicitWidth, 220)
                                elide: Text.ElideRight
                            }

                            Micro {
                                visible: root.notifs.length > 1
                                text: "+" + (root.notifs.length - 1)
                                color: Theme.accent
                                font.weight: Font.Bold
                            }
                        }

                        // ---------------------------------------------------------
                        // 2. APPROVAL CARD (a Claude Code permission request)
                        // ---------------------------------------------------------
                        // The head of Approve.qml's queue. It exists only while a request
                        // waits, so nothing in it loops; the outline going amber is the
                        // attention. Answered by SUPER+CTRL+Y / N and never by a click:
                        // see Approve.qml for why it must not take focus.
                        Row {
                            id: approveContent
                            anchors.centerIn: parent
                            spacing: 9
                            opacity: (contentSlot.currentContentItem === this) ? 1.0 : 0.0
                            visible: opacity > 0.01
                            Behavior on opacity { NumberAnimation { duration: Theme.easeMs; easing.type: Easing.OutCubic } }

                            ModeLabel {
                                en: "APPROVE"; jp: "承認"
                                live: contentSlot.currentContentItem === approveContent
                            }

                            Hero {
                                text: approve.top ? approve.top.tool.toUpperCase() : ""
                                color: Theme.warn
                            }

                            // The subject, middle-elided so both ends stay readable. The hook
                            // never sends one longer than ~100 characters, so on this screen
                            // the elision is a safety margin, not the normal case.
                            Micro {
                                text: approve.top ? approve.top.arg : ""
                                color: Theme.text
                                width: Math.min(implicitWidth, 520)
                                elide: Text.ElideMiddle
                            }

                            // Which terminal is asking (noname:claude), and how many wait behind it.
                            Micro {
                                visible: text !== ""
                                text: approve.top ? approve.top.term : ""
                            }

                            Micro {
                                visible: approve.count > 1
                                text: "+" + (approve.count - 1)
                                color: Theme.warn
                                font.weight: Font.Bold
                            }

                            Divider {}

                            Micro { text: "SUPER+CTRL" }
                            Micro { text: "Y ALLOW"; color: Theme.text; font.weight: Font.Bold }
                            Micro { text: "N DENY"; color: Theme.text; font.weight: Font.Bold }
                        }

                        // ---------------------------------------------------------
                        // 3. NOW PLAYING TRACK MORPH (Song change banner)
                        // ---------------------------------------------------------
                        Row {
                            id: trackContent
                            anchors.centerIn: parent
                            spacing: 9
                            opacity: (contentSlot.currentContentItem === this) ? 1.0 : 0.0
                            visible: opacity > 0.01
                            Behavior on opacity { NumberAnimation { duration: Theme.easeMs; easing.type: Easing.OutCubic } }

                            Glyph { cells: root.gSpectrum; tint: root.mediaTint }

                            ModeLabel {
                                en: win.expanded ? "MEDIA" : "NEW TRACK"
                                jp: win.expanded ? "再生" : "新曲"
                                live: contentSlot.currentContentItem === trackContent
                            }

                            Text {
                                visible: !win.expanded
                                text: root.trackTitle
                                width: Math.min(implicitWidth, 320)
                                elide: Text.ElideRight
                                font.family: Theme.fontDisplay
                                font.pixelSize: Theme.szValue
                                font.weight: Font.DemiBold
                                color: Theme.text
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }

                        // ---------------------------------------------------------
                        // 4. AGENT MODE (the tool in flight, and every session's lane)
                        // ---------------------------------------------------------
                        Row {
                            id: agentContent
                            anchors.centerIn: parent
                            spacing: 9
                            opacity: (contentSlot.currentContentItem === this) ? 1.0 : 0.0
                            visible: opacity > 0.01
                            Behavior on opacity { NumberAnimation { duration: Theme.easeMs; easing.type: Easing.OutCubic } }

                            readonly property var lead: agents.live.length > 0 ? agents.live[0] : null

                            ModeLabel {
                                en: agents.live.length > 1 ? "AGENTS " + agents.live.length : "AGENT"; jp: "代理"
                                tint: root.busyErrs > 0 ? Theme.alert : Theme.dim
                                live: contentSlot.currentContentItem === agentContent
                            }

                            Hero {
                                text: root.busyTool.toUpperCase()
                                color: root.busyErrs > 0 ? Theme.alert : Theme.accent
                            }

                            // Every live session as a lane: who is working, who
                            // failed, who waits on you. Steps only while shown.
                            AgentLanes {
                                sessions: agents.live
                                active: agentContent.visible
                            }

                            // Which project, and how far in. From the session reducer,
                            // so it changes only when an event lands -- nothing ticks.
                            Micro {
                                visible: agentContent.lead !== null
                                text: agentContent.lead
                                      ? (agentContent.lead.proj || agentContent.lead.cli) + " · " + agentContent.lead.calls + " CALLS"
                                      : ""
                            }
                        }

                        // ---------------------------------------------------------
                        // 4b. FOCUS MODE (Focus.qml countdown)
                        // ---------------------------------------------------------
                        // Can hold the island for hours, so it is as still as resting:
                        // the minutes, the ring and the tape change once a minute,
                        // nothing loops.
                        Row {
                            id: focusContent
                            anchors.centerIn: parent
                            spacing: 9
                            opacity: (contentSlot.currentContentItem === this) ? 1.0 : 0.0
                            visible: opacity > 0.01
                            Behavior on opacity { NumberAnimation { duration: Theme.easeMs; easing.type: Easing.OutCubic } }

                            readonly property color tint: focusSess.closing ? Theme.warn : Theme.accent
                            readonly property real frac: focusSess.left / Math.max(1, focusSess.total)

                            ModeLabel {
                                en: "FOCUS"; jp: "集中"
                                live: contentSlot.currentContentItem === focusContent
                            }

                            Hero {
                                text: focusSess.left + "m"
                                color: focusContent.tint
                            }

                            Cells { n: 10; frac: focusContent.frac; tint: focusContent.tint }

                            Divider {}

                            Micro { text: Prefs.time(clock.date) }
                        }

                        // ---------------------------------------------------------
                        // 5. COMPUTE MODE (High CPU/GPU/Thermal Avionics)
                        // ---------------------------------------------------------
                        Row {
                            id: computeContent
                            anchors.centerIn: parent
                            spacing: 9
                            opacity: (contentSlot.currentContentItem === this) ? 1.0 : 0.0
                            visible: opacity > 0.01
                            Behavior on opacity { NumberAnimation { duration: Theme.easeMs; easing.type: Easing.OutCubic } }

                            readonly property color tint: (Sys.cpu >= 90 || Sys.temp >= 85) ? Theme.alert
                                : ((Sys.cpu >= 75 || Sys.gpu >= 75 || Sys.temp >= 75) ? Theme.warn : Theme.accent)

                            ModeLabel {
                                en: "CPU"; jp: "演算"
                                live: contentSlot.currentContentItem === computeContent
                            }

                            Hero {
                                text: Sys.cpu < 0 ? "--" : Sys.cpu + "%"
                                color: Sys.cpu >= 75 ? Theme.level(Sys.cpu) : Theme.text
                            }

                            Micro {
                                text: "GPU " + (Sys.gpu < 0 ? "--" : Sys.gpu + "%")
                                color: Sys.gpu >= 75 ? Theme.level(Sys.gpu) : Theme.dim
                            }

                            Micro {
                                text: "TEMP " + (Sys.temp < 0 ? "--" : Sys.temp + "°")
                                color: Sys.temp >= 85 ? Theme.alert : (Sys.temp >= 75 ? Theme.warn : Theme.dim)
                            }
                        }

                        // ---------------------------------------------------------
                        // 6. RESTING STATE (Clock, or the spectrum while playing)
                        // ---------------------------------------------------------
                        Item {
                            id: restingContent
                            anchors.centerIn: parent
                            implicitWidth: root.isPlaying ? mediaCapsule.implicitWidth : idleCapsule.implicitWidth
                            implicitHeight: root.isPlaying ? mediaCapsule.implicitHeight : idleCapsule.implicitHeight
                            width: implicitWidth
                            height: implicitHeight
                            opacity: (contentSlot.currentContentItem === this) ? 1.0 : 0.0
                            visible: opacity > 0.01
                            Behavior on opacity { NumberAnimation { duration: Theme.easeMs; easing.type: Easing.OutCubic } }

                            // 1. Playing: the glyph is the spectrum (live, by choice:
                            // see the cava Process), then title and artist.
                            Row {
                                id: mediaCapsule
                                visible: root.isPlaying
                                anchors.centerIn: parent
                                spacing: 9

                                Glyph { cells: root.gSpectrum; tint: root.mediaTint }

                                // With synced lyrics the current line replaces title
                                // and artist (they come back between lines). The box
                                // holds one width for the whole song -- its widest
                                // line or the title, lyrics capped at 520 -- measured
                                // once when the lyrics land, so the strip does not
                                // resize on every line.
                                Item {
                                    id: trackBox
                                    visible: !win.expanded
                                    readonly property bool singing: root.lyricLine !== ""
                                    property real lyricW: 0
                                    width: root.hasLyrics ? Math.max(lyricW, titleRow.implicitWidth) : titleRow.implicitWidth
                                    height: titleRow.implicitHeight
                                    anchors.verticalCenter: parent.verticalCenter

                                    function measure(): void {
                                        let w = 0;
                                        for (const l of root.lyrics) {
                                            lyricMetrics.text = l[1];
                                            w = Math.max(w, lyricMetrics.advanceWidth);
                                        }
                                        lyricW = Math.min(Math.ceil(w), 520);
                                    }
                                    Component.onCompleted: measure()
                                    Connections { target: root; function onLyricsChanged() { trackBox.measure(); } }
                                    TextMetrics { id: lyricMetrics; font: lyricText.font }

                                    Row {
                                        id: titleRow
                                        visible: !trackBox.singing
                                        spacing: 9
                                        anchors.centerIn: parent

                                        Text {
                                            text: root.trackTitle !== "" ? root.trackTitle : "Audio"
                                            color: Theme.text
                                            font.family: Theme.fontDisplay
                                            font.pixelSize: Theme.szValue
                                            font.weight: Font.DemiBold
                                            elide: Text.ElideRight
                                            width: Math.min(implicitWidth, 280)
                                            anchors.verticalCenter: parent.verticalCenter
                                        }

                                        Micro {
                                            visible: root.trackArtist !== ""
                                            text: root.trackArtist
                                            elide: Text.ElideRight
                                            width: Math.min(implicitWidth, 180)
                                        }
                                    }

                                    Text {
                                        id: lyricText
                                        visible: trackBox.singing
                                        width: trackBox.width
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: root.lyricLine
                                        color: root.mediaTint
                                        font.family: Theme.fontDisplay
                                        font.pixelSize: Theme.szValue
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                        horizontalAlignment: Text.AlignHCenter
                                        // Each new line rises in once; a transient, not a loop.
                                        onTextChanged: lyricIn.restart()
                                        NumberAnimation on opacity {
                                            id: lyricIn
                                            from: 0.25; to: 1.0
                                            duration: Theme.easeMs; easing.type: Easing.OutCubic
                                        }
                                    }
                                }

                                // Open, the card below carries title and artist.
                                ModeLabel {
                                    visible: win.expanded
                                    en: "MEDIA"; jp: "再生"
                                    live: win.expanded
                                }
                            }

                            // 2. Idle: the clock is the hero.
                            Row {
                                id: idleCapsule
                                visible: !root.isPlaying
                                anchors.centerIn: parent
                                spacing: 9

                                Hero {
                                    id: clockText
                                    text: Prefs.time(clock.date)
                                }

                                Micro { text: Qt.formatDateTime(clock.date, "ddd dd").toUpperCase() }
                            }
                        }
                    }

                    // ---------------------------------------------------------
                    // 7. THRESHOLD SENTINELS (Disk Warning & Mouse Battery)
                    // ---------------------------------------------------------
                    // The RAIL: everything from here to the end of the row. It shows
                    // in every mode and nothing hides it. It used to step aside
                    // while music played, which hid a hot mic for a whole call.
                    // Disk Warning Chip: Surfaces automatically when storage >= 80%
                    Row {
                        id: diskChip
                        visible: win.isDiskWarn
                        spacing: 5
                        anchors.verticalCenter: parent.verticalCenter

                        Divider {}

                        Bead { color: win.isDiskCrit ? Theme.alert : Theme.warn }

                        Text {
                            text: "DISK " + (Sys.disk < 0 ? "--" : Sys.disk + "%")
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.szMicro
                            font.weight: Font.Bold
                            color: win.isDiskCrit ? Theme.alert : Theme.warn
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    // Peripheral Mouse Battery Alert
                    Row {
                        id: mouseChip
                        visible: root.mouseLow
                        spacing: 5
                        anchors.verticalCenter: parent.verticalCenter

                        Divider {}

                        Bead { color: root.mouseBat === "Critical" ? Theme.alert : Theme.warn }

                        Text {
                            text: "MOUSE " + root.mouseBat.toUpperCase()
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.szMicro
                            font.weight: Font.Bold
                            color: root.mouseBat === "Critical" ? Theme.alert : Theme.warn
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    // ---------------------------------------------------------
                    // 7b. CAPTURE SENTINELS (mic, screen share, replay recorder)
                    // ---------------------------------------------------------
                    // Who is listening, watching or recording, in every mode. A static
                    // square and plain text, never a Pip: a hot mic lasts a whole call,
                    // and one looping fade would hold the desktop at full composite rate
                    // for all of it (frame/selftest.sh fails if this section animates).
                    Row {
                        id: capChip
                        visible: cap.mic || cap.cast || cap.rec
                        spacing: 5
                        anchors.verticalCenter: parent.verticalCenter

                        Divider {}

                        Bead { color: Theme.warn }

                        Text {
                            text: [cap.mic ? "MIC" : "", cap.cast ? "CAST" : "", cap.rec ? "REC" : ""]
                                      .filter(t => t !== "").join(" ")
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.szMicro
                            font.weight: Font.Bold
                            color: Theme.warn
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    // Build Sentinel (compilation & test sentinel)
                    BuildSentinel {
                        id: buildSentinel
                        visible: active
                    }
                }

                // The strip's own height, on the island's own spring. The compact row
                // centres in it, so the strip settles exactly as it did when the island
                // could not grow: only what hangs below it is new.
                Item {
                    id: head
                    height: island.compactH
                }

                // ---------------------------------------------------------
                // 7c. EXPANDED CARDS (media, agents): hover, or `ipc call expand toggle`
                // ---------------------------------------------------------
                // Laid out at their final size and revealed by the island's own growth
                // (clip) rather than reflowing while it morphs. Above the hover zone so
                // their buttons get clicks; the card itself takes no mouse, so anywhere
                // else falls through to the zone below. Nothing here runs while the
                // island is closed, and nothing in it loops.
                Item {
                    id: cards
                    z: 2
                    x: root.pad + island.cut
                    y: head.height + 2
                    width: island.width - 2 * (root.pad + island.cut)
                    height: Math.max(0, island.height - head.height - 2 - 10)
                    clip: true
                    opacity: win.expanded ? 1.0 : 0.0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: Theme.easeMs; easing.type: Easing.OutCubic } }

                    // How tall the open island needs the card to be.
                    readonly property real want: cardCol.implicitHeight

                    Column {
                        id: cardCol
                        width: island.cardW - 2 * (root.pad + island.cut)
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 10

                        ApproveCard {
                            visible: win.approving
                            width: parent.width
                            request: approve.top
                        }

                        NotifCard {
                            visible: win.notifOn && !win.approving
                            width: parent.width
                            items: root.notifs
                            onDismiss: id => root.notifyCall("dismiss", id, "")
                            onInvoke: (id, action) => root.notifyCall("invoke", id, action)
                        }

                        Rectangle {
                            visible: !Theme.modern && (win.notifOn && !win.approving && (win.cortexView || win.showMedia || win.showAgent))
                            width: parent.width
                            height: 1
                            color: Theme.line2
                        }

                        CortexCard {
                            visible: win.cortexView
                            width: parent.width
                            prompt: root.cortexPrompt
                            response: root.cortexResponse
                            tool: root.cortexTool
                            toolResult: root.cortexToolResult
                            status: root.cortexStatus
                            active: win.expanded && win.cortexView
                            onDismiss: root.dismissCortex()
                        }

                        Rectangle {
                            visible: !Theme.modern && (win.cortexView && (win.showMedia || win.showAgent))
                            width: parent.width
                            height: 1
                            color: Theme.line2
                        }

                        MediaCard {
                            visible: win.showMedia
                            width: parent.width
                            player: root.player
                            active: win.expanded && win.showMedia
                            tint: root.mediaTint
                            lyrics: root.lyrics
                            lyricIndex: root.lyricIndex
                        }

                        Rectangle {
                            visible: !Theme.modern && (win.showMedia && win.showAgent)
                            width: parent.width
                            height: 1
                            color: Theme.line2
                        }

                        AgentCard {
                            visible: win.showAgent
                            width: parent.width
                            sessions: agents.live
                            active: win.expanded && win.showAgent
                        }
                    }
                }

            }

            // =================================================================
            // ---- THE SATELLITE SUB-PILL (media beside another mode) -----------
            // =================================================================
            // Music is the one thing that runs alongside a mode, so while
            // another mode holds the strip it detaches here as its spectrum
            // glyph. Capture and build used to live here too, and only here
            // while playing; they are on the rail now, in every mode.
            Item {
                id: satellitePill
                z: island.z
                y: island.y
                anchors.left: island.right
                anchors.leftMargin: satelliteActive ? 8 : 0

                readonly property bool satelliteActive: root.isPlaying
                    && win.activeMode !== "resting" && win.activeMode !== "track"

                readonly property real wantW: satelliteActive ? satRow.implicitWidth + 24 : 0
                height: island.compactH
                opacity: satelliteActive ? 1.0 : 0.0
                scale: satelliteActive ? 1.0 : 0.8
                clip: true

                readonly property int cut: 8
                readonly property color stroke: root.muted ? Theme.warn
                    : (root.trackTint !== "" ? Qt.rgba(root.mediaTint.r, root.mediaTint.g, root.mediaTint.b, 0.6) : Theme.line)

                // Shrinking to 0 with an overshoot went briefly negative.
                Component.onCompleted: width = wantW
                onWantWChanged: satMorph.go(wantW)
                Morph { id: satMorph; target: satellitePill; property: "width"; easing.overshoot: 1.15 }
                Behavior on opacity {
                    NumberAnimation { duration: Theme.easeMs; easing.type: Easing.OutCubic }
                }
                Behavior on scale {
                    NumberAnimation { duration: Theme.easeMs; easing.type: Easing.OutBack; easing.overshoot: 1.1 }
                }
                Behavior on anchors.leftMargin {
                    NumberAnimation { duration: Theme.morphMs; easing.type: Easing.OutBack; easing.overshoot: 1.1 }
                }

                Rectangle {
                    id: satCapsule
                    visible: Theme.modern
                    anchors.fill: parent
                    radius: height / 2
                    color: win.raised ? Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 1.0) : Theme.slab
                    Glow { edge: true; radius: satCapsule.radius; color: satellitePill.stroke; spread: 10
                           on: root.muted || root.trackTint !== "" }
                }
                ChamferBox {
                    anchors.fill: parent
                    plain: Theme.modern
                    cut: satellitePill.cut
                    cutTopLeft: false
                    cutTopRight: false
                    cutBottomLeft: true
                    cutBottomRight: true
                    strokeColor: satellitePill.stroke
                    fillColor: win.raised ? Qt.tint(Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 1.0), Theme.cardDark)
                                          : Theme.cardDark
                    Behavior on strokeColor { ColorAnimation { duration: Theme.easeMs } }
                }

                Row {
                    id: satRow
                    anchors.centerIn: parent
                    spacing: 7

                    MiniArt {
                        size: 22
                        source: root.trackArt !== "" ? "file://" + root.trackArt : root.trackArtUrl
                        border.color: Qt.rgba(root.mediaTint.r, root.mediaTint.g, root.mediaTint.b, 0.6)
                    }

                    Glyph {
                        cells: root.gSpectrum
                        tint: root.muted ? Theme.dim : root.mediaTint
                    }
                }
            }

            // ---------------------------------------------------------
            // 8. HOVER / WHEEL TARGET
            // ---------------------------------------------------------
            // Spans both the main Dynamic Island and the satellite sub-pill
            // with a 6px perimeter overhang to prevent edge jitter.
            MouseArea {
                id: hoverZone
                anchors.top: island.top
                anchors.bottom: island.bottom
                anchors.left: island.left
                anchors.right: satellitePill.satelliteActive ? satellitePill.right : island.right
                anchors.margins: -6
                hoverEnabled: true
                acceptedButtons: Qt.NoButton     // hover and wheel only; clicks reach the cards
                onWheel: wheel => {
                    if (wheel.angleDelta.y > 0) {
                        Quickshell.execDetached(["wpctl", "set-volume", "-l", "1.5", "@DEFAULT_AUDIO_SINK@", "3%+"]);
                    } else if (wheel.angleDelta.y < 0) {
                        Quickshell.execDetached(["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", "3%-"]);
                    }
                }
            }
    }
}
}
