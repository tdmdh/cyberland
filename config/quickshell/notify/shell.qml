// Notifications: the server. The popups are the frame's island, fed from a
// runtime file (see the end of this file); the history is the deck's
// Notifications view, which reads it over IPC (list / dismiss / invoke).
//
// Replaces swaync. Not because swaync was broken -- it worked -- but because
// it was the last surface on this desktop drawn in someone else's design
// language: a rounded Material card with its own fonts and its own palette,
// sliding in over a machine built entirely out of hairlines and brackets.
// Quickshell ships Services.Notifications, so the server can just live here
// and the popups can wear Corners and Tag like everything else.
//
// ONE PROCESS OWNS org.freedesktop.Notifications. swaync must be masked, or
// whichever of the two wins the name race gets the notifications and the
// other silently gets none.
//
// The history is the SAME objects as the popups: `tracked` keeps a
// notification alive after its popup has timed out, so nothing is copied into
// a second list that could disagree with the first. Dismissing it anywhere
// removes it everywhere.
//
//   run:    qs -d -c notify
//   toggle: qs -c notify ipc call notify toggle       (SUPER+SHIFT+N, opens the deck view)
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import "./common"

ShellRoot {
    id: root

    // ---- state -----------------------------------------------------------
    property bool dnd: false

    // id -> { at, until }. `at` is ours because the spec carries no timestamp;
    // `until` is when the popup stops being drawn, NOT when the notification
    // dies -- it stays in the history until something dismisses it.
    property var meta: ({})
    property double tick: Date.now()

    // From qs-settings' NOTIFICATIONS page.
    readonly property int histMax: Prefs.get("notify.history", 60)
    readonly property int defaultSecs: Prefs.get("notify.seconds", 6)

    // Newest first. The history and the popups are two views of this one list.
    readonly property var all: {
        const v = server.trackedNotifications.values.slice();
        v.reverse();
        return v;
    }

    readonly property var popups: root.all.filter(n => {
        const m = root.meta[n.id];
        return m !== undefined && m.until > root.tick;
    })

    function ago(id): string {
        const m = root.meta[id];
        if (!m) return "";
        const s = Math.floor((root.tick - m.at) / 1000);
        if (s < 60)   return s + "s";
        if (s < 3600) return Math.floor(s / 60) + "m";
        if (s < 86400) return Math.floor(s / 3600) + "h";
        return Math.floor(s / 86400) + "d";
    }

    function clearAll(): void {
        // Copy first: dismiss() mutates the model being iterated.
        for (const n of server.trackedNotifications.values.slice()) n.dismiss();
        root.meta = ({});
    }

    // ---- server ----------------------------------------------------------
    NotificationServer {
        id: server

        keepOnReload: true
        bodySupported: true
        bodyMarkupSupported: true
        bodyHyperlinksSupported: true
        actionsSupported: true
        imageSupported: false        // this desktop draws no icons anywhere
        persistenceSupported: true   // tells apps the history exists

        onNotification: n => {
            // Without this the notification is dropped the moment the handler
            // returns, and there is no history at all.
            n.tracked = true;

            const now = Date.now();
            // Spec: 0 means "never expire", -1 means "server decides".
            // Critical is never dismissed on a timer -- that is the whole
            // difference between critical and normal.
            const crit = n.urgency === NotificationUrgency.Critical;
            const t = n.expireTimeout;
            const secs = t === 0 ? 0 : (t > 0 ? t : (crit ? 0 : root.defaultSecs));
            const quiet = root.dnd && !crit;

            let m = {};
            // Rebuilt rather than appended to, which is also what prunes the
            // entries of notifications that have since been dismissed.
            for (const k of server.trackedNotifications.values)
                if (root.meta[k.id] !== undefined) m[k.id] = root.meta[k.id];
            m[n.id] = { at: now,
                        until: quiet ? 0 : (secs > 0 ? now + secs * 1000 : Infinity) };
            root.meta = m;
            root.tick = now;

            // Oldest first in .values, so the overflow is at the front.
            const over = server.trackedNotifications.values.length - root.histMax;
            for (let i = 0; i < over; i++)
                server.trackedNotifications.values[i].dismiss();
        }
    }

    // One timer for every relative time and every popup expiry on screen.
    // Idle when there is nothing on screen that moves.
    Timer {
        interval: 500
        repeat: true
        running: root.popups.length > 0
        onTriggered: root.tick = Date.now()
    }

    Process {
        id: deckProc
    }

    function forwardToDeck(action: string): void {
        deckProc.command = ["qs", "-c", "deck", "ipc", "call", "deck", action, "notify"];
        deckProc.running = true;
    }

    IpcHandler {
        target: "notify"
        function toggle(): void { root.forwardToDeck("toggle"); }
        function open(): void { root.forwardToDeck("open"); }
        function close(): void { root.forwardToDeck("close"); }
        function clear(): void { root.clearAll(); }
        function dnd(): string { root.dnd = !root.dnd; return root.dnd ? "on" : "off"; }
        function setDnd(val: string): void { root.dnd = (val === "true" || val === "1" || val === "on"); }
        // What the control panel reads. Kept small on purpose -- control
        // renders a summary, this module renders the list.
        function state(): string {
            return JSON.stringify({
                dnd: root.dnd,
                count: root.all.length,
                recent: root.all.slice(0, 3).map(n => ({
                    app: n.appName || "?",
                    summary: n.summary || "",
                    crit: n.urgency === NotificationUrgency.Critical }))
            });
        }
        function list(): string {
            return JSON.stringify({
                dnd: root.dnd,
                count: root.all.length,
                items: root.all.map(n => ({
                    id: n.id,
                    appName: n.appName || "UNKNOWN",
                    summary: n.summary || "",
                    body: n.body || "",
                    urgency: n.urgency,
                    crit: n.urgency === NotificationUrgency.Critical,
                    timeAgo: root.ago(n.id),
                    actions: n.actions ? n.actions.map(a => ({ id: a.id, text: a.text })) : []
                }))
            });
        }
        function dismiss(idStr: string): void {
            const id = parseInt(idStr);
            const item = server.trackedNotifications.values.find(n => n.id === id);
            if (item) item.dismiss();
        }
        function invoke(idStr: string, actionId: string): void {
            const id = parseInt(idStr);
            const item = server.trackedNotifications.values.find(n => n.id === id);
            if (item && item.actions) {
                const a = item.actions.find(act => act.id === actionId);
                if (a) a.invoke();
            }
        }
    }

    // ---- popups ----------------------------------------------------------
    // Drawn by the island (frame/NotifCard.qml), not here. The live set goes
    // to a runtime file the frame watches, written only when it changes -- the
    // 500ms tick rebuilds the string but sends nothing -- and once at start, so
    // a stale file from a previous run never shows. The island answers through
    // the dismiss / invoke IPC above.
    readonly property string popupJson: JSON.stringify(root.popups.map(n => ({
        id: n.id,
        app: n.appName || "",
        summary: n.summary || "",
        body: n.body || "",
        crit: n.urgency === NotificationUrgency.Critical,
        actions: n.actions ? n.actions.map(a => ({ id: a.id, text: a.text })) : []
    })))
    property string written: ""
    function push(): void {
        if (root.popupJson === root.written) return;
        root.written = root.popupJson;
        popFile.setText(root.popupJson);
    }
    onPopupJsonChanged: root.push()
    Component.onCompleted: root.push()

    FileView {
        id: popFile
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/notify-popups.json"
        atomicWrites: true
    }
}
