pragma Singleton

// User preferences: ../settings.json, written by qs-settings (../settings/)
// and read by any module that has a knob in it. A singleton for the reason
// Theme is one: one watcher on the file, not one per module.
//
// Every read names its own fallback, so a missing file or key leaves the
// desktop exactly as it was before this existed.
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    // Not `data`: that is Singleton's own default property.
    property var values: ({})

    // get("idle.lock", 600)
    function get(key, fallback) {
        let v = root.values;
        for (const k of key.split("."))
            v = (v !== null && typeof v === "object") ? v[k] : undefined;
        return v === undefined ? fallback : v;
    }

    function set(key, value) {
        const d = JSON.parse(JSON.stringify(root.values));
        const ks = key.split(".");
        let o = d;
        for (const k of ks.slice(0, -1)) o = (o[k] !== null && typeof o[k] === "object") ? o[k] : (o[k] = {});
        o[ks[ks.length - 1]] = value;
        root.values = d;
        // A first set on a fresh install, with no file yet, is a reading too.
        root.loaded = true;
        file.setText(JSON.stringify(d, null, 2) + "\n");
    }

    // ---- shared readings of a few keys -----------------------------------
    // Each lives here, not at its call sites, so a key has one meaning.

    // "~/x" -> "$HOME/x", for the folder settings.
    function path(p) {
        return p.startsWith("~/") ? Quickshell.env("HOME") + p.slice(1) : p;
    }

    // Hours and minutes, the way ui.clock24 says.
    function time(d) {
        return Qt.formatDateTime(d, root.get("ui.clock24", true) ? "HH:mm" : "h:mm AP");
    }

    // The user's terminal, in `cwd`, running `argv` if any. Both settings are
    // shell words on purpose ("alacritty -e", "wezterm start --"): they are
    // the user's own, as trusted as a keybind. A plain list for execDetached,
    // so it runs the same under the apps' shim.
    function terminal(argv, cwd) {
        const run = argv && argv.length > 0;
        const pre = run ? root.get("apps.terminalExec", "kitty") : root.get("apps.terminal", "kitty");
        Quickshell.execDetached(["sh", "-c", 'cd "$1" 2>/dev/null; shift; exec ' + pre + ' "$@"',
                                 "sh", cwd || Quickshell.env("HOME")].concat(run ? argv : []));
    }

    // True once settings.json has been read, so a writer never mistakes
    // "not read yet" for "empty".
    property bool loaded: false

    FileView {
        id: file
        path: Quickshell.shellDir + "/../settings.json"
        // Read before anything binds to it (and Component.onCompleted below):
        // each import path of common/ gets its own singletons -- the deck's
        // views have their own -- made when first used. Read async, a view
        // opened that instant saw no settings: Cyber 26's look, and Modern
        // Cyber's entrance skipped. `loaded` still arrives later, so it is
        // not waited for.
        blockLoading: true
        watchChanges: true
        onFileChanged: reload()
        // A half-written file keeps the last good values rather than snapping
        // every knob back to its fallback for one frame.
        onLoaded: root.read()
    }
    function read() { try { root.values = JSON.parse(file.text()); root.loaded = true; } catch (e) {} }
    Component.onCompleted: root.read()
}
