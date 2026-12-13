// An app's ear: orders from anywhere on the desktop -- the deck's launcher,
// a keybind, a terminal, cortex -- through hypr/bin/qs-do. Each line arrives
// as `command`, in the app's own conduit language, and the app runs it as if
// typed. `qs-<app> --exec <line>` (how qs-do starts an app that is not
// running) arrives the same way, once `ready` says the app's data is in.
//
// Off under --selftest: a test instance must not take orders meant for the
// real one.
//
//   Remote { app: "depot"; ready: win.pkgs.length > 0; onCommand: line => { win.exec(line); raise(); } }
import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: r
    visible: false

    required property string app
    property bool ready: true
    signal command(string line)

    // Bring the window forward: for orders that change what it shows.
    function raise() {
        Quickshell.execDetached(["hyprctl", "dispatch", 'hl.dsp.focus({ window = "class:^qs-' + r.app + '$" })']);
    }

    Process {
        running: Qt.application.arguments.indexOf("--selftest") < 0
        command: [Quickshell.env("HOME") + "/.config/hypr/bin/qs-do", "--listen", r.app]
        stdout: SplitParser { onRead: line => { Sfx.play("order"); r.command(line); } }
    }

    property string pending: {
        const a = Qt.application.arguments, i = a.indexOf("--exec");
        return i >= 0 && i + 1 < a.length ? a[i + 1] : "";
    }
    function fire() {
        if (!r.ready || r.pending === "") return;
        const l = r.pending;
        r.pending = "";
        r.command(l);
    }
    onReadyChanged: Qt.callLater(r.fire)
    Component.onCompleted: Qt.callLater(r.fire)
}
