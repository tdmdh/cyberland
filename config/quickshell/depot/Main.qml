// Depot: pacman and the AUR. Every read and every action goes through
// hypr/bin/depot -- the same helper cortex's packages tool uses -- so the two
// behave alike. Anything needing root asks on the island's password card.
//
// The first app on the Signal Field direction: no pages. Every installed
// package is one cell of the field (PackageField); a filter lights a subset of
// it; the lens beside it shows the selected package, or what the filter is
// about (updates, cleanup, search) when nothing is selected. Orders go through
// the conduit on the bottom edge. The old pages are the lenses now.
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
    title: "Depot"
    color: "transparent"

    readonly property string depot: Quickshell.env("HOME") + "/.config/hypr/bin/depot"
    readonly property bool selftest: Qt.application.arguments.indexOf("--selftest") >= 0

    // ---- jobs -------------------------------------------------------------
    // One at a time: pacman holds a lock anyway, and two upgrades racing is
    // never what anyone meant.
    property string jobLabel: ""
    property bool   jobRunning: false
    property int    jobCode: -1
    property var    jobLines: []
    signal jobDone(bool ok)

    function run(label, args) {
        if (win.jobRunning || win.selftest) return;
        win.jobLabel = label;
        win.jobLines = [];
        win.jobCode = -1;
        win.jobRunning = true;
        job.command = [win.depot, "run"].concat(args);
        job.running = true;
    }
    Process {
        id: job
        stdout: SplitParser {
            onRead: line => {
                // Kept to the tail: an upgrade prints thousands of lines.
                const l = win.jobLines.concat([line]);
                win.jobLines = l.length > 400 ? l.slice(l.length - 400) : l;
            }
        }
        onExited: code => {
            win.jobRunning = false;
            win.jobCode = code;
            Quickshell.execDetached(["notify-send", "-a", "Depot", code === 0 ? "Done" : "Failed",
                                     win.jobLabel + (code === 0 ? "" : "  —  see Depot for the output")]);
            win.jobDone(code === 0);
        }
    }
    onJobDone: ok => {
        installedQ.run();
        updatesQ.run();
        if (!ok) win.showLog = true;     // a failure opens its own output
    }

    // ---- the field --------------------------------------------------------
    DepotQuery { id: installedQ; args: ["installed"]; Component.onCompleted: run() }
    DepotQuery { id: updatesQ; args: ["updates"]; Component.onCompleted: run() }

    readonly property var pkgs: installedQ.result || []
    readonly property var upd: {
        const m = {};
        if (updatesQ.result) {
            for (const u of updatesQ.result.repo) m[u.name] = u;
            for (const u of updatesQ.result.aur) m[u.name] = Object.assign({ aur: true }, u);
        }
        return m;
    }
    readonly property int nUp: updatesQ.result ? updatesQ.result.repo.length + updatesQ.result.aur.length : 0
    readonly property var counts: ({
        explicit: win.pkgs.filter(p => p.explicit).length,
        aur: win.pkgs.filter(p => p.aur).length,
        orphans: win.pkgs.filter(p => p.orphan).length
    })

    property string filter: "all"        // all | up | explicit | aur | orphans | search
    property string term: ""             // the search filter's query
    property string sel: ""              // the package under the lens
    property bool   showLog: false
    property string wantRemove: ""       // `rm x`: the package lens opens on its remove preview
    property string note: ""             // the conduit's answer to the last order

    // The filter's set, as name -> true; null lights everything.
    readonly property var lit: {
        if (win.filter === "all") return null;
        const s = win.term.toLowerCase(), m = {};
        const has = {
            up: p => !!win.upd[p.name],
            explicit: p => p.explicit,
            aur: p => p.aur,
            orphans: p => p.orphan,
            search: p => s !== "" && (p.name.indexOf(s) >= 0 || p.desc.toLowerCase().indexOf(s) >= 0)
        }[win.filter];
        for (const p of win.pkgs) if (has(p)) m[p.name] = true;
        return m;
    }
    readonly property var litPkgs: win.lit ? win.pkgs.filter(p => win.lit[p.name]) : win.pkgs

    readonly property string lens: win.showLog && (win.jobRunning || win.jobCode >= 0) ? "JobConsole.qml"
        : win.sel !== "" ? "PackageLens.qml"
        : ({ up: "UpdatesLens.qml", orphans: "CleanupLens.qml", search: "SearchLens.qml" })[win.filter] || "SummaryLens.qml"

    function setFilter(f) { win.filter = f; win.sel = ""; win.showLog = false; win.note = ""; }
    function pick(name) {
        if (!win.pkgs.some(p => p.name === name)) return false;
        win.sel = name;
        win.showLog = false;
        return true;
    }
    function search(t) {
        if (t === "") { win.note = "?  WHAT?"; return; }
        win.term = t;
        win.setFilter("search");
    }

    // News newer than the last upgrade asks for a second, deliberate order.
    property bool upgradeArmed: false
    readonly property bool newsUnread: !!updatesQ.result && updatesQ.result.news.some(n => n.new)
    function upgrade() {
        if (win.filter !== "up") win.setFilter("up");
        if (win.nUp === 0) { win.note = updatesQ.busy ? "STILL CHECKING FOR UPDATES" : "NOTHING TO UPGRADE"; return; }
        if (win.newsUnread && !win.upgradeArmed) { win.upgradeArmed = true; return; }
        win.upgradeArmed = false;
        win.run("Update all", ["upgrade"]);
    }

    // ---- the conduit's language --------------------------------------------
    //   up | explicit | aur | orphans | all    light that set
    //   upgrade (or `up all`)                  upgrade everything
    //   ?term | search term                    installed matches + repos and AUR
    //   rm pkg      the remove preview         install pkg    from the repos
    //   clean       the cache and orphans      log            the last job's output
    //   anything else: an installed package if it is one, a search if not
    function exec(line) {
        const s = line.trim();
        win.note = "";
        if (s === "") return;
        if (s[0] === "?") return win.search(s.slice(1).trim());
        const w = s.split(/\s+/), v = w[0].toLowerCase(), arg = w.slice(1).join(" ");
        if (v === "upgrade" || (v === "up" && arg === "all")) return win.upgrade();
        if (["up", "explicit", "aur", "orphans", "all"].indexOf(v) >= 0 && arg === "") return win.setFilter(v);
        if (v === "clean") return win.setFilter("orphans");
        if (v === "search") return win.search(arg);
        if (v === "log") { win.showLog = !win.showLog; return; }
        if (v === "rm" || v === "remove") {
            if (win.pick(arg)) win.wantRemove = arg;
            else win.note = arg ? arg.toUpperCase() + " IS NOT INSTALLED" : "RM WHAT?";
            return;
        }
        if (v === "install") {
            if (arg) win.run("Install " + arg, ["install", arg]);
            else win.note = "INSTALL WHAT?";
            return;
        }
        if (!win.pick(s)) win.search(s);
    }

    readonly property var verbs: [
        { key: "up",       label: updatesQ.busy && !updatesQ.result ? "…" : "" + win.nUp, active: win.filter === "up" },
        { key: "explicit", label: "" + win.counts.explicit, active: win.filter === "explicit" },
        { key: "aur",      label: "" + win.counts.aur,      active: win.filter === "aur" },
        { key: "orphans",  label: "" + win.counts.orphans,  active: win.filter === "orphans" },
        { key: "all",      label: "" + win.pkgs.length,     active: win.filter === "all" },
        { key: "?",        label: "search",                 active: win.filter === "search" },
        { key: "rm",       label: "pkg" },
        { key: "install",  label: "pkg" }
    ].concat(win.jobRunning || win.jobCode >= 0 ? [{ key: "log", label: "", active: win.showLog }] : [])

    function verb(k) {
        if (k === "?" || k === "rm" || k === "install") {
            conduit.text = k === "?" ? "?" : k + " " + (k === "rm" ? win.sel : "");
            conduit.focusInput();
        } else win.exec(k);
    }

    // Orders from anywhere: hypr/bin/qs-do depot <order>
    Remote { app: "depot"; ready: win.pkgs.length > 0; onCommand: line => { win.exec(line); raise(); } }

    Shortcut { sequence: "Ctrl+1"; onActivated: win.setFilter("up") }
    Shortcut { sequence: "Ctrl+2"; onActivated: win.setFilter("explicit") }
    Shortcut { sequence: "Ctrl+3"; onActivated: win.verb("?") }
    Shortcut { sequence: "Ctrl+4"; onActivated: win.setFilter("orphans") }
    Shortcut { sequence: "/";      onActivated: conduit.focusInput() }

    // ---- drawing ----------------------------------------------------------
    // The tile's border is the frame: no chassis, the card material edge to edge.
    // Modern Cyber: the slab; Hyprland rounds the window to Theme.radius (rules.lua).
    Rectangle { anchors.fill: parent; radius: Theme.radius; color: Theme.modern ? Theme.slab : Theme.card }

    EdgeRuler {
        id: ruler
        width: parent.width
        cells: [
            ["FIELD", "" + win.pkgs.length],
            ["LIT", "" + win.litPkgs.length],
            ["FILTER", win.filter === "search" ? "?" + win.term.toUpperCase() : win.filter.toUpperCase()],
            ["LENS", win.sel in field.index
                ? "R" + Math.floor(field.index[win.sel] / field.cols) + "·C" + field.index[win.sel] % field.cols : "--"]
        ]
        readout: {
            const n = field.hover || win.sel;
            const p = win.pkgs.find(x => x.name === n);
            if (!p) return installedQ.busy ? "READING" : "";
            const u = win.upd[n];
            return p.name + "   " + (u ? u.old + " → " + u.new : p.version) + "   " + Math.round(p.kib / 1024) + " MB";
        }
    }

    Item {
        id: body
        anchors { top: ruler.bottom; bottom: conduit.top; left: parent.left; right: parent.right }
        // Width is the compositor's call, not ours: wide, the field and the
        // lens side by side; narrow, the field above the lens.
        readonly property bool wide: win.width >= 1200
        readonly property int lensW: 500

        Flickable {
            id: fieldBox
            x: Theme.gutter
            y: Theme.gutter
            width: body.wide ? body.width - body.lensW - 2 * Theme.gutter : body.width - 2 * Theme.gutter
            height: body.wide ? body.height - 2 * Theme.gutter : Math.round(body.height * 0.42) - Theme.gutter
            contentHeight: field.contentHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            PackageField {
                id: field
                width: fieldBox.width
                height: fieldBox.height
                focus: true
                packages: win.pkgs
                updates: win.upd
                lit: win.lit
                sel: win.sel
                onPicked: name => win.pick(name)
                onTyped: t => { conduit.text += t; conduit.focusInput(); }
                Keys.onEscapePressed: conduit.cleared()
            }
            Text {
                anchors.centerIn: parent
                visible: win.pkgs.length === 0
                text: installedQ.busy ? "READING" : installedQ.error
                color: Theme.dim
                font.family: Theme.fontDisplay
                font.pixelSize: Theme.szBody
                font.letterSpacing: Theme.trkWide
                font.capitalization: Theme.labelCase
            }
        }

        // ---- the lens -----------------------------------------------------
        Item {
            id: lensBox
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
        placeholder: "TYPE A VERB, A PACKAGE, OR ?SEARCH"
        verbs: win.verbs
        status: win.jobRunning ? "RUNNING · " + win.jobLabel.toUpperCase() : "ROOT IS ASKED ON THE ISLAND"
        tail: win.jobRunning ? (win.jobLines.length ? win.jobLines[win.jobLines.length - 1] : "starting")
            : win.jobCode >= 0 ? win.jobLabel + "  —  " + (win.jobCode === 0 ? "done" : win.jobCode === 4 ? "not started" : "failed (" + win.jobCode + ")")
                                 + (win.showLog ? "" : "   ·   log")
            : win.note !== "" ? win.note
            : updatesQ.busy ? "checking for updates"
            : updatesQ.result && updatesQ.result.last_upgrade ? "last upgrade " + updatesQ.result.last_upgrade.slice(0, 10) : ""
        tailColor: win.jobCode > 0 && !win.jobRunning ? Theme.alert : win.note !== "" ? Theme.warn : Theme.dim
        onCommand: line => { win.exec(line); if (!win.showLog && win.lens !== "SearchLens.qml") field.forceActiveFocus(); }
        onVerb: key => win.verb(key)
        onCleared: {
            if (win.showLog) win.showLog = false;
            else if (win.sel !== "") win.sel = "";
            else if (win.filter !== "all") win.setFilter("all");
            field.forceActiveFocus();
        }
    }

    // `qs-depot --selftest` (apphost/selftest.sh): every lens once -- each
    // reads through depot for real -- then quit. Never runs a job.
    property int selftestStep: 0
    Timer {
        running: win.selftest
        interval: 2500
        repeat: true
        onTriggered: {
            const steps = [() => win.exec("up"), () => win.exec("explicit"), () => win.exec("orphans"),
                           () => win.pick(win.pkgs.length ? win.pkgs[0].name : ""), () => win.exec("log"), () => Qt.quit()];
            steps[win.selftestStep++]();
        }
    }
}
