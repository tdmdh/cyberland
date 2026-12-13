// Plot: scientific plotting, publication-ready, 2D and 3D. Veusz draws;
// hypr/bin/plot runs it headless (`plot serve`, one JSON line each way) and
// is the only thing that ever reads an expression -- it parses each one
// against an allowlist and computes the points itself.
//
// The figure is ~/.cache/qs-plot/figure.json, a list of checked specs. This
// app and Cortex's `plot` tool both write it, so "plot a damped sine" from
// the island, the phone or this conduit all land here; whoever wrote last,
// the file is the figure, and undo walks back over either.
//
// On the Signal Field direction: the field is the paper -- what an export
// will be, at screen resolution, but transparent and inked in the theme's text
// colour (an export is black ink on transparent); the lens is the picked curve, or the
// figure's contents with nothing picked. The conduit takes maths as typed
// (`sin(2x) from 0 to 10`, `x = cos(t), y = sin(t)`, `z = x*y`); anything
// that is not maths goes to Cortex as a request.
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
    title: "Plot"
    color: "transparent"

    readonly property string home: Quickshell.env("HOME")
    readonly property string tool: win.home + "/.config/hypr/bin/plot"
    readonly property bool selftest: Qt.application.arguments.indexOf("--selftest") >= 0
    // A selftest draws into a throwaway figure, never the real one.
    readonly property string dir: win.selftest ? (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/qs-plot-selftest"
                                               : win.home + "/.cache/qs-plot"
    readonly property string figurePath: win.dir + "/figure.json"
    readonly property string previewPath: win.dir + "/preview.png"

    // ---- the figure ------------------------------------------------------------
    property var    doc: []             // checked specs: add items, and set items for the axes
    property var    history: []         // earlier figures, as JSON, for undo
    property string saved: ""           // the JSON last written or read: our own write is not news
    property int    sel: -1             // index into doc of the picked add item
    property string note: ""
    property bool   noteBad: false

    function say(t, bad) { win.note = t; win.noteBad = !!bad; }

    readonly property var items: win.doc.map((s, i) => ({ s: s, i: i })).filter(x => x.s.op === "add")
    readonly property var opts: win.doc.filter(s => s.op === "set").reduce((o, s) => {
        const n = Object.assign(o, s);
        n.params = Object.assign({}, o.params, s.params);
        n.ranges = Object.assign({}, o.ranges, s.ranges);
        return n;
    }, { params: {}, ranges: {} })
    readonly property var picked: win.sel >= 0 && win.sel < win.doc.length && win.doc[win.sel].op === "add" ? win.doc[win.sel] : null

    // Veusz's default-latest theme: 2D curves take these in order, surfaces none.
    readonly property var inks: ["#e41a1c", "#377eb8", "#4daf4a", "#984ea3", "#ff7f00", "#a65628", "#f781bf"]
    function ink(i) {
        if (win.doc[i].kind === "surface") return Theme.dim;
        const n = win.doc.slice(0, i).filter(s => s.op === "add" && s.kind !== "surface").length;
        return win.inks[n % win.inks.length];
    }

    // Every change goes through here: undoable, saved, drawn.
    function commit(next) {
        win.history = win.history.concat([JSON.stringify(win.doc)]).slice(-50);
        win.doc = next;
        win.saved = JSON.stringify(next);
        win.save(win.saved);
        if (win.sel >= next.length) win.sel = -1;
        win.render();
    }
    // A figure from the file: Cortex wrote it, or we did.
    function adopt(text) {
        if (text === win.saved) return;
        let d;
        try { d = JSON.parse(text); } catch (e) { return; }     // half a file: the next change has all of it
        if (!Array.isArray(d)) return;
        if (win.saved !== "") win.history = win.history.concat([win.saved]).slice(-50);
        const grew = d.length > win.doc.length;
        win.doc = d;
        win.saved = text;
        if (grew && d[d.length - 1].op === "add") win.sel = d.length - 1;    // what Cortex just drew
        else if (win.sel >= d.length) win.sel = -1;
        win.render();
    }

    // FileView cannot make its folder, so it starts once the folder is there.
    // A selftest starts from an empty one.
    Process {
        running: true
        command: win.selftest ? ["sh", "-c", 'rm -rf "$1" && mkdir -p "$1"', "sh", win.dir] : ["mkdir", "-p", win.dir]
        onExited: figLoader.active = true
    }
    Loader {
        id: figLoader
        active: false
        sourceComponent: FileView {
            path: win.figurePath
            watchChanges: true
            onFileChanged: reload()
            onLoaded: win.adopt(text())
            onLoadFailed: { win.saved = "[]"; setText("[]"); }    // the first run: an empty figure, watched from here on
        }
    }
    function save(text) { if (figLoader.item) figLoader.item.setText(text); }

    // ---- the engine ------------------------------------------------------------
    // Requests and replies are one line each, in order: `pending` holds the
    // callback for each request still out.
    property var  pending: []
    property bool engineUp: false
    Process {
        id: engine
        running: true
        stdinEnabled: true
        command: [win.tool, "serve"]
        stdout: SplitParser {
            onRead: line => {
                let r;
                try { r = JSON.parse(line); } catch (e) { return; }
                const cb = win.pending.shift();
                if (cb) cb(r);
            }
        }
        onStarted: win.ask({ check: { op: "clear" } }, () => { win.engineUp = true; win.render(); })
        onExited: {
            win.engineUp = false;
            const p = win.pending;
            win.pending = [];
            for (const cb of p) cb({ ok: false, reason: "the plot engine stopped" });
            if (!win.selftest) restart.start();
            else console.error("selftest: plot serve exited");
        }
    }
    Timer { id: restart; interval: 1500; onTriggered: engine.running = true }
    function ask(req, cb) {
        win.pending = win.pending.concat([cb]);
        engine.write(JSON.stringify(req) + "\n");
    }

    // One render in flight; a change during it renders again once it lands.
    property bool rendering: false
    property bool dirty: false
    property int  rev: 0
    property int  renderMs: 0
    property string renderError: ""
    property var    page: [16, 10]      // cm, as the engine last laid it out
    property var    graph: null         // where the 2D graph sits and what it spans (a 2D-only page)
    readonly property real aspect: win.page[0] / win.page[1]
    function render() {
        if (!win.engineUp) return;
        if (win.rendering) { win.dirty = true; return; }
        win.rendering = true;
        win.dirty = false;
        // Draw the page at the size it is shown.
        const dpi = Math.round(paperBox.paperW * Screen.devicePixelRatio / (win.page[0] / 2.54));
        // A slider held (or playing) draws its live values; release saves them.
        const doc = win.live ? win.doc.concat([{ op: "set", params: win.live }]) : win.doc;
        win.ask({ render: doc, out: win.previewPath, dpi: dpi, ink: win.themeInk }, r => {
            win.rendering = false;
            if (r.ok) {
                win.rev++;
                win.renderMs = r.ms;
                win.renderError = "";
                win.gpuHold = false;            // the drag's last GPU frame hands over to this
                win.fetchMeshes();
                // A wider page (2D beside 3D) is drawn again at its own resolution.
                if (r.page && (r.page[0] !== win.page[0] || r.page[1] !== win.page[1])) { win.page = r.page; win.dirty = true; }
                win.graph = r.graph || null;
            }
            else win.renderError = r.reason;
            if (win.dirty) win.render();
            else if (win.playing !== "" && r.ok) win.playStep();
        });
    }

    // ---- parameters: a slider for every letter a formula leaves free ---------------
    readonly property var paramNames: win.items.reduce((a, x) => a.concat(x.s.params || []), [])
        .filter((v, i, a) => a.indexOf(v) === i).sort()
    property var    live: null          // { name: value } while a slider is held, or playing
    property string playing: ""         // the parameter `play` is sweeping
    function paramValue(n) {
        if (win.live && win.live[n] !== undefined) return win.live[n];
        return win.opts.params[n] !== undefined ? win.opts.params[n] : 1;
    }
    function paramRange(n) {
        if (win.opts.ranges[n]) return win.opts.ranges[n];
        const v = Math.abs(win.paramValue(n)), span = v > 5 ? Math.ceil(v * 2) : 5;
        return [-span, span];
    }
    function slide(n, v) {
        const l = Object.assign({}, win.live);
        l[n] = v;
        win.live = l;
        win.render();
    }
    function keepLive() {               // release: the live values become the figure's
        if (!win.live) return;
        const p = Object.assign({}, win.opts.params, win.live);
        win.live = null;
        win.setOpt({ params: p });
    }
    function play(n) {
        if (win.paramNames.indexOf(n) < 0) { win.say("NO PARAMETER " + n, true); return; }
        win.playing = n;
        win.slide(n, win.paramValue(n));
    }
    function stopPlay() {
        if (win.playing === "") return;
        win.playing = "";
        win.keepLive();
    }
    // One step a frame: a sweep of the range takes about 120 frames, then wraps.
    function playStep() {
        const n = win.playing, r = win.paramRange(n);
        let v = win.paramValue(n) + (r[1] - r[0]) / 120;
        if (v > r[1]) v = r[0];
        win.slide(n, Math.round(v * 1e4) / 1e4);
    }
    // `k = 2pi`, `k 0..10`: through the engine's checker, so 2pi and -1/2 read.
    function setParam(n, value, lo, hi) {
        const spec = { op: "set" };
        if (value !== undefined) { spec.params = {}; spec.params[n] = value; }
        if (lo !== undefined) { spec.ranges = {}; spec.ranges[n] = [lo, hi]; }
        win.ask({ check: spec }, r => {
            if (!r.ok) { win.say(r.reason.toUpperCase(), true); return; }
            const o = {};
            if (r.spec.params) o.params = Object.assign({}, win.opts.params, r.spec.params);
            if (r.spec.ranges) o.ranges = Object.assign({}, win.opts.ranges, r.spec.ranges);
            win.setOpt(o);
        });
    }

    // ---- ODE trajectories ------------------------------------------------------------
    readonly property int odeAt: {
        if (win.picked && win.picked.kind === "ode") return win.sel;
        for (let i = win.doc.length - 1; i >= 0; i--) if (win.doc[i].op === "add" && win.doc[i].kind === "ode") return i;
        return -1;
    }
    function addStart(x, y) {
        if (win.odeAt < 0) { win.say("NO ODE TO START A TRAJECTORY IN — TRY x' = y, y' = -sin(x)", true); return; }
        const i = win.odeAt, s = win.doc[i];
        win.ask({ check: Object.assign({}, s, { starts: (s.starts || []).concat([[x, y]]), formula: undefined }) }, r => {
            if (!r.ok) { win.say(r.reason.toUpperCase(), true); return; }
            const next = win.doc.slice();
            next[i] = r.spec;
            win.commit(next);
        });
    }
    function clearStarts() {
        if (win.odeAt < 0) return;
        const next = win.doc.slice(), s = Object.assign({}, next[win.odeAt]);
        delete s.starts;
        next[win.odeAt] = s;
        win.commit(next);
    }
    // A click on the paper -> (x, y), through where the engine says the graph is.
    function paperToData(fx, fy) {
        const g = win.graph;
        if (!g || !g.x || !g.y) return null;
        const u = (fx - g.box[0]) / (g.box[2] - g.box[0]), w = (g.box[3] - fy) / (g.box[3] - g.box[1]);
        if (u < 0 || u > 1 || w < 0 || w > 1) return null;
        const at = (r, t, log) => log ? Math.exp(Math.log(r[0]) + t * (Math.log(r[1]) - Math.log(r[0]))) : r[0] + t * (r[1] - r[0]);
        return [at(g.x, u, g.logx), at(g.y, w, g.logy)];
    }

    // ---- exact maths: `plot cas`, its own process under a time limit ----------------
    // The result is typeset by the engine (MathML through Veusz) into a PNG in
    // the theme's ink; `work` keeps the last few, newest first.
    property var work: []
    property int workN: 0
    readonly property var casOps: ["calc", "units", "diff", "d", "derive", "derivative", "differentiate", "integrate", "int",
                                   "integral", "solve", "limit", "lim", "series", "taylor", "simplify", "expand", "factor"]
    Process {
        id: casProc
        property string asked: ""
        property string png: ""
        stdout: StdioCollector { id: casOut }
        onExited: code => {
            const said = casOut.text.trim();
            let r = null;
            try { r = JSON.parse(said); } catch (e) {}
            if (!r || !r.ok) {
                win.say(code === 124 ? "THAT TOOK TOO LONG" : (said || "SYMPY FAILED — IS python-sympy INSTALLED?").split("\n").pop().toUpperCase(), true);
                return;
            }
            if (!r.png) r.png = "";          // a calculation is text, not typeset
            r.asked = casProc.asked;
            win.work = [r].concat(win.work).slice(0, 6);
            win.say(r.text, false);
        }
    }
    function runCas(arg, shown) {
        if (casProc.running) { win.say("STILL WORKING ON THE LAST ONE", true); return; }
        win.workN++;
        casProc.asked = shown;
        casProc.png = win.dir + "/work-" + win.workN + ".png";
        casProc.command = ["timeout", "12", win.tool, "cas", arg, "--png", casProc.png, "--ink", win.themeInk];
        casProc.running = true;
    }
    Timer { id: resized; interval: 150; onTriggered: win.render() }
    // The preview is transparent, its axes and text in the theme's text
    // colour, so a new wallpaper palette re-inks it. Exports stay black ink.
    readonly property string themeInk: ("" + Theme.text).slice(0, 7)
    onThemeInkChanged: resized.restart()

    // ---- turning a surface ---------------------------------------------------------
    // Drag on the 3D part of the paper to turn it; release saves the view
    // (undoable, and what export draws).
    readonly property bool has3d: win.items.some(x => x.s.kind === "surface")
    // The page's columns, all one width: the 2D graph (if any), then each surface.
    readonly property int  flatCols: win.items.some(x => x.s.kind !== "surface") || !win.has3d ? 1 : 0
    readonly property int  cols: win.flatCols + win.items.filter(x => x.s.kind === "surface").length
    readonly property real xrot: win.opts.xrot !== undefined ? win.opts.xrot : -30
    readonly property real yrot: win.opts.yrot !== undefined ? win.opts.yrot : 35
    property var dragView: null         // { xrot, yrot } while a drag is on
    property var dragFrom: null
    // The drag itself is drawn on the GPU (GpuTurn.qml) from the surfaces'
    // meshes, fetched after a render whenever a surface changed -- so a press
    // starts turning at once. Release saves the view, Veusz renders it, and
    // the GPU frame stays up (gpuHold) until that render lands.
    property var    meshes: []
    property string meshKey: ""
    property bool   gpuHold: false
    readonly property bool gpuShown: win.dragView !== null || win.gpuHold
    function fetchMeshes() {
        const surfs = win.items.filter(x => x.s.kind === "surface").map(x => x.s);
        const key = JSON.stringify(surfs) + JSON.stringify(win.opts.params);
        if (key === win.meshKey) return;
        win.meshKey = key;
        if (surfs.length === 0) { win.meshes = []; return; }
        win.ask({ mesh: surfs.concat([{ op: "set", params: win.opts.params }]), n: 80 }, r => { if (r.ok) win.meshes = r.surfaces; else win.meshKey = ""; });
    }
    function beginTurn() { win.dragFrom = { xrot: win.xrot, yrot: win.yrot }; win.dragView = win.dragFrom; }
    function turn(dx, dy) {
        if (!win.dragFrom) return;
        const y = win.dragFrom.yrot + dx * 0.4;
        win.dragView = { xrot: Math.max(-90, Math.min(90, win.dragFrom.xrot + dy * 0.4)),
                         yrot: ((y + 180) % 360 + 360) % 360 - 180 };
    }
    function endTurn() {
        const v = win.dragView;
        if (!v) return;
        win.gpuHold = true;
        win.dragView = null;
        win.dragFrom = null;
        win.setOpt({ xrot: Math.round(v.xrot), yrot: Math.round(v.yrot) });
    }

    // ---- cortex ----------------------------------------------------------------
    // Its plot tool writes the figure; the file watch above brings it in. Here
    // is only what it said, for the tail. Every other tool keeps its approvals.
    property string asked: ""           // the last request (the selftest reads it)
    property string reply: ""
    property string toolSaid: ""
    Process {
        id: cortex
        stdout: SplitParser {
            onRead: line => {
                let c;
                try { c = JSON.parse(line); } catch (e) { return; }
                if (c.type === "token") win.reply += c.content;
                else if (c.type === "tool_call") {
                    win.toolSaid = c.tool + " " + (c.args.expr || c.args.op || "");
                    if (c.tool === "maths") win.runCas(JSON.stringify(c.args), (c.args.op || "") + " " + (c.args.expr || ""));
                }
                else if (c.type === "tool_result" && /^rejected:/.test(c.result || "")) win.toolSaid = c.result;
                else if (c.type === "error") win.say(("CORTEX: " + c.error).toUpperCase(), true);
            }
        }
        onExited: code => {
            const r = win.reply.trim().split("\n")[0];
            if (code !== 0 && r === "") win.say("CORTEX DID NOT ANSWER — IS THE DAEMON UP?", true);
            else if (win.note === "") win.say(r !== "" ? r : win.toolSaid, false);
        }
    }
    function askCortex(line) {
        win.asked = line;
        if (win.selftest || cortex.running) return;
        win.reply = "";
        win.toolSaid = "";
        win.say("", false);
        cortex.command = [win.home + "/.local/bin/cortex", "prompt", "--raw", "--session", "qs-plot",
                          "In qs-plot, the plotting app: " + line];
        cortex.running = true;
    }

    // ---- the conduit's language ------------------------------------------------
    //   <maths>                    add it: sin(2x) from 0 to 10 · x = cos(t), y = sin(t) · z = x*y
    //   ask <words> / <words>      Cortex: anything that is not maths
    //   1 2 3 …                    pick that curve
    //   from <v> · to <v> · label <text> · drop      the picked curve
    //   edit [n] (F2, double-click)   the curve back in the conduit; Enter replaces it
    //   log x|y|xy · lin x|y|xy    axis scale
    //   title|xlabel|ylabel <text> the figure's words
    //   export [file.pdf|svg|png|eps]   default ~/Pictures/plots/<title>-<time>.pdf
    //   view <tilt> <turn> · view reset   the 3D camera (or drag the surface)
    //   k = 2 · k 0..10 · play k · stop     a parameter: its value, its slider's range, a sweep
    //   diff / integrate / solve / limit / series / simplify / expand / factor <maths>   exact, by SymPy
    //   x' = y, y' = -sin(x) · y' = x - y · F = (-y, x)    a phase portrait, a slope field, a vector field
    //   start x y (or click the paper) · clear starts     an ODE's trajectories
    //   = 9.81 m/s^2 * 3 s · = h c / 500 nm to eV         units and constants
    //   undo · clear
    function setOpt(o) {
        const next = win.doc.slice(), i = next.findIndex(s => s.op === "set");
        if (i < 0) next.push(Object.assign({ op: "set" }, o));
        else next[i] = Object.assign({}, next[i], o);
        win.commit(next);
    }
    function editPicked(change) {
        if (!win.picked) { win.say("PICK A CURVE FIRST: ITS NUMBER, OR ↑ ↓", true); return; }
        const i = win.sel, raw = Object.assign({}, win.picked, change);
        delete raw.formula;
        win.ask({ check: raw }, r => {
            if (!r.ok) { win.say(r.reason.toUpperCase(), true); return; }
            const next = win.doc.slice();
            next[i] = r.spec;
            win.commit(next);
        });
    }
    // Editing a curve: `edit [n]` puts it back in the conduit as typed, marked
    // `edit n:`; Enter on that line replaces curve n. The mark is in the text,
    // so Esc (which clears the line) is all it takes to cancel.
    function typed(s) {
        const n = v => {
            const k = v / Math.PI;
            if (v !== 0 && Math.abs(k - Math.round(k)) < 1e-9) return (Math.round(k) === 1 ? "" : Math.round(k) === -1 ? "-" : Math.round(k) + "*") + "pi";
            return "" + +v.toPrecision(6);
        };
        if (s.kind === "parametric") return "x = " + s.expr + ", y = " + s.expr2 + " from " + n(s.from) + " to " + n(s.to);
        if (s.kind === "surface") return "z = " + s.expr + " over " + n(s.from) + ".." + n(s.to);
        return s.expr + " from " + n(s.from) + " to " + n(s.to);
    }
    function edit(raw) {
        const m = raw.match(/^edit\s*(\d*)\s*(?::\s*(.*))?$/i);
        const num = m && m[1] !== "" ? parseInt(m[1]) : win.items.findIndex(x => x.i === win.sel) + 1;
        const it = win.items[num - 1];
        if (!m || !it) { win.say(num > 0 ? "NO CURVE " + num : "EDIT WHICH? PICK A CURVE, OR EDIT <N>", true); return; }
        if (m[2] === undefined) {           // open it for editing
            win.sel = it.i;
            conduit.text = "edit " + num + ": " + win.typed(it.s);
            conduit.focusInput();
            return;
        }
        win.ask({ guess: m[2] }, r => {     // an edit is maths: never a request for Cortex
            if (!r.ok) { win.say(("EDIT " + num + ": " + r.reason).toUpperCase(), true); return; }
            const s = r.spec, old = win.doc[it.i];
            if (old.label && !s.label) s.label = old.label;
            const next = win.doc.slice();
            next[it.i] = s;
            win.sel = it.i;
            win.commit(next);
        });
    }

    function exportTo(path) {
        let p = path.trim();
        if (p === "") {
            const name = (win.opts.title || "figure").replace(/[^A-Za-z0-9_-]+/g, "-").toLowerCase();
            p = win.home + "/Pictures/plots/" + name + "-" + Qt.formatDateTime(new Date(), "yyyyMMdd-hhmmss") + ".pdf";
        }
        if (p.startsWith("~/")) p = win.home + p.slice(1);
        if (!/\.(pdf|svg|png|eps)$/i.test(p)) { win.say("EXPORT TO .PDF, .SVG, .PNG OR .EPS", true); return; }
        win.say("EXPORTING …", false);
        win.ask({ render: win.doc, out: p, dpi: 300 }, r => {
            win.exported = r.ok ? p : "";
            win.say(r.ok ? "EXPORTED " + p.replace(win.home, "~") : r.reason.toUpperCase(), !r.ok);
        });
    }
    property string exported: ""

    function exec(line) {
        const raw = line.trim(), w = raw.split(/\s+/), v = w[0].toLowerCase(), rest = raw.slice(w[0].length).trim();
        if (raw === "") return;
        win.say("", false);
        if (win.casOps.indexOf(v) >= 0 && rest !== "") { win.runCas(raw, raw); return; }
        if (raw[0] === "=" && raw.length > 1) { win.runCas(raw, raw); return; }       // = 9.81 m/s^2 * 3 s
        if (v === "start") {                                                         // start 1 0 · start (1, 0)
            const n = rest.match(/[-+]?(?:\d+\.?\d*|\.\d+)(?:e[-+]?\d+)?/gi);
            if (n && n.length === 2) win.addStart(parseFloat(n[0]), parseFloat(n[1]));
            else win.say("START X Y — WHERE A TRAJECTORY BEGINS", true);
            return;
        }
        if (raw.toLowerCase() === "clear starts") { win.clearStarts(); return; }
        if (v === "play") { win.play(rest); return; }
        if (v === "stop") { win.stopPlay(); return; }
        // k = 2  ·  k 0..10  ·  k from 0 to 10 -- for a parameter the figure uses
        const pm = raw.match(/^([A-Za-z]\w*)\s*=\s*(\S+)$/), pr = raw.match(/^([A-Za-z]\w*)\s+(?:from\s+)?(\S+?)\s*(?:\.\.|to)\s*(\S+)$/);
        if (pm && win.paramNames.indexOf(pm[1]) >= 0) { win.setParam(pm[1], pm[2]); return; }
        if (pr && win.paramNames.indexOf(pr[1]) >= 0) { win.setParam(pr[1], undefined, pr[2], pr[3]); return; }
        if (/^\d+$/.test(raw)) {
            const it = win.items[parseInt(raw) - 1];
            if (it) win.sel = it.i; else win.say("NO CURVE " + raw, true);
            return;
        }
        if (v === "undo") {
            if (win.history.length === 0) { win.say("NOTHING TO UNDO", false); return; }
            const prev = win.history[win.history.length - 1];
            win.history = win.history.slice(0, -1);
            win.doc = JSON.parse(prev);
            win.saved = prev;
            win.save(prev);
            if (win.sel >= win.doc.length) win.sel = -1;
            win.render();
            return;
        }
        if (v === "clear") { win.sel = -1; win.commit([]); return; }
        if ((v === "log" || v === "lin") && /^(x|y|xy|yx)?$/i.test(rest)) {
            const axes = rest === "" ? "xy" : rest.toLowerCase(), o = {};
            if (axes.indexOf("x") >= 0) o.logx = v === "log";
            if (axes.indexOf("y") >= 0) o.logy = v === "log";
            win.setOpt(o);
            return;
        }
        if (v === "title" || v === "xlabel" || v === "ylabel") { const o = {}; o[v] = rest.slice(0, 120); win.setOpt(o); return; }
        if (v === "export") { win.exportTo(rest); return; }
        if (v === "ask") { win.askCortex(rest); return; }
        if (v === "view") {
            const a = rest.split(/\s+/).map(Number);
            if (rest === "reset") win.setOpt({ xrot: -30, yrot: 35 });
            else if (a.length === 2 && a.every(isFinite)) win.setOpt({ xrot: a[0], yrot: a[1] });
            else win.say("VIEW <TILT> <TURN> IN DEGREES, OR VIEW RESET", true);
            return;
        }
        if ((v === "from" || v === "to") && rest !== "" && w.length === 2) { const c = {}; c[v] = rest; win.editPicked(c); return; }
        if (v === "label" && win.picked) { win.editPicked({ label: rest }); return; }
        if (v === "edit" || /^edit\s*\d+\s*:/i.test(raw)) { win.edit(raw); return; }
        if (v === "drop" || v === "delete") {
            const it = rest !== "" ? win.items[parseInt(rest) - 1] : (win.picked ? { i: win.sel } : null);
            if (!it) { win.say("DROP WHICH? PICK A CURVE, OR DROP <N>", true); return; }
            win.sel = -1;
            win.commit(win.doc.filter((s, i) => i !== it.i));
            return;
        }
        // Maths goes straight in; anything else is a request.
        win.ask({ guess: raw }, r => {
            if (r.ok) { const next = win.doc.concat([r.spec]); win.sel = next.length - 1; win.commit(next); }
            else win.askCortex(raw);
        });
    }

    // Orders from anywhere: hypr/bin/qs-do plot <order>
    Remote { app: "plot"; ready: win.engineUp; onCommand: line => { win.exec(line); raise(); } }

    function step(d) {
        if (win.items.length === 0) return;
        const at = win.items.findIndex(x => x.i === win.sel);
        const n = at < 0 ? (d > 0 ? 0 : win.items.length - 1) : Math.max(0, Math.min(win.items.length - 1, at + d));
        win.sel = win.items[n].i;
    }
    Shortcut { sequence: "Up";     onActivated: win.step(-1) }
    Shortcut { sequence: "Down";   onActivated: win.step(1) }
    Shortcut { sequence: "Delete"; onActivated: if (win.picked) win.exec("drop") }
    Shortcut { sequence: "F2";     onActivated: win.exec("edit") }
    Shortcut { sequence: "Ctrl+Z"; onActivated: win.exec("undo") }
    Shortcut { sequence: "Ctrl+E"; onActivated: win.exec("export") }
    Shortcut { sequence: "/";      onActivated: conduit.focusInput() }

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

    readonly property string kinds: {
        const k = win.items.map(x => x.s.kind === "surface" ? "3D" : "2D").filter((v, i, a) => a.indexOf(v) === i);
        return k.length ? k.join("+") : "—";
    }
    EdgeRuler {
        id: ruler
        width: parent.width
        cells: [
            ["ITEMS", "" + win.items.length],
            ["KIND", win.kinds],
            ["X", win.opts.logx ? "LOG" : "LIN"],
            ["Y", win.opts.logy ? "LOG" : "LIN"],
            ["RENDER", !win.engineUp ? "STARTING" : win.rendering ? "…" : win.renderMs + " MS"],
            ["VIEW", win.has3d ? Math.round(win.dragView ? win.dragView.xrot : win.xrot) + "° " + Math.round(win.dragView ? win.dragView.yrot : win.yrot) + "°" : "—"],
            ["CORTEX", cortex.running ? "THINKING" : "IDLE"]
        ]
        readout: win.picked ? win.picked.formula : ""
    }

    Item {
        id: body
        anchors { top: ruler.bottom; bottom: conduit.top; left: parent.left; right: parent.right }
        readonly property bool wide: win.width >= 1100 && win.width > win.height   // a portrait tile stacks the lens under the paper
        readonly property int lensW: 440

        // The field: the paper, exactly what an export is.
        Item {
            id: paperBox
            x: 0
            y: 0
            width: body.wide ? body.width - body.lensW : body.width
            height: body.wide ? body.height : Math.round(body.height * 0.6)
            readonly property real paperW: Math.max(160, Math.min(width - 2 * Theme.bay, (height - 2 * Theme.bay) * win.aspect))
            onPaperWChanged: resized.restart()

            Rectangle {
                id: paper
                anchors.centerIn: parent
                width: paperBox.paperW
                height: paperBox.paperW / win.aspect
                visible: win.items.length > 0
                color: "transparent"
                // Mid-drag the 3D columns are the GPU's: the render shows only the 2D one.
                Item {
                    width: win.gpuShown ? paper.width * win.flatCols / win.cols : paper.width
                    height: parent.height
                    clip: true
                    Image {
                        width: paper.width
                        height: paper.height
                        cache: false
                        asynchronous: false
                        fillMode: Image.PreserveAspectFit
                        sourceSize.width: Math.round(paper.width * Screen.devicePixelRatio)
                        source: win.rev > 0 ? "file://" + win.previewPath + "?" + win.rev : ""
                    }
                }
                Repeater {
                    model: win.gpuShown && !win.selftest ? win.meshes : []   // offscreen has no GPU to draw with
                    GpuTurn {
                        required property var modelData
                        required property int index
                        x: (win.flatCols + index) * paper.width / win.cols
                        width: paper.width / win.cols
                        height: paper.height
                        mesh: modelData
                        tilt: win.dragView ? win.dragView.xrot : win.xrot
                        turn: win.dragView ? win.dragView.yrot : win.yrot
                        ink: Theme.text
                    }
                }
                // The 3D part of the page turns under a drag; with 2D beside
                // it, that is the right-hand panels only.
                MouseArea {
                    id: turner
                    anchors.fill: parent
                    enabled: win.has3d
                    hoverEnabled: true
                    readonly property real from: width * win.flatCols / win.cols
                    readonly property bool over: containsMouse && mouseX >= from
                    property real px: 0
                    property real py: 0
                    cursorShape: pressed ? Qt.ClosedHandCursor : over ? Qt.OpenHandCursor : Qt.ArrowCursor
                    onPressed: mouse => {
                        if (mouse.x < from) { mouse.accepted = false; return; }
                        px = mouse.x; py = mouse.y;
                        win.beginTurn();
                    }
                    onPositionChanged: mouse => { if (pressed) win.turn(mouse.x - px, mouse.y - py); }
                    onReleased: win.endTurn()
                    onCanceled: win.endTurn()
                    onDoubleClicked: mouse => { if (mouse.x >= from) win.exec("view reset"); }
                }
                // A click on a 2D page with an ODE starts a trajectory there.
                MouseArea {
                    anchors.fill: parent
                    enabled: !win.has3d && win.odeAt >= 0 && win.graph !== null
                    cursorShape: Qt.CrossCursor
                    onClicked: mouse => {
                        const p = win.paperToData(mouse.x / width, mouse.y / height);
                        if (p) win.addStart(+p[0].toPrecision(4), +p[1].toPrecision(4));
                    }
                }
                // A render in flight: a hairline sweeps the top edge.
                Rectangle {
                    width: parent.width
                    height: 2
                    color: Theme.accent
                    opacity: win.rendering ? 0.8 : 0
                    Behavior on opacity { NumberAnimation { duration: Theme.easeMs } }
                }
            }
            // Corner ticks: the paper sits on an instrument, not on a page.
            Repeater {
                model: 4
                Rectangle {
                    required property int index
                    visible: paper.visible
                    width: 14; height: 1
                    color: Theme.accentEdge
                    x: paper.x + (index % 2 ? paper.width + 6 : -20)
                    y: paper.y + (index < 2 ? -8 : paper.height + 8)
                }
            }
            Column {
                anchors.centerIn: parent
                visible: win.items.length === 0
                spacing: Theme.pad
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: win.engineUp ? "EMPTY FIGURE" : "STARTING THE ENGINE"
                    color: Theme.dim
                    font.family: Theme.fontDisplay
                    font.pixelSize: Theme.szValue
                    font.letterSpacing: Theme.trkWide
                    font.capitalization: Theme.labelCase
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "TYPE A FORMULA, OR ASK FOR WHAT YOU WANT IN WORDS"
                    color: Theme.faint
                    font.family: Theme.fontDisplay
                    font.pixelSize: Theme.szMicro
                    font.letterSpacing: Theme.trkLabel
                    font.capitalization: Theme.labelCase
                }
            }
            Text {
                anchors { horizontalCenter: parent.horizontalCenter; top: paper.bottom; topMargin: Theme.gutter }
                width: parent.width - 2 * Theme.bay
                horizontalAlignment: Text.AlignHCenter
                visible: win.renderError !== ""
                wrapMode: Text.Wrap
                text: win.renderError.toUpperCase()
                color: Theme.alert
                font.family: Theme.fontMono
                font.pixelSize: Theme.szMicro
            }
        }

        Item {
            x: body.wide ? body.width - body.lensW : 0
            y: body.wide ? 0 : paperBox.height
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
            Lens { anchors { fill: parent; margins: Theme.gutter } }
        }
    }

    Conduit {
        id: conduit
        // Modern Cyber: a thin bar Theme.barInset inside the window.
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: Theme.modern ? Theme.barInset : 0 }
        placeholder: "A*SIN(KX - W*T)  ·  X' = Y, Y' = -SIN(X)  ·  INTEGRATE X^2 E^-X  ·  = H C / 500 NM TO EV  ·  OR IN WORDS"
        verbs: [
            { key: "undo", label: "" + win.history.length, active: false },
            { key: "log y", label: "", active: !!win.opts.logy },
            { key: "log x", label: "", active: !!win.opts.logx },
            { key: "edit", label: win.picked ? "" + (win.items.findIndex(x => x.i === win.sel) + 1) : "", active: false },
            { key: "drop", label: win.picked ? "" + (win.items.findIndex(x => x.i === win.sel) + 1) : "", active: false },
            { key: "export", label: "pdf", active: false },
            { key: "clear", label: "", active: false },
            { key: "ask", label: "cortex", active: cortex.running }
        ]
        status: "↑ ↓  PICK    F2  EDIT    DEL  DROP    CTRL+Z  UNDO    CTRL+E  EXPORT"
        tail: win.note !== "" ? win.note
            : cortex.running ? "cortex … " + (win.toolSaid || win.asked)
            : "maths goes straight in  ·  words go to cortex, whose plot lands here too"
        tailColor: win.noteBad ? Theme.alert : win.note !== "" || cortex.running ? Theme.accent : Theme.dim
        onCommand: line => { win.exec(line); keys.forceActiveFocus(); }
        onVerb: key => {
            if (key === "ask") { conduit.text = "ask "; conduit.focusInput(); return; }
            if ((key === "log y" || key === "log x") && win.opts[key === "log y" ? "logy" : "logx"]) win.exec("lin " + key.slice(4));
            else win.exec(key);
            keys.forceActiveFocus();
        }
        onCleared: {
            if (win.playing !== "") win.stopPlay();
            else if (win.note !== "") win.say("", false);
            else if (win.sel >= 0) win.sel = -1;
            keys.forceActiveFocus();
        }
    }

    // `qs-plot --selftest` (apphost/selftest.sh): a throwaway figure, every
    // verb, a render and an export through the real engine. Cortex is never
    // asked; that a line would have gone to it is checked instead.
    Timer {
        running: win.selftest
        interval: 1500
        repeat: true
        property int i: 0
        function fail(m) { console.error("selftest: " + m); }
        onTriggered: {
            const steps = [
                () => { if (!win.engineUp) fail("engine not up"); win.exec("sin(x) from 0 to 2pi"); },
                () => {
                    if (win.items.length !== 1 || win.doc[0].kind !== "function" || win.doc[0].to < 6.28) fail("sin(x) did not go in: " + JSON.stringify(win.doc));
                    if (win.rev === 0 || win.renderError !== "") fail("no render: " + win.renderError);
                    win.exec("x = cos(t), y = sin(t)");
                },
                () => {
                    if (win.items.length !== 2 || win.picked.kind !== "parametric") fail("parametric did not go in");
                    win.exec("log y");
                    win.exec("title Selftest");
                },
                () => {
                    if (!win.opts.logy || win.opts.title !== "Selftest") fail("set did not stick: " + JSON.stringify(win.opts));
                    win.exec("undo");
                    if (win.opts.title) fail("undo kept the title");
                    win.exec("drop");
                    if (win.items.length !== 1) fail("drop left " + win.items.length);
                    win.exec("draw me a heart please");
                },
                () => {
                    if (win.asked !== "draw me a heart please") fail("words did not go to cortex: " + win.asked);
                    if (win.items.length !== 1) fail("words were plotted");
                    win.exec("1");
                    win.exec("from -1");
                },
                () => {
                    if (win.doc[win.sel].from !== -1) fail("from did not edit the picked curve");
                    win.exec("label wave");
                    win.exec("edit 1");
                    if (conduit.text !== "edit 1: sin(x) from -1 to 2*pi") fail("edit did not open the curve: " + conduit.text);
                    conduit.text = "";
                    win.exec("edit 1: cos(2x) from 0 to 3");
                },
                () => {
                    const e = win.doc[win.sel];
                    if (win.items.length !== 1 || e.expr !== "cos(2*x)" || e.to !== 3 || e.label !== "wave") fail("edit did not replace curve 1: " + JSON.stringify(e));
                    win.exec("edit 1: draw a heart");
                    if (win.asked === "edit 1: draw a heart") fail("an edit went to cortex");
                    win.exec("export " + win.dir + "/selftest.pdf");
                },
                () => {
                    if (win.exported === "") fail("export failed: " + win.note);
                    win.exec("z = sin(x)*cos(y)");
                },
                () => {
                    if (win.kinds !== "2D+3D" || win.renderError !== "") fail("a surface did not draw: " + win.renderError);
                    if (win.meshes.length !== 1 || win.meshes[0].idx.length < 1000) fail("no mesh for the GPU drag view");
                    win.beginTurn();
                    win.turn(50, -20);
                    if (!win.dragView || win.dragView.yrot !== 55) fail("a drag did not turn: " + JSON.stringify(win.dragView));
                },
                () => {
                    win.endTurn();
                    if (win.opts.xrot !== -38 || win.opts.yrot !== 55 || win.dragView) fail("a drag did not save its view: " + JSON.stringify(win.opts));
                    win.exec("view reset");
                    if (win.opts.yrot !== 35) fail("view reset");
                    win.exec("clear");
                    win.exec("A*sin(kx - w*t)");
                },
                () => {
                    if (win.paramNames.join() !== "A,k,t,w") fail("parameters: " + win.paramNames);
                    win.exec("k = 2pi");
                    win.exec("A 0..3");
                },
                () => {
                    if (Math.abs(win.paramValue("k") - 2 * Math.PI) > 1e-9) fail("k = 2pi: " + win.paramValue("k"));
                    if (win.paramRange("A").join() !== "0,3") fail("A 0..3: " + win.paramRange("A"));
                    win.slide("A", 2.5);
                    if (win.paramValue("A") !== 2.5 || win.opts.params.A !== undefined) fail("a held slider saved early");
                    win.keepLive();
                    if (win.opts.params.A !== 2.5 || win.live) fail("release did not save the slider");
                    win.exec("play t");
                },
                () => {
                    if (!(win.live && win.live.t > 1)) fail("play did not move t: " + JSON.stringify(win.live));
                    win.exec("stop");
                    if (win.playing !== "" || win.opts.params.t === undefined) fail("stop did not keep t");
                    win.exec("integrate x^2 e^-x from 0 to oo");
                },
                () => {},
                () => {
                    if (win.work.length !== 1 || win.work[0].value !== 2) fail("integrate: " + JSON.stringify(win.work[0]) + " " + win.note);
                    win.exec("diff x^2 sin(x)");
                },
                () => {},
                () => {
                    if (win.work[0].plot !== "x^2*cos(x) + 2*x*sin(x)") fail("diff: " + JSON.stringify(win.work[0]));
                    win.exec("clear");
                    win.exec("x' = y, y' = -sin(x) - b*y over -6..6");
                },
                () => {
                    if (win.odeAt < 0 || win.paramNames.join() !== "b") fail("ode: " + JSON.stringify(win.doc));
                    if (!win.graph || win.graph.x[0] !== -6) fail("no graph geometry: " + JSON.stringify(win.graph));
                    const p = win.paperToData((win.graph.box[0] + win.graph.box[2]) / 2, (win.graph.box[1] + win.graph.box[3]) / 2);
                    if (!p || Math.abs(p[0]) > 1e-9 || Math.abs(p[1]) > 1e-9) fail("the graph's centre is not (0, 0): " + p);
                    win.exec("start 0 2");
                },
                () => {
                    if (JSON.stringify(win.doc[win.odeAt].starts) !== "[[0,2]]") fail("start: " + JSON.stringify(win.doc[win.odeAt]));
                    win.exec("F = (-y, x)");
                    win.exec("= h c / 500 nm to eV");
                },
                () => {
                    if (win.items.length !== 2 || win.items[1].s.kind !== "field") fail("field: " + JSON.stringify(win.doc));
                    if (win.renderError !== "") fail("render: " + win.renderError);
                    if (!win.work[0] || win.work[0].unit !== "eV" || Math.abs(win.work[0].value - 2.4797) > 1e-3) fail("calc: " + JSON.stringify(win.work[0]));
                    Qt.quit();
                }
            ];
            steps[i++]();
        }
    }
}
