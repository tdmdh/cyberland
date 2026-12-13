// The settings window. An app, not a panel: it tiles like any window and
// closes like one, so no Esc-to-close and no float rule. Panels stay in the deck.
//
// On the Signal Field direction (see depot/Main.qml): the field is a drawing
// of this desktop -- the screen at its real proportions, its wallpaper, two
// tiled windows drawn with the live gap, border, opacity and dim, the island,
// a notification, the idle chain and the modules (Schematic). Clicking a part
// opens its settings in the lens; the old pages are the lenses. The conduit
// also sets a value directly: `gaps 6`, `blur off`, `lock 10`.
// Only the open lens exists, so only its pollers run.
import QtQuick
import QtQuick.Window
import Quickshell
import Quickshell.Io
import "./common"

Window {
    id: win
    width: 1300
    height: 820
    visible: true
    title: "Settings"
    color: "transparent"

    readonly property var zones: [
        { id: "appearance", file: "AppearancePage.qml", label: "APPEARANCE",    jp: "外観" },
        { id: "interface",  file: "InterfacePage.qml",  label: "INTERFACE",     jp: "画面" },
        { id: "windows",    file: "WindowsPage.qml",    label: "WINDOWS",       jp: "窓" },
        { id: "apps",       file: "AppsPage.qml",       label: "APPS",          jp: "応用" },
        { id: "notify",     file: "NotifyPage.qml",     label: "NOTIFICATIONS", jp: "通知" },
        { id: "idle",       file: "IdlePage.qml",       label: "IDLE",          jp: "待機" },
        { id: "modules",    file: "ModulesPage.qml",    label: "MODULES",       jp: "構成" },
        { id: "about",      file: "AboutPage.qml",      label: "ABOUT",         jp: "情報" }
    ]
    property string zone: "windows"
    readonly property var cur: win.zones.find(z => z.id === win.zone)
    property string note: ""
    readonly property bool selftest: Qt.application.arguments.indexOf("--selftest") >= 0

    // ---- hypr/settings.lua -----------------------------------------------
    // Hyprland cannot read JSON, so the keys it needs are mirrored into a Lua
    // table that hypr/theme.lua loads. Rewritten whenever settings.json
    // changes -- from any lens, the conduit, or by hand while this is open --
    // and Hyprland reloads only if the table actually changed.
    //
    // Only these keys, each only with its own type, so the file can only ever
    // hold what theme.lua expects. Strings lose control characters, then
    // JSON's quoting is also valid Lua.
    readonly property var hyprKeys: ({ gaps_in: "number", border: "number", inactive_opacity: "number",
                                       dim_strength: "number", dim_inactive: "boolean", blur: "boolean" })
    readonly property var appKeys: ["terminal", "fileManager", "browser"]

    function luaFor(v) {
        const str = x => JSON.stringify(x.replace(/[\x00-\x1f\x7f]/g, ""));
        const sect = k => (v[k] !== null && typeof v[k] === "object") ? v[k] : {};
        const hypr = sect("hypr"), apps = sect("apps"), mods = sect("modules");
        const out = [];
        for (const k in win.hyprKeys)
            if (typeof hypr[k] === win.hyprKeys[k] && (typeof hypr[k] !== "number" || isFinite(hypr[k])))
                out.push("    " + k + " = " + JSON.stringify(hypr[k]) + ",");
        const a = win.appKeys.filter(k => typeof apps[k] === "string" && apps[k].trim() !== "")
                             .map(k => k + " = " + str(apps[k].trim()));
        if (a.length) out.push("    apps = { " + a.join(", ") + " },");
        const m = Object.keys(mods).filter(k => /^[a-z]+$/.test(k) && typeof mods[k] === "boolean")
                                   .map(k => k + " = " + mods[k]);
        if (m.length) out.push("    modules = { " + m.join(", ") + " },");
        // Not hypr keys: the design's window corner and the focused window's
        // halo, for every window (hypr/theme.lua).
        out.push("    rounding = " + Theme.radius + ",");
        out.push("    glow = " + Theme.modern + ",");
        return "-- Written by qs-settings from ~/.config/quickshell/settings.json;\n"
             + "-- change it there or in the app, this file is regenerated.\n"
             + "return {\n" + out.join("\n") + (out.length ? "\n" : "") + "}\n";
    }

    FileView {
        id: lua
        path: Quickshell.env("HOME") + "/.config/hypr/settings.lua"
        watchChanges: true
        onFileChanged: reload()
    }

    property string appliedDesign: ""
    Component.onCompleted: { if (!win.selftest && Prefs.loaded) win.appliedDesign = Theme.design; }

    // A drag settles before Hyprland reloads, rather than reloading per step.
    Connections {
        target: Prefs
        enabled: !win.selftest
        function onValuesChanged() { if (Prefs.loaded) push.restart(); }
    }
    Timer {
        id: push
        interval: 250
        onTriggered: {
            const body = win.luaFor(Prefs.values);
            if (body !== lua.text()) {
                lua.setText(body);
                Quickshell.execDetached(["hyprctl", "reload"]);
            }
            if (Theme.design !== win.appliedDesign) {
                win.appliedDesign = Theme.design;
                Quickshell.execDetached(["sh", "-c",
                    '"$HOME/.config/hypr/bin/tokyo-palette" && (pkill -SIGUSR1 kitty || true)']);
            }
        }
    }

    // ---- what the drawing is of --------------------------------------------
    property var mon: ({ name: "", w: 2560, h: 1440 })
    Process {
        running: true
        command: ["hyprctl", "monitors", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const ms = JSON.parse(text), m = ms.find(x => x.focused) || ms[0];
                    if (m) win.mon = { name: m.name, w: m.width, h: m.height };
                } catch (e) {}
            }
        }
    }
    // set-wallpaper writes this first, so it names the wallpaper in force
    // whichever tool set it.
    property string wallpaper: ""
    FileView {
        path: Quickshell.env("HOME") + "/.cache/hypr/wallpaper-source"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: win.wallpaper = text().trim()
    }

    // The modules, for the drawing's rack and the MODULES lens. `qs list
    // --all` is polled quickly only while that lens is open.
    readonly property var modules: [
        { name: "frame",  jp: "枠",   desc: "ISLAND, HAIRLINE AND CORNER CLUSTERS" },
        { name: "hud",    jp: "表示", desc: "SCROLLING-LAYOUT POSITION HUD" },
        { name: "deck",   jp: "盤",   desc: "MODAL PANELS AND THE SEARCH.  THE PANEL KEYS NEED IT" },
        { name: "notify", jp: "通知", desc: "NOTIFICATION SERVER AND POPUPS" },
        { name: "auth",   jp: "認証", desc: "POLKIT AGENT" },
        { name: "lock",   jp: "施錠", desc: "SESSION LOCK" },
        { name: "idle",   jp: "待機", desc: "IDLE SCREEN, LOCK AND DPMS TIMERS" }
    ]
    property var uptime: ({})        // name -> "2 hours"; absent = not running
    property var restarting: ({})    // name -> true until it shows up again
    property bool listed: false      // the first answer is in
    readonly property int up: win.modules.filter(m => win.uptime[m.name] !== undefined).length

    Process {
        id: list
        command: ["qs", "list", "--all"]
        property var acc: ({})
        property string cur: ""
        stdout: SplitParser {
            onRead: line => {
                const c = /Config path: .*\/quickshell\/([^\/]+)\/shell\.qml/.exec(line);
                if (c) { list.cur = c[1]; list.acc[c[1]] = ""; }
                const u = /running for ([^,)]+)/.exec(line);
                if (u && list.cur !== "") list.acc[list.cur] = u[1];
            }
        }
        onExited: {
            win.uptime = list.acc;
            win.listed = true;
            const r = Object.assign({}, win.restarting);
            for (const k in r) if (list.acc[k] !== undefined) delete r[k];
            win.restarting = r;
            list.acc = {};
            list.cur = "";
        }
    }
    Timer {
        interval: win.zone === "modules" || Object.keys(win.restarting).length ? 2000 : 8000
        repeat: true; running: true; triggeredOnStart: true
        onTriggered: list.running = true
    }

    // Wait for the old instance to go before starting the new one: notify and
    // auth hold D-Bus names, and a second instance cannot take them.
    function restart(name) {
        const r = Object.assign({}, win.restarting);
        r[name] = true;
        win.restarting = r;
        Quickshell.execDetached(["sh", "-c",
            'qs kill -c "$1" >/dev/null 2>&1; '
            + 'for i in $(seq 50); do qs list -c "$1" 2>/dev/null | grep -q "Process ID" || break; sleep 0.1; done; '
            + 'exec qs -d -c "$1"', "sh", name]);
    }

    // ---- the conduit's language --------------------------------------------
    //   a zone name                 open it in the lens
    //   a knob                      its zone, and its value
    //   a knob and a value          set it: `gaps 6`, `blur off`, `lock 10`,
    //                               `design modern` (a knob with `choices`
    //                               takes one of its words)
    // Ranges are the lens sliders' own, so the two can never disagree.
    readonly property var knobs: ({
        gaps:    { zone: "windows",   key: "hypr.gaps_in",          def: 4,    from: 0,   to: 20,  step: 1,    unit: " PX" },
        border:  { zone: "windows",   key: "hypr.border",           def: 1,    from: 0,   to: 4,   step: 1,    unit: " PX" },
        opacity: { zone: "windows",   key: "hypr.inactive_opacity", def: 0.94, from: 0.5, to: 1,   step: 0.02 },
        dim:     { zone: "windows",   key: "hypr.dim_strength",     def: 0.22, from: 0,   to: 0.6, step: 0.02, flag: "hypr.dim_inactive" },
        blur:    { zone: "windows",   key: "hypr.blur",             def: true },
        popup:   { zone: "notify",    key: "notify.seconds",        def: 6,    from: 2,   to: 30,  step: 1,    unit: " S" },
        history: { zone: "notify",    key: "notify.history",        def: 60,   from: 10,  to: 200, step: 10 },
        ambient: { zone: "idle",      key: "idle.ambient",          def: 300,  from: 1,   to: 60,  step: 1,    unit: " MIN", per: 60 },
        lock:    { zone: "idle",      key: "idle.lock",             def: 600,  from: 1,   to: 120, step: 1,    unit: " MIN", per: 60 },
        off:     { zone: "idle",      key: "idle.dpms",             def: 900,  from: 1,   to: 180, step: 1,    unit: " MIN", per: 60 },
        clock24: { zone: "interface", key: "ui.clock24",            def: true },
        jp:      { zone: "interface", key: "ui.jp",                 def: true },
        motion:  { zone: "interface", key: "ui.motion",             def: true },
        sounds:  { zone: "interface", key: "ui.sounds",             def: false },
        design:  { zone: "interface", key: "ui.design",             def: "cyber26",
                   choices: { cyber26: "cyber26", cyber: "cyber26", modern: "modern", moderncyber: "modern" } }
    })
    function shown(k) {
        const v = Prefs.get(k.key, k.def);
        return typeof v === "boolean" ? (v ? "ON" : "OFF") : typeof v === "string" ? v.toUpperCase()
             : (k.per ? v / k.per : v) + (k.unit || "");
    }
    function exec(line) {
        const w = line.trim().toLowerCase().split(/\s+/), name = w[0], arg = w.slice(1).join(" ");
        win.note = "";
        if (name === "") return;
        if (win.zones.some(z => z.id === name)) { win.zone = name; return; }
        if (name === "notifications" || name === "wallpaper") { win.zone = name === "wallpaper" ? "appearance" : "notify"; return; }
        const k = win.knobs[name];
        if (!k) { win.note = "NO SETTING CALLED " + name.toUpperCase(); return; }
        win.zone = k.zone;
        if (arg === "") { win.note = name.toUpperCase() + "  " + win.shown(k); return; }
        const on = { on: true, yes: true, true: true, off: false, no: false, false: false }[arg];
        if (k.choices) {
            // Own keys only: `design constructor` must not reach the prototype.
            const w = arg.replace(/\s+/g, ""), c = Object.prototype.hasOwnProperty.call(k.choices, w) ? k.choices[w] : undefined;
            if (c === undefined) { win.note = name.toUpperCase() + " IS " + Object.values(k.choices).filter((x, i, a) => a.indexOf(x) === i).join(" OR ").toUpperCase(); return; }
            Prefs.set(k.key, c);
        } else if (typeof k.def === "boolean" || (k.flag && on !== undefined)) {
            if (on === undefined) { win.note = name.toUpperCase() + " IS ON OR OFF"; return; }
            Prefs.set(k.flag || k.key, on);
            if (k.flag) { win.note = name.toUpperCase() + "  →  " + (on ? "ON" : "OFF"); return; }
        } else {
            const n = Number(arg);
            if (arg === "" || !isFinite(n) || n < k.from || n > k.to) {
                win.note = name.toUpperCase() + " GOES " + k.from + "–" + k.to + (k.unit || "");
                return;
            }
            const v = Number((Math.round((n - k.from) / k.step) * k.step + k.from).toFixed(2));
            Prefs.set(k.key, k.per ? v * k.per : v);
        }
        win.note = name.toUpperCase() + "  →  " + win.shown(k);
    }

    // Orders from anywhere: hypr/bin/qs-do settings <order>
    Remote {
        app: "settings"
        ready: Prefs.loaded
        // A value set (`gaps 6`) applies quietly; a zone name brings the drawing up.
        onCommand: line => { win.exec(line); if (!/^\S+\s+\S/.test(line.trim())) raise(); }
    }

    Shortcut { sequence: "/"; onActivated: conduit.focusInput() }
    Shortcut {
        sequence: "Ctrl+PgDown"
        onActivated: win.zone = win.zones[(win.zones.indexOf(win.cur) + 1) % win.zones.length].id
    }
    Shortcut {
        sequence: "Ctrl+PgUp"
        onActivated: win.zone = win.zones[(win.zones.indexOf(win.cur) + win.zones.length - 1) % win.zones.length].id
    }

    // ---- drawing ----------------------------------------------------------
    // Hyprland rounds the window to Theme.radius (rules.lua); this matches it.
    Rectangle { anchors.fill: parent; radius: Theme.radius; color: Theme.modern ? Theme.slab : Theme.card }

    EdgeRuler {
        id: ruler
        width: parent.width
        cells: [
            ["SCREEN", win.mon.w + "×" + win.mon.h],
            ["ZONE", win.cur.label],
            ["MODULES", win.listed ? win.up + "/" + win.modules.length : "--"]
        ]
        readout: win.wallpaper.replace(/^.*\//, "")
    }

    Item {
        id: body
        anchors { top: ruler.bottom; bottom: conduit.top; left: parent.left; right: parent.right }
        readonly property bool wide: win.width >= 1200
        readonly property int lensW: 540

        Schematic {
            id: schematic
            x: Theme.gutter
            y: Theme.gutter
            width: body.wide ? body.width - body.lensW - 2 * Theme.gutter : body.width - 2 * Theme.gutter
            height: body.wide ? body.height - 2 * Theme.gutter : Math.round(body.height * 0.48) - Theme.gutter
        }

        // ---- the lens: the zone's settings ---------------------------------
        Item {
            x: body.wide ? body.width - body.lensW : 0
            y: body.wide ? 0 : schematic.y + schematic.height + Theme.gutter
            width: body.wide ? body.lensW : body.width
            height: body.height - y

            // Cyber 26 washes and rules the lens off; Modern Cyber leaves space.
            Rectangle {
                visible: !Theme.modern
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Theme.accentWash }
                    GradientStop { position: 0.4; color: "transparent" }
                }
            }
            Rectangle { visible: !Theme.modern; width: body.wide ? 1 : parent.width; height: body.wide ? parent.height : 1; color: Theme.line2 }

            // A lens that is a column of rows scrolls; one that lays itself
            // out (the wallpaper grid, about) gets the lens's height.
            Flickable {
                id: lensFlick
                anchors { fill: parent; margins: Theme.gutter }
                contentHeight: Math.max(height, loader.item ? loader.item.implicitHeight : 0)
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                Loader {
                    id: loader
                    width: lensFlick.width
                    height: lensFlick.contentHeight
                    source: win.cur.file
                    onLoaded: lensFlick.contentY = 0
                }
            }
        }
    }

    Conduit {
        id: conduit
        // Modern Cyber: a bar Theme.barInset inside the window (Conduit's radius assumes it).
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: Theme.modern ? Theme.barInset : 0 }
        placeholder: "A ZONE, OR A SETTING AND A VALUE:  GAPS 6 · BLUR OFF · LOCK 10"
        verbs: win.zones.map(z => ({ key: z.id, label: "", active: win.zone === z.id }))
        status: "CTRL+PGUP / PGDN  ZONE"
        tail: win.note !== "" ? win.note : "click a part of the drawing · settings apply at once"
        tailColor: win.note.indexOf("→") >= 0 ? Theme.accent : win.note !== "" ? Theme.warn : Theme.dim
        onCommand: line => win.exec(line)
        onVerb: key => win.exec(key)
    }

    // `qs-settings --selftest` (selftest.sh): open every zone once, check the
    // conduit's parsing without writing anything, then quit.
    Timer {
        running: win.selftest
        interval: 600
        repeat: true
        property int i: 0
        onTriggered: {
            if (i < win.zones.length) { win.zone = win.zones[i++].id; return; }
            // Any output fails the selftest, so a broken read speaks up.
            // No file at all (a fresh install) is fine; a file that loaded
            // must read back through get().
            const first = Object.keys(Prefs.values)[0];
            if ((first !== undefined && Prefs.get(first, undefined) === undefined) || Prefs.get("no.such.key", 7) !== 7)
                console.error("selftest: Prefs.get did not read settings.json");
            // Out of range and unknown orders must not write.
            const before = JSON.stringify(Prefs.values);
            win.exec("gaps 99"); win.exec("blur maybe"); win.exec("design maybe"); win.exec("design constructor"); win.exec("nonsense 3"); win.exec("idle");
            if (JSON.stringify(Prefs.values) !== before || win.zone !== "idle")
                console.error("selftest: a bad order changed something");
            // apphost/selftest.sh runs this through lua.
            if (Qt.application.arguments.indexOf("--print-lua") >= 0)
                console.log(win.luaFor({
                    hypr: { gaps_in: 9, blur: false, border: "1; os.exit()", dim_strength: NaN },
                    apps: { terminal: 'foot "a\\b"\n]]--', browser: "  ", rogue: "x" },
                    modules: { hud: false, deck: true, "x=1": false, idle: "no" }
                }));
            Qt.quit();
        }
    }
}
