// Who is listening or watching, and the instant-replay recorder.
//
// TAGS: `mic` and `cast` come off PipeWire (priv.js holds the rules) and feed
// the island's capture chip.
//
// REPLAY: once armed, gpu-screen-recorder keeps the last 30s of the screen in
// memory and the save key writes it out. Off until you arm it, on purpose: armed
// costs about 8 points of GPU (measured 2026-09-19, 4070 at 1440p60, nvidia-smi
// mean 11% idle against 19% armed) and keeps your screen buffered, and neither
// should be the all-day state. The `rec` tag is true exactly while it runs.
//
// Clips land in ~/Videos/clips. The recorder prints each saved path on stdout.
//
//   qs -c frame ipc call capture replay    arm / disarm
//   qs -c frame ipc call capture clip      save the last 30s
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import "priv.js" as Priv

Scope {
    id: root

    // ---- who is listening or watching --------------------------------------
    // The tracker binds every node, which is what makes `properties` readable.
    PwObjectTracker { objects: Pipewire.nodes.values }
    readonly property bool mic:  Pipewire.nodes.values.some(n => Priv.isMic(n.properties))
    readonly property bool cast: Pipewire.nodes.values.some(n => Priv.isCast(n.properties))

    // ---- instant replay ----------------------------------------------------
    readonly property string clipDir: Quickshell.env("HOME") + "/Videos/clips"
    readonly property bool rec: gsr.running
    property bool stopping: false

    // The island shows these through its OSD (shell.qml wires this to triggerOsd).
    signal osd(string kind, string label, string readout, real meter)

    // Reload-safe: Quickshell carries a running Process across a hot reload, so
    // editing the island while armed keeps the buffer and the tag (checked
    // 2026-09-19: still recording, chip still lit). Component.onDestruction does
    // not fire on reload, so there is nothing to clean up there.
    Process {
        id: gsr
        stdout: SplitParser { onRead: line => root.saved(line) }
        // Anything but our own stop is the recorder dying: say so, or the tag
        // just vanishes and the clip you meant to save never existed.
        onExited: (code, status) => {
            if (!root.stopping) root.osd("clip", "REPLAY", "FAILED", 0);
            root.stopping = false;
        }
    }

    function toggle(): void {
        if (gsr.running) {
            root.stopping = true;
            gsr.signal(2);                  // SIGINT: clean exit, buffer dropped
            root.osd("clip", "REPLAY", "OFF", 0);
            return;
        }
        // The screen you are on; "screen" only if Hyprland has not said yet.
        const mon = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "screen";
        // `exec`, so this Process' pid is the recorder's and signal() reaches it
        // rather than a shell wrapped around it.
        gsr.command = ["sh", "-c",
            'mkdir -p "$1" && exec gpu-screen-recorder -w "$2" -f 60 -r 30 -c mp4 -a default_output -o "$1"',
            "sh", root.clipDir, mon];
        gsr.running = true;
        root.osd("clip", "REPLAY", "ARMED 30S", 1);
    }

    function save(): void {
        if (!gsr.running) { root.osd("clip", "REPLAY", "NOT ARMED", 0); return; }
        gsr.signal(10);                     // SIGUSR1: write the buffer out
    }

    function saved(path: string): void {
        if (!path.endsWith(".mp4")) return;
        root.osd("clip", "CLIP", "SAVED", 1);
        // The OSD lasts 1.5s; the path is what you will want afterwards.
        Quickshell.execDetached(["notify-send", "-a", "replay", "Clip saved", path]);
    }

    IpcHandler {
        target: "capture"
        function replay(): void { root.toggle(); }
        function clip(): void { root.save(); }
    }
}
