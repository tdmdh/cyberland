// Shard Matrix Foundry (qs-shard): A clean visual studio for creating,
// importing, and exporting `dev.sh` memory shards for the cyberdeck Shard Matrix.
//
// Adheres strictly to the three contracts of the Shard Matrix:
//   1. $DEV_WS dynamic workspace blocks (W, W2, W3... span)
//   2. Window title prefixes ($KEY:<role>) for live detection & teardown
//   3. Lua-compatible Hyprland dispatching (hl.dsp.exec_cmd, hl.dsp.window.move)
import QtQuick
import QtQuick.Window
import QtQuick.Controls
import QtQuick.Dialogs
import Quickshell
import Quickshell.Io
import "./common"

Window {
    id: win
    width: 1220
    height: 820
    visible: true
    title: "Shard Foundry — " + (win.shardName !== "" ? win.shardName : "New Shard")
    color: "transparent"

    readonly property bool selftest: Qt.application.arguments.indexOf("--selftest") >= 0

    // ---- Shard Manifest Model ---------------------------------------------
    property string shardKey: "new-shard"
    property string shardName: "NEW SHARD"
    property string shardJp: "記憶素子"
    property string shardDesc: "development workspace shard"
    property string projectPath: Quickshell.env("HOME") + "/codebase"
    property int baseWs: 1
    property int spanCount: 3
    property string portsStr: ""
    property string composeFile: ""
    property bool dockerCheck: false

    // Workspaces array: list of { roleHint: string, items: [{ type: "term"|"app", role: string, cmd: string, placeClass: string }] }
    property var workspaces: []

    property var discoveredShards: []
    property int selectedShardIndex: -1
    property bool showPreview: false
    property string note: ""

    function say(text) { win.note = text; }

    // Initialize default template workspace structure
    function resetToNew() {
        win.shardKey = "new-shard";
        win.shardName = "NEW SHARD";
        win.shardJp = "記憶素子";
        win.shardDesc = "development workspace shard";
        win.projectPath = Quickshell.env("HOME") + "/codebase";
        win.baseWs = 1;
        win.spanCount = 3;
        win.portsStr = "3000";
        win.composeFile = "";
        win.dockerCheck = false;
        win.selectedShardIndex = -1;

        win.workspaces = [
            {
                roleHint: "Editor",
                items: [
                    { type: "term", role: "nvim", cmd: "cd $ROOT && nvim .", placeClass: "" }
                ]
            },
            {
                roleHint: "Runtime & Agents",
                items: [
                    { type: "term", role: "server", cmd: "cd $ROOT && bun dev", placeClass: "" },
                    { type: "term", role: "agent", cmd: "cd $ROOT && claude", placeClass: "" }
                ]
            },
            {
                roleHint: "Web Client",
                items: [
                    { type: "app", role: "", cmd: "google-chrome-stable --new-window http://localhost:3000", placeClass: "chrome" }
                ]
            }
        ];
        win.say("NEW SHARD TEMPLATE INITIALIZED");
    }

    Component.onCompleted: {
        win.resetToNew();
        probeProc.running = true;

        // Check if an input dev.sh was passed in arguments
        const args = Qt.application.arguments;
        for (let i = 1; i < args.length; i++) {
            const a = args[i];
            if (!a.startsWith("-") && (a.endsWith("dev.sh") || a.indexOf("/") >= 0)) {
                win.importFile(a);
                break;
            }
        }
    }

    // Sync spanCount with workspaces array length
    function setSpan(n) {
        const count = Math.max(1, Math.min(8, n));
        win.spanCount = count;
        let list = win.workspaces.slice();
        while (list.length < count) {
            list.push({ roleHint: "Workspace " + (list.length + 1), items: [] });
        }
        if (list.length > count) {
            list = list.slice(0, count);
        }
        win.workspaces = list;
    }

    // Workspace Item Manipulations
    function addTerm(wsIndex) {
        if (wsIndex < 0 || wsIndex >= win.workspaces.length) return;
        let list = win.workspaces.slice();
        let ws = Object.assign({}, list[wsIndex]);
        ws.items = ws.items ? ws.items.slice() : [];
        ws.items.push({ type: "term", role: "worker", cmd: "cd $ROOT", placeClass: "" });
        list[wsIndex] = ws;
        win.workspaces = list;
    }

    function addApp(wsIndex) {
        if (wsIndex < 0 || wsIndex >= win.workspaces.length) return;
        let list = win.workspaces.slice();
        let ws = Object.assign({}, list[wsIndex]);
        ws.items = ws.items ? ws.items.slice() : [];
        ws.items.push({ type: "app", role: "", cmd: "zen-browser --new-window http://localhost:3000", placeClass: "zen" });
        list[wsIndex] = ws;
        win.workspaces = list;
    }

    function removeItem(wsIndex, itemIndex) {
        if (wsIndex < 0 || wsIndex >= win.workspaces.length) return;
        let list = win.workspaces.slice();
        let ws = Object.assign({}, list[wsIndex]);
        ws.items = ws.items.slice();
        ws.items.splice(itemIndex, 1);
        list[wsIndex] = ws;
        win.workspaces = list;
    }

    function updateItem(wsIndex, itemIndex, field, value) {
        if (wsIndex < 0 || wsIndex >= win.workspaces.length) return;
        let list = win.workspaces.slice();
        let ws = Object.assign({}, list[wsIndex]);
        ws.items = ws.items.slice();
        let it = Object.assign({}, ws.items[itemIndex]);
        it[field] = value;
        ws.items[itemIndex] = it;
        list[wsIndex] = ws;
        win.workspaces = list;
    }

    function updateWsRole(wsIndex, text) {
        if (wsIndex < 0 || wsIndex >= win.workspaces.length) return;
        let list = win.workspaces.slice();
        let ws = Object.assign({}, list[wsIndex]);
        ws.roleHint = text;
        list[wsIndex] = ws;
        win.workspaces = list;
    }

    // ---- Script Generator (Export dev.sh) ----------------------------------
    function generateScript() {
        const k = win.shardKey.trim() || "shard";
        const n = win.shardName.trim() || k.toUpperCase();
        const j = win.shardJp.trim() || "";
        const d = win.shardDesc.trim() || "";
        const b = win.baseWs;
        const sp = win.spanCount;
        const pts = win.portsStr.trim();
        const cp = win.composeFile.trim();

        let s = "#!/bin/bash\n";
        s += "# name: " + n + "\n";
        if (j !== "") s += "# jp:   " + j + "\n";
        if (d !== "") s += "# desc: " + d + "\n";
        s += "# base: " + b + "\n";
        s += "# span: " + sp + "\n";
        if (pts !== "") s += "# ports: " + pts + "\n";
        if (cp !== "") s += "# compose: " + cp + "\n";
        s += "#\n";
        s += "# Session for this repo. Managed by qs-shard / DevView (SUPER+R)\n";
        s += "# Start / stop:  ./dev.sh up  /  ./dev.sh down\n";
        s += "set -u\n\n";
        s += 'ROOT="$(cd "$(dirname "$0")" && pwd)"\n';
        s += "KEY=" + k + "\n";
        s += "SPAN=" + sp + "\n\n";

        s += "W=${DEV_WS:-" + b + "}\n";
        for (let i = 1; i < sp; i++) {
            s += "W" + (i + 1) + "=$((W + " + i + "))\n";
        }
        s += "\n";
        s += 'dsp() { hyprctl dispatch "$1" >/dev/null; }\n\n';
        s += 'SUDO_SHIM="$HOME/.config/hypr/bin/sudo-shim/activate.zsh"\n';
        s += "term() {\n";
        s += '  dsp "hl.dsp.exec_cmd(\\"[workspace $1;silent] kitty --title $KEY:$2 zsh -ic \\\\\\"source $SUDO_SHIM; $3; exec zsh\\\\\\"\\")"\n';
        s += "}\n\n";
        s += "app() {\n";
        s += '  dsp "hl.dsp.exec_cmd(\\"[workspace $1;silent] $2\\")"\n';
        s += "}\n\n";
        s += "place() {\n";
        s += "  sleep 1.5\n";
        s += "  a=$(hyprctl clients -j | jq -r --arg c \"$1\" \\\n";
        s += "        '[.[] | select(.class | test($c; \"i\"))]\\\n";
        s += "         | sort_by(.focusHistoryID) | .[0].address // empty')\n";
        s += '  [ -n "$a" ] && dsp "hl.dsp.window.move({ address = \\"$a\\", workspace = $2 })"\n';
        s += "}\n\n";

        // up()
        s += "up() {\n";
        if (win.dockerCheck) {
            s += "  if ! systemctl is-active --quiet docker; then\n";
            s += "    systemctl start docker 2>/dev/null || notify-send \"$KEY\" \"docker did not start\"\n";
            s += "    for _ in $(seq 20); do docker info >/dev/null 2>&1 && break; sleep 0.5; done\n";
            s += "  fi\n\n";
        }
        if (cp !== "") {
            s += '  docker compose -f "$ROOT/' + cp + '" up -d 2>/dev/null || true\n\n';
        }

        let placeEntries = [];
        let classesSeen = {};

        for (let w = 0; w < win.workspaces.length; w++) {
            const wsVar = w === 0 ? "$W" : "$W" + (w + 1);
            const ws = win.workspaces[w];
            if (!ws || !ws.items) continue;

            if (ws.roleHint && ws.roleHint.trim() !== "") {
                s += "  # Workspace " + (w + 1) + ": " + ws.roleHint.trim() + "\n";
            }

            for (let it of ws.items) {
                if (it.type === "term") {
                    const r = (it.role || "term").trim();
                    const c = (it.cmd || "cd $ROOT").trim();
                    // Servers share one special workspace, toggled with SUPER+U.
                    const target = (it.server || /^(server|web|api|backend|frontend)$/.test(r)) ? "special:servers" : wsVar;
                    s += '  term "' + target + '" ' + r + ' "' + c + '"\n';
                    s += "  sleep 0.3\n";
                } else if (it.type === "app") {
                    const c = (it.cmd || "").trim();
                    if (c !== "") {
                        s += '  app "' + wsVar + '" "' + c + '"\n';
                        if (it.placeClass && it.placeClass.trim() !== "") {
                            const cls = it.placeClass.trim();
                            classesSeen[cls] = true;
                            placeEntries.push({ cls: cls, wsVar: wsVar });
                        }
                    }
                }
            }
        }

        // Emit placement calls
        if (placeEntries.length > 0) {
            s += "\n";
            for (let pl of placeEntries) {
                s += '  place "' + pl.cls + '" "' + pl.wsVar + '"\n';
            }
        }

        s += "\n  sleep 1\n";
        s += '  dsp "hl.dsp.focus({ workspace = $W })"\n';
        s += '  notify-send "$KEY" "session up on workspaces $W-$((W + SPAN - 1))"\n';
        s += "}\n\n";

        // close_titled()
        s += "close_titled() {\n";
        s += "  hyprctl clients -j \\\n";
        s += '    | jq -r --arg k "$KEY:" \'.[] | select(.title | startswith($k)) | .address\' \\\n';
        s += "    | while read -r a; do\n";
        s += '        [ -n "$a" ] && dsp "hl.dsp.window.close({ window = \\"address:$a\\" })"\n';
        s += "      done\n";
        s += "}\n\n";

        // close_untitled()
        let classList = Object.keys(classesSeen);
        if (classList.length === 0) classList = ["antigravity", "chrome", "zen", "spotify"];
        const classRegex = classList.join("|");

        s += "close_untitled() {\n";
        s += "  hyprctl clients -j \\\n";
        s += '    | jq -r --argjson lo "$W" --argjson hi "$((W + SPAN - 1))" \\\n';
        s += "      '.[] | select(.workspace.id >= $lo and .workspace.id <= $hi)\\\n";
        s += '           | select(.class | test("' + classRegex + '"; "i")) | .address\' \\\n';
        s += "    | while read -r a; do\n";
        s += '        [ -n "$a" ] && dsp "hl.dsp.window.close({ window = \\"address:$a\\" })"\n';
        s += "      done\n";
        s += "}\n\n";

        // down()
        s += "down() {\n";
        s += "  close_titled\n";
        s += "  close_untitled\n";
        if (cp !== "") {
            s += '  docker compose -f "$ROOT/' + cp + '" down 2>/dev/null || true\n';
        }
        s += '  notify-send "$KEY" "session down"\n';
        s += "}\n\n";

        s += 'case "${1:-up}" in\n';
        s += "  up)   up ;;\n";
        s += "  down) down ;;\n";
        s += '  *)    echo "usage: $0 [up|down]" >&2; exit 2 ;;\n';
        s += "esac\n";

        return s;
    }

    function exportDevSh() {
        if (!win.projectPath || win.projectPath.trim() === "") {
            win.say("ERROR: SPECIFY PROJECT DIRECTORY FIRST");
            return;
        }

        let p = win.projectPath.trim();
        if (p.startsWith("file://")) p = decodeURIComponent(p.replace(/^file:\/\//, ""));
        let targetFile = p.endsWith("/dev.sh") ? p : (p + "/dev.sh");

        const scriptContent = win.generateScript();

        Quickshell.execDetached([
            "python3", "-c",
            "import sys, os; open(sys.argv[1], 'w').write(sys.argv[2]); os.chmod(sys.argv[1], 0o755)",
            targetFile,
            scriptContent
        ]);

        win.say("EXPORTED " + targetFile.split("/").slice(-2).join("/"));
        Quickshell.execDetached(["notify-send", "qs-shard", "Exported dev.sh to " + targetFile]);
        probeProc.running = true;
    }

    // ---- Script Parser (Import dev.sh) ------------------------------------
    function parseDevSh(content, fullPath) {
        if (!content || content.trim() === "") return;

        // Determine project directory
        let p = fullPath.trim();
        if (p.endsWith("/dev.sh")) p = p.slice(0, -7);
        win.projectPath = p;

        // 1. Parse Comments Header
        const matchName = content.match(/^#\s*name\s*:\s*(.*)$/m);
        const matchJp = content.match(/^#\s*jp\s*:\s*(.*)$/m);
        const matchDesc = content.match(/^#\s*desc\s*:\s*(.*)$/m);
        const matchBase = content.match(/^#\s*base\s*:\s*(\d+)/m);
        const matchSpan = content.match(/^#\s*span\s*:\s*(\d+)/m);
        const matchPorts = content.match(/^#\s*ports\s*:\s*(.*)$/m);
        const matchCompose = content.match(/^#\s*compose\s*:\s*(.*)$/m);
        const matchKey = content.match(/^KEY\s*=\s*([a-zA-Z0-9_\-]+)/m);

        if (matchKey) win.shardKey = matchKey[1].trim();
        else win.shardKey = p.split("/").slice(-1)[0] || "shard";

        win.shardName = matchName ? matchName[1].trim() : win.shardKey.toUpperCase();
        win.shardJp = matchJp ? matchJp[1].trim() : "";
        win.shardDesc = matchDesc ? matchDesc[1].trim() : "";
        win.baseWs = matchBase ? parseInt(matchBase[1]) : 1;
        const sp = matchSpan ? parseInt(matchSpan[1]) : 3;
        win.portsStr = matchPorts ? matchPorts[1].trim() : "";
        win.composeFile = matchCompose ? matchCompose[1].trim() : "";
        win.dockerCheck = /systemctl\s+(is-active|start)\s+.*docker/.test(content);

        // 2. Parse workspaces array
        let newWorkspaces = [];
        for (let i = 0; i < sp; i++) {
            newWorkspaces.push({ roleHint: "Workspace " + (i + 1), items: [] });
        }

        // Parse role hints from W variable lines: W=${DEV_WS:-1} # editor, W2=$((W + 1)) # agent
        const wVarRe = /W(\d*)\s*=\s*.*?#\s*(.+)$/gm;
        let wm;
        while ((wm = wVarRe.exec(content)) !== null) {
            const idx = !wm[1] ? 0 : (parseInt(wm[1]) - 1);
            if (idx >= 0 && idx < sp) {
                newWorkspaces[idx].roleHint = wm[2].trim();
            }
        }

        // 3. Parse up() routine line by line in order
        const upMatch = content.match(/up\(\)\s*\{([\s\S]*?)\n\}/);
        if (upMatch) {
            function wsOffset(v) {
                if (v === "W") return 0;
                const m = v.match(/^W(\d+)$/);
                if (m) return parseInt(m[1]) - 1;
                return 0;
            }

            const lines = upMatch[1].split("\n");
            for (let i = 0; i < lines.length; i++) {
                const line = lines[i].trim();
                if (!line) continue;

                // Comment role hint: # Workspace 1: CORE / EDITOR or # W1: CORE
                const cm = line.match(/^#\s*(?:Workspace\s*(\d+)|W(\d+))\s*:\s*(.*)$/);
                if (cm) {
                    const idx = parseInt(cm[1] || cm[2]) - 1;
                    if (idx >= 0 && idx < sp) {
                        newWorkspaces[idx].roleHint = cm[3].trim();
                    }
                    continue;
                }

                // Term: term "$W..." [role] "cmd"
                const tm = line.match(/^term\s+["']?\$?([A-Za-z0-9_:]+)["']?\s+["']?([^\s"']+)["']?\s+["'](.*?)["']/);
                if (tm) {
                    // special:servers has no plate of its own: it shows on the
                    // first one and the flag sends it back there on export.
                    const off = wsOffset(tm[1]);
                    if (off >= 0 && off < sp) {
                        newWorkspaces[off].items.push({
                            type: "term",
                            role: tm[2].trim(),
                            cmd: tm[3].trim(),
                            placeClass: "",
                            server: tm[1] === "special:servers"
                        });
                    }
                    continue;
                }

                // App: app "$W..." "cmd"
                const am = line.match(/^app\s+["']?\$([A-Za-z0-9_]+)["']?\s+["'](.*?)["']/);
                if (am) {
                    const off = wsOffset(am[1]);
                    if (off >= 0 && off < sp) {
                        newWorkspaces[off].items.push({
                            type: "app",
                            role: "",
                            cmd: am[2].trim(),
                            placeClass: ""
                        });
                    }
                    continue;
                }

                // Place: place "class" "$W..."
                const pm = line.match(/^place\s+["'](.*?)["']\s+["']?\$([A-Za-z0-9_]+)["']?/);
                if (pm) {
                    const off = wsOffset(pm[2]);
                    const cls = pm[1].trim();
                    if (off >= 0 && off < sp) {
                        const items = newWorkspaces[off].items;
                        for (let j = items.length - 1; j >= 0; j--) {
                            if (items[j].type === "app" && (!items[j].placeClass || items[j].placeClass === "")) {
                                items[j].placeClass = cls;
                                break;
                            }
                        }
                    }
                    continue;
                }
            }
        }

        win.spanCount = sp;
        win.workspaces = newWorkspaces;
        win.say("IMPORTED SHARD " + win.shardName);
    }

    // Process to read a dev.sh file content for import
    Process {
        id: readDevShProc
        property string targetFile: ""
        command: ["cat", targetFile]
        stdout: StdioCollector {
            onStreamFinished: {
                win.parseDevSh(text, readDevShProc.targetFile);
            }
        }
    }

    function importFile(path) {
        if (!path) return;
        let p = path.trim();
        if (p.startsWith("file://")) p = decodeURIComponent(p.replace(/^file:\/\//, ""));
        readDevShProc.targetFile = p.endsWith("/dev.sh") ? p : (p + "/dev.sh");
        readDevShProc.running = true;
    }

    function loadShard(shardObj) {
        if (!shardObj || !shardObj.path) return;
        win.importFile(shardObj.path + "/dev.sh");
    }

    function runShardUp() {
        if (!win.projectPath) return;
        let p = win.projectPath.trim();
        if (p.endsWith("/dev.sh")) p = p.slice(0, -7);
        Quickshell.execDetached(["sh", "-c", 'cd "$1" && ./dev.sh up', "sh", p]);
        win.say("IGNITING SHARD " + win.shardName);
    }

    // ---- Discovered Shards Process (devprobe) ------------------------------
    Process {
        id: probeProc
        command: [Quickshell.env("HOME") + "/.config/hypr/bin/devprobe"]
        property var accumulator: []
        stdout: SplitParser {
            onRead: line => {
                if (!line.trim()) return;
                try {
                    probeProc.accumulator.push(JSON.parse(line));
                } catch (e) {}
            }
        }
        onExited: {
            win.discoveredShards = probeProc.accumulator.slice();
            probeProc.accumulator = [];
        }
    }

    // ---- File Pickers -----------------------------------------------------
    FileDialog {
        id: importPicker
        title: "Import dev.sh Shard"
        nameFilters: ["dev.sh (dev.sh)", "All Files (*)"]
        onAccepted: win.importFile(selectedFile.toString())
    }

    FolderDialog {
        id: projectFolderPicker
        title: "Select Project Directory"
        currentFolder: "file://" + Quickshell.env("HOME") + "/codebase"
        onAccepted: {
            let p = selectedFolder.toString();
            if (p.startsWith("file://")) p = decodeURIComponent(p.replace(/^file:\/\//, ""));
            win.projectPath = p;
            win.shardKey = p.split("/").slice(-1)[0] || "shard";
            if (win.shardName === "NEW SHARD") win.shardName = win.shardKey.toUpperCase();
        }
    }

    // Remote integration for qs-do shard <order>
    Remote {
        app: "shard"
        ready: true
        onCommand: line => { win.exec(line); raise(); }
    }

    function exec(line) {
        const raw = line.trim();
        if (raw === "") return;
        const parts = raw.split(/\s+/);
        const cmd = parts[0].toLowerCase();
        const arg = parts.slice(1).join(" ");

        if (cmd === "new") { win.resetToNew(); return; }
        if (cmd === "export") { win.exportDevSh(); return; }
        if (cmd === "import") { if (arg) win.importFile(arg); else importPicker.open(); return; }
        if (cmd === "preview") { win.showPreview = !win.showPreview; return; }
        if (cmd === "run" || cmd === "up") { win.runShardUp(); return; }
        if (cmd === "probe" || cmd === "refresh") { probeProc.running = true; return; }

        win.say("UNKNOWN COMMAND: " + cmd.toUpperCase());
    }

    // ---- Centralized Keyboard Engine ---------------------------------------
    function handleKey(event) {
        // If typing in conduit or any text field:
        if (conduit.inputFocus || (win.activeFocusItem && (win.activeFocusItem instanceof TextInput || win.activeFocusItem instanceof TextEdit))) {
            if (event.key === Qt.Key_Escape) {
                if (win.activeFocusItem) win.activeFocusItem.focus = false;
                event.accepted = true;
            } else if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_S) {
                win.exportDevSh();
                event.accepted = true;
            }
            return;
        }

        // Global shortcuts when not typing in fields:
        if (event.key === Qt.Key_Escape) {
            if (win.showPreview) {
                win.showPreview = false;
                event.accepted = true;
                return;
            }
        }

        // Ctrl+S or 'e': Export
        if (((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_S) ||
            (event.modifiers === Qt.NoModifier && (event.key === Qt.Key_E || event.text === "e"))) {
            win.exportDevSh();
            event.accepted = true;
            return;
        }

        // 'p': Toggle preview
        if (event.modifiers === Qt.NoModifier && (event.key === Qt.Key_P || event.text === "p")) {
            win.showPreview = !win.showPreview;
            event.accepted = true;
            return;
        }

        // 'u' or 'r': Run up
        if (event.modifiers === Qt.NoModifier && (event.key === Qt.Key_U || event.key === Qt.Key_R || event.text === "u" || event.text === "r")) {
            win.runShardUp();
            event.accepted = true;
            return;
        }

        // 'n': New shard
        if (event.modifiers === Qt.NoModifier && (event.key === Qt.Key_N || event.text === "n")) {
            win.resetToNew();
            event.accepted = true;
            return;
        }

        // 'o' or 'i': Import picker
        if (event.modifiers === Qt.NoModifier && (event.key === Qt.Key_O || event.key === Qt.Key_I || event.text === "o" || event.text === "i")) {
            importPicker.open();
            event.accepted = true;
            return;
        }

        // 'j' / Down: Next discovered shard
        if (event.key === Qt.Key_J || event.key === Qt.Key_Down) {
            if (win.discoveredShards.length > 0) {
                let next = win.selectedShardIndex + 1;
                if (next >= win.discoveredShards.length) next = 0;
                win.selectedShardIndex = next;
                win.loadShard(win.discoveredShards[next]);
            }
            event.accepted = true;
            return;
        }

        // 'k' / Up: Previous discovered shard
        if (event.key === Qt.Key_K || event.key === Qt.Key_Up) {
            if (win.discoveredShards.length > 0) {
                let prev = win.selectedShardIndex - 1;
                if (prev < 0) prev = win.discoveredShards.length - 1;
                win.selectedShardIndex = prev;
                win.loadShard(win.discoveredShards[prev]);
            }
            event.accepted = true;
            return;
        }

        // '+' or '=': Add workspace span
        if (event.text === "+" || event.text === "=") {
            win.setSpan(win.spanCount + 1);
            win.say("SPAN INCREASED TO " + win.spanCount);
            event.accepted = true;
            return;
        }

        // '-': Decrease workspace span
        if (event.text === "-") {
            win.setSpan(win.spanCount - 1);
            win.say("SPAN DECREASED TO " + win.spanCount);
            event.accepted = true;
            return;
        }

        // '/': Focus conduit input
        if (event.text === "/") {
            conduit.focusInput();
            event.accepted = true;
            return;
        }

        // '?': Key hints in status readout
        if (event.text === "?") {
            win.say("KEYS: [E]xport [P]review [U]p [N]ew [I]mport [J/K] Shards [+/-] Span [/] Conduit");
            event.accepted = true;
            return;
        }
    }

    // Key interceptor item
    Item {
        id: keyRoot
        anchors.fill: parent
        focus: true
        Keys.enabled: true
        Keys.onPressed: event => win.handleKey(event)
    }

    // ---- Drawing ----------------------------------------------------------
    // Modern Cyber: the slab; Hyprland rounds the window to Theme.radius (rules.lua).
    Rectangle { anchors.fill: parent; radius: Theme.radius; color: Theme.modern ? Theme.slab : Theme.card }

    // EdgeRuler Top Bar
    EdgeRuler {
        id: ruler
        width: parent.width
        cells: [
            ["SHARD", win.shardName !== "" ? win.shardName : "NEW"],
            ["KEY", win.shardKey !== "" ? win.shardKey : "—"],
            ["BASE", "WS " + win.baseWs],
            ["SPAN", win.spanCount + " SPAN"],
            ["PORTS", win.portsStr !== "" ? win.portsStr : "NONE"]
        ]
        readout: win.note !== "" ? win.note : (win.projectPath !== "" ? win.projectPath : "SHARD FOUNDRY READY")
    }

    // Body Container
    Item {
        id: body
        anchors { top: ruler.bottom; bottom: conduit.top; left: parent.left; right: parent.right }

        Row {
            anchors.fill: parent

            // LEFT SIDEBAR: Shard Roster & File Operations
            Rectangle {
                radius: Theme.modern ? Theme.ctlRadius : 0
                width: 280
                height: parent.height
                color: Theme.modern ? "transparent" : Theme.cardDark
                border.width: Theme.modern ? 0 : (1)
                border.color: Theme.line2

                Column {
                    anchors.fill: parent
                    anchors.margins: Theme.gutter
                    spacing: Theme.pad

                    // Quick Action Buttons
                    Row {
                        width: parent.width
                        spacing: Theme.pad

                        Btn {
                            width: (parent.width - Theme.pad) / 2
                            text: "+ NEW"
                            jp: "新規"
                            tint: Theme.accent
                            active: win.selectedShardIndex === -1
                            onClicked: win.resetToNew()
                        }

                        Btn {
                            width: (parent.width - Theme.pad) / 2
                            text: "IMPORT"
                            jp: "導入"
                            onClicked: importPicker.open()
                        }
                    }

                    Rectangle { visible: !Theme.modern; width: parent.width; height: 1; color: Theme.line2 }

                    // Roster Header
                    Row {
                        width: parent.width
                        spacing: 6
                        Badge { text: "" + win.discoveredShards.length; tint: Theme.accent }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "DISCOVERED SHARDS"
                            color: Theme.dim
                            font.family: Theme.fontDisplay
                            font.pixelSize: Theme.szMicro
                            font.letterSpacing: Theme.trkLabel
                            font.capitalization: Theme.labelCase
                        }
                    }

                    // Shards List
                    ListView {
                        id: shardList
                        width: parent.width
                        height: parent.height - 80
                        clip: true
                        spacing: Theme.gap
                        model: win.discoveredShards
                        boundsBehavior: Flickable.StopAtBounds

                        delegate: Rectangle {
                            radius: Theme.modern ? Theme.ctlRadius : 0
                            Glow { edge: true; radius: parent.radius; on: win.shardKey === itemPlate.modelData.key; spread: 12 }
                            id: itemPlate
                            required property var modelData
                            required property int index

                            width: shardList.width
                            height: 60
                            color: Theme.modern ? (mouseItem.containsMouse || win.shardKey === modelData.key ? Theme.raisedHi : Theme.raised) : mouseItem.containsMouse ? Theme.cardHover : Theme.card
                            border.width: Theme.modern ? 0 : (1)
                            border.color: win.shardKey === modelData.key ? Theme.accent : (mouseItem.containsMouse ? Theme.accentEdge : Theme.edge)

                            MouseArea {
                                id: mouseItem
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    win.selectedShardIndex = index;
                                    win.loadShard(modelData);
                                }
                            }

                            Column {
                                anchors { fill: parent; margins: Theme.pad }
                                spacing: 3

                                Row {
                                    width: parent.width
                                    spacing: 6

                                    Text {
                                        text: modelData.name || modelData.key
                                        color: win.shardKey === modelData.key || mouseItem.containsMouse ? Theme.accent : Theme.text
                                        font.family: Theme.fontDisplay
                                        font.pixelSize: Theme.szBody
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                        width: parent.width - (modelData.jp ? jpBadge.width + 10 : 0)
                                    }

                                    Badge {
                                        id: jpBadge
                                        visible: !!modelData.jp
                                        text: modelData.jp || ""
                                        tint: Theme.dim
                                    }
                                }

                                Row {
                                    width: parent.width
                                    spacing: 8

                                    Text {
                                        text: "WS " + modelData.base + " (" + modelData.span + ")"
                                        color: Theme.dim
                                        font.family: Theme.fontMono
                                        font.pixelSize: Theme.szMicro
                                    }

                                    Text {
                                        text: modelData.path ? modelData.path.replace(Quickshell.env("HOME"), "~") : ""
                                        color: Theme.faint
                                        font.family: Theme.fontMono
                                        font.pixelSize: Theme.szMicro
                                        elide: Text.ElideMiddle
                                        width: parent.width - 60
                                    }
                                }
                            }
                        }

                        Text {
                            anchors.centerIn: parent
                            visible: win.discoveredShards.length === 0
                            text: "NO SHARDS FOUND IN ~/codebase"
                            color: Theme.faint
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.szMicro
                        }
                    }
                }
            }

            // RIGHT CANVAS: The Shard Blueprint Studio
            Item {
                width: parent.width - 280
                height: parent.height

                Column {
                    anchors.fill: parent
                    anchors.margins: Theme.gutter
                    spacing: Theme.pad

                    // Top Action Header
                    Item {
                        width: parent.width
                        height: 34

                        Row {
                            anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                            spacing: Theme.pad

                            Text {
                                text: win.shardName !== "" ? win.shardName : "UNTITLED SHARD"
                                color: Theme.accent
                                font.family: Theme.fontDisplay
                                font.pixelSize: Theme.szLead
                                font.weight: Font.DemiBold
                                font.letterSpacing: Theme.trkWide
                                font.capitalization: win.shardName !== "" ? Font.MixedCase : Theme.labelCase
                            }

                            Badge {
                                visible: win.shardJp !== ""
                                text: win.shardJp
                                tint: Theme.accent
                            }

                            Badge {
                                text: "KEY: " + win.shardKey
                                tint: Theme.dim
                            }
                        }

                        Row {
                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                            spacing: Theme.pad

                            Btn {
                                text: "PREVIEW"
                                jp: "構文"
                                onClicked: win.showPreview = true
                            }

                            Btn {
                                text: "EXPORT dev.sh"
                                jp: "出力"
                                tint: Theme.accent
                                active: true
                                onClicked: win.exportDevSh()
                            }

                            Btn {
                                text: "RUN UP"
                                jp: "起動"
                                tint: Theme.accent2
                                onClicked: win.runShardUp()
                            }
                        }
                    }

                    Rectangle { visible: !Theme.modern; width: parent.width; height: 1; color: Theme.line2 }

                    // Scrollable Canvas Body
                    Flickable {
                        width: parent.width
                        height: parent.height - 50
                        clip: true
                        contentHeight: editorCol.implicitHeight + 40
                        boundsBehavior: Flickable.StopAtBounds

                        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                        Column {
                            id: editorCol
                            width: parent.width
                            spacing: Theme.gutter

                            // SECTION 1: SHARD IDENTITY & LOCATION
                            Rectangle {
                                radius: Theme.modern ? Theme.ctlRadius : 0
                                width: parent.width
                                height: identCol.implicitHeight + Theme.gutter * 2
                                color: Theme.modern ? "transparent" : Theme.cardDark
                                border.width: Theme.modern ? 0 : (1)
                                border.color: Theme.line2

                                Column {
                                    id: identCol
                                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: Theme.gutter }
                                    spacing: Theme.pad

                                    Row {
                                        spacing: 6
                                        Badge { text: "01"; tint: Theme.accent }
                                        Text { text: "SHARD IDENTITY & LOCATION"; color: Theme.text; font.family: Theme.fontDisplay; font.pixelSize: Theme.szBody; font.weight: Font.DemiBold }
                                    }

                                    Rectangle { visible: !Theme.modern; width: parent.width; height: 1; color: Theme.edge }

                                    // Directory Path Row
                                    Row {
                                        width: parent.width
                                        spacing: Theme.pad

                                        Column {
                                            spacing: 4
                                            width: parent.width - 100
                                            Text { text: "PROJECT DIRECTORY (ROOT)"; color: Theme.dim; font.family: Theme.fontDisplay; font.pixelSize: Theme.szMicro }
                                            Field {
                                                width: parent.width
                                                text: win.projectPath
                                                placeholder: "~/codebase/..."
                                                onEditingFinished: win.projectPath = text
                                            }
                                        }

                                        Column {
                                            spacing: 4
                                            width: 90
                                            Text { text: "BROWSE"; color: Theme.dim; font.family: Theme.fontDisplay; font.pixelSize: Theme.szMicro }
                                            Btn {
                                                width: parent.width
                                                text: "FOLDER"
                                                jp: "選択"
                                                onClicked: projectFolderPicker.open()
                                            }
                                        }
                                    }

                                    // Name, Key, JP Row
                                    Row {
                                        width: parent.width
                                        spacing: Theme.pad

                                        Column {
                                            width: Math.floor((parent.width - Theme.pad * 2) / 3)
                                            spacing: 4
                                            Text { text: "SHARD KEY (PREFIX FOR TITLES)"; color: Theme.dim; font.family: Theme.fontDisplay; font.pixelSize: Theme.szMicro }
                                            Field {
                                                width: parent.width
                                                text: win.shardKey
                                                placeholder: "portfolio"
                                                onEditingFinished: win.shardKey = text
                                            }
                                        }

                                        Column {
                                            width: Math.floor((parent.width - Theme.pad * 2) / 3)
                                            spacing: 4
                                            Text { text: "DISPLAY NAME"; color: Theme.dim; font.family: Theme.fontDisplay; font.pixelSize: Theme.szMicro }
                                            Field {
                                                width: parent.width
                                                text: win.shardName
                                                placeholder: "PORTFOLIO"
                                                onEditingFinished: win.shardName = text
                                            }
                                        }

                                        Column {
                                            width: Math.floor((parent.width - Theme.pad * 2) / 3)
                                            spacing: 4
                                            Text { text: "JAPANESE MICRO-TAG"; color: Theme.dim; font.family: Theme.fontDisplay; font.pixelSize: Theme.szMicro }
                                            Field {
                                                width: parent.width
                                                text: win.shardJp
                                                placeholder: "作品"
                                                onEditingFinished: win.shardJp = text
                                            }
                                        }
                                    }

                                    // Description Row
                                    Column {
                                        width: parent.width
                                        spacing: 4
                                        Text { text: "DESCRIPTION / STACK SUMMARY"; color: Theme.dim; font.family: Theme.fontDisplay; font.pixelSize: Theme.szMicro }
                                        Field {
                                            width: parent.width
                                            text: win.shardDesc
                                            placeholder: "next.js site · bun + antigravity"
                                            onEditingFinished: win.shardDesc = text
                                        }
                                    }
                                }
                            }

                            // SECTION 2: WORKSPACE RUNTIME MATRIX
                            Rectangle {
                                radius: Theme.modern ? Theme.ctlRadius : 0
                                width: parent.width
                                height: wsMatrixCol.implicitHeight + Theme.gutter * 2
                                color: Theme.modern ? "transparent" : Theme.cardDark
                                border.width: Theme.modern ? 0 : (1)
                                border.color: Theme.line2

                                Column {
                                    id: wsMatrixCol
                                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: Theme.gutter }
                                    spacing: Theme.pad

                                    // Header + Span Controller
                                    Item {
                                        width: parent.width
                                        height: 28

                                        Row {
                                            anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                                            spacing: 6
                                            Badge { text: "02"; tint: Theme.accent }
                                            Text { text: "WORKSPACE BLUEPRINT & PROCESS MATRIX"; color: Theme.text; font.family: Theme.fontDisplay; font.pixelSize: Theme.szBody; font.weight: Font.DemiBold }
                                        }

                                        // Span Controller
                                        Row {
                                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                            spacing: 6

                                            Text { text: "SPAN:"; color: Theme.dim; font.family: Theme.fontDisplay; font.pixelSize: Theme.szMicro; anchors.verticalCenter: parent.verticalCenter }

                                            Btn {
                                                implicitWidth: 26; implicitHeight: 24; text: "−"
                                                onClicked: win.setSpan(win.spanCount - 1)
                                            }

                                            Badge {
                                                text: win.spanCount + " WORKSPACES"
                                                tint: Theme.accent
                                            }

                                            Btn {
                                                implicitWidth: 26; implicitHeight: 24; text: "+"
                                                onClicked: win.setSpan(win.spanCount + 1)
                                            }
                                        }
                                    }

                                    Rectangle { visible: !Theme.modern; width: parent.width; height: 1; color: Theme.edge }

                                    // Workspaces Column
                                    Column {
                                        width: parent.width
                                        spacing: Theme.pad

                                        Repeater {
                                            model: win.workspaces
                                            Rectangle {
                                                radius: Theme.modern ? Theme.ctlRadius : 0
                                                id: wsPlate
                                                required property var modelData
                                                required property int index

                                                width: parent.width
                                                height: wsCardCol.implicitHeight + Theme.pad * 2
                                                color: Theme.modern ? Theme.raised : Theme.card
                                                border.width: Theme.modern ? 0 : (1)
                                                border.color: Theme.edge

                                                Column {
                                                    id: wsCardCol
                                                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: Theme.pad }
                                                    spacing: 8

                                                    // Workspace Header Row
                                                    Item {
                                                        width: parent.width
                                                        height: 26

                                                        Row {
                                                            anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                                                            spacing: Theme.pad

                                                            Badge {
                                                                text: "WS " + (win.baseWs + wsPlate.index)
                                                                tint: Theme.accent
                                                            }

                                                            Text {
                                                                anchors.verticalCenter: parent.verticalCenter
                                                                text: "OFFSET: $" + (wsPlate.index === 0 ? "W" : "W" + (wsPlate.index + 1))
                                                                color: Theme.dim
                                                                font.family: Theme.fontMono
                                                                font.pixelSize: Theme.szMicro
                                                            }

                                                            Field {
                                                                width: 220
                                                                pixelSize: Theme.szMicro
                                                                placeholder: "Role hint (Editor, Web, Terminals...)"
                                                                text: wsPlate.modelData.roleHint || ""
                                                                onEditingFinished: win.updateWsRole(wsPlate.index, text)
                                                            }
                                                        }

                                                        Row {
                                                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                                            spacing: 6

                                                            Btn {
                                                                implicitHeight: 22
                                                                text: "+ TERMINAL"
                                                                jp: "端末"
                                                                onClicked: win.addTerm(wsPlate.index)
                                                            }

                                                            Btn {
                                                                implicitHeight: 22
                                                                text: "+ GUI APP"
                                                                jp: "応用"
                                                                onClicked: win.addApp(wsPlate.index)
                                                            }
                                                        }
                                                    }

                                                    Rectangle { visible: !Theme.modern; width: parent.width; height: 1; color: Theme.line2 }

                                                    // Items in this workspace
                                                    Column {
                                                        width: parent.width
                                                        spacing: 6

                                                        Repeater {
                                                            model: wsPlate.modelData.items || []

                                                            Row {
                                                                id: itemRow
                                                                required property var modelData
                                                                required property int index

                                                                width: parent.width
                                                                spacing: 8

                                                                Badge {
                                                                    text: itemRow.modelData.type === "term" ? "TERM" : "APP"
                                                                    tint: itemRow.modelData.type === "term" ? Theme.accent : Theme.dim
                                                                    anchors.verticalCenter: parent.verticalCenter
                                                                }

                                                                // Role (for term only)
                                                                Field {
                                                                    visible: itemRow.modelData.type === "term"
                                                                    width: 130
                                                                    pixelSize: Theme.szMicro
                                                                    placeholder: "Role: web, nvim"
                                                                    text: itemRow.modelData.role || ""
                                                                    onEditingFinished: win.updateItem(wsPlate.index, itemRow.index, "role", text)
                                                                }

                                                                // Command
                                                                Field {
                                                                    width: itemRow.modelData.type === "term" ? parent.width - 320 : parent.width - 290
                                                                    pixelSize: Theme.szMicro
                                                                    placeholder: itemRow.modelData.type === "term" ? "Command (e.g. cd $ROOT && bun run dev)" : "App command (e.g. zen-browser --new-window http://localhost:3000)"
                                                                    text: itemRow.modelData.cmd || ""
                                                                    onEditingFinished: win.updateItem(wsPlate.index, itemRow.index, "cmd", text)
                                                                }

                                                                // Place Class (for app only)
                                                                Field {
                                                                    visible: itemRow.modelData.type === "app"
                                                                    width: 140
                                                                    pixelSize: Theme.szMicro
                                                                    placeholder: "Class: zen, chrome"
                                                                    text: itemRow.modelData.placeClass || ""
                                                                    onEditingFinished: win.updateItem(wsPlate.index, itemRow.index, "placeClass", text)
                                                                }

                                                                Btn {
                                                                    implicitWidth: 26; implicitHeight: 28
                                                                    text: "×"
                                                                    tint: Theme.alert
                                                                    onClicked: win.removeItem(wsPlate.index, itemRow.index)
                                                                }
                                                            }
                                                        }

                                                        Text {
                                                            visible: !wsPlate.modelData.items || wsPlate.modelData.items.length === 0
                                                            text: "No windows configured for this workspace. Click [+ TERMINAL] or [+ GUI APP] above."
                                                            color: Theme.faint
                                                            font.family: Theme.fontMono
                                                            font.pixelSize: Theme.szMicro
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // SECTION 3: SERVICES & INFRASTRUCTURE
                            Rectangle {
                                radius: Theme.modern ? Theme.ctlRadius : 0
                                width: parent.width
                                height: infraCol.implicitHeight + Theme.gutter * 2
                                color: Theme.modern ? "transparent" : Theme.cardDark
                                border.width: Theme.modern ? 0 : (1)
                                border.color: Theme.line2

                                Column {
                                    id: infraCol
                                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: Theme.gutter }
                                    spacing: Theme.pad

                                    Row {
                                        spacing: 6
                                        Badge { text: "03"; tint: Theme.accent }
                                        Text { text: "SERVICES, PORTS & INFRASTRUCTURE"; color: Theme.text; font.family: Theme.fontDisplay; font.pixelSize: Theme.szBody; font.weight: Font.DemiBold }
                                    }

                                    Rectangle { visible: !Theme.modern; width: parent.width; height: 1; color: Theme.edge }

                                    Row {
                                        width: parent.width
                                        spacing: Theme.pad

                                        Column {
                                            width: Math.floor((parent.width - Theme.pad) / 2)
                                            spacing: 4
                                            Text { text: "MONITORED TCP PORTS (SPACE SEPARATED)"; color: Theme.dim; font.family: Theme.fontDisplay; font.pixelSize: Theme.szMicro }
                                            Field {
                                                width: parent.width
                                                text: win.portsStr
                                                placeholder: "3000 8081"
                                                onEditingFinished: win.portsStr = text
                                            }
                                        }

                                        Column {
                                            width: Math.floor((parent.width - Theme.pad) / 2)
                                            spacing: 4
                                            Text { text: "DOCKER COMPOSE FILE / STACK (OPTIONAL)"; color: Theme.dim; font.family: Theme.fontDisplay; font.pixelSize: Theme.szMicro }
                                            Field {
                                                width: parent.width
                                                text: win.composeFile
                                                placeholder: "docker-compose.yml"
                                                onEditingFinished: win.composeFile = text
                                            }
                                        }
                                    }

                                    Row {
                                        spacing: Theme.pad

                                        Toggle {
                                            checked: win.dockerCheck
                                            onToggled: chk => win.dockerCheck = chk
                                            anchors.verticalCenter: parent.verticalCenter
                                        }

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: "Ensure Docker daemon is active (start via systemctl if down)"
                                            color: Theme.text
                                            font.family: Theme.fontDisplay
                                            font.pixelSize: Theme.szMicro
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Bottom Conduit
    Conduit {
        id: conduit
        // Modern Cyber: a thin bar Theme.barInset inside the window.
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: Theme.modern ? Theme.barInset : 0 }
        verbs: [
            { key: "export",   label: "EXPORT",    active: true },
            { key: "import",   label: "IMPORT" },
            { key: "new",      label: "NEW" },
            { key: "preview",  label: "PREVIEW",   active: win.showPreview },
            { key: "run",      label: "RUN UP" },
            { key: "probe",    label: "REFRESH" }
        ]
        status: win.note !== "" ? win.note : ("SHARD: " + (win.shardKey || "NEW"))
        onCommand: line => win.exec(line)
        onVerb: key => win.exec(key)
        onCleared: win.say("")
    }

    // Script Preview Drawer
    ScriptPreview {
        id: scriptPreview
        visible: win.showPreview
        scriptText: win.generateScript()
        targetPath: win.projectPath ? (win.projectPath.endsWith("/dev.sh") ? win.projectPath : win.projectPath + "/dev.sh") : "dev.sh"
        onCloseRequested: win.showPreview = false
    }
}
