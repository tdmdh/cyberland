// Desktop notifications for new messages, through notify-send and so through
// the notify module like any other app's.
//
// One notification per chat, replaced as more arrive ("3 new · latest"), not
// one per message. Each waits on its Open action: clicking it brings this
// window up on that chat. Reading the chat closes its notification.
import QtQuick
import Quickshell
import Quickshell.Io
import "./common"

Item {
    id: nf
    visible: false

    property var client
    signal open(string roomId)

    property var live: ({})          // roomId -> { id, proc }

    // The notify module renders body markup, so a message is escaped first.
    function esc(s) { return s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;"); }

    function show(roomId, items, unread) {
        const r = nf.client.rooms[roomId];
        if (!r) return;
        const last = items[items.length - 1];
        const net = win.network(r.network).label;
        const who = r.dm ? "" : nf.client.nameOf(r, last.sender) + ": ";
        const what = { image: "📷 Photo", video: "🎞 Video", audio: "🎤 Voice message", file: "📎 " + last.body }[last.kind] || last.body;
        const summary = nf.client.title(r) + "  ·  " + net;
        // One line: the notify module renders the body as markup, where a
        // newline is only a space.
        const body = (unread > 1 ? unread + " new  ·  " : "") + who + what;

        const prev = nf.live[roomId];
        if (prev && prev.proc) prev.proc.running = false;      // its replacement takes over
        const args = ["notify-send", "-a", "Comms", "-c", "im.received", "-p", "--wait", "-A", "default=Open"];
        if (prev && prev.id) args.push("-r", prev.id);
        const p = proc.createObject(nf, { command: args.concat([summary, nf.esc(body.slice(0, 300))]), roomId: roomId });
        nf.live[roomId] = { id: prev ? prev.id : "", proc: p };
        p.running = true;
    }

    // The chat was read: its notification is old news.
    function dismiss(roomId) {
        const n = nf.live[roomId];
        if (!n) return;
        delete nf.live[roomId];
        if (n.proc) n.proc.running = false;
        if (n.id) Quickshell.execDetached(["gdbus", "call", "--session", "--dest", "org.freedesktop.Notifications",
                                           "--object-path", "/org/freedesktop/Notifications",
                                           "--method", "org.freedesktop.Notifications.CloseNotification", n.id]);
    }

    Component {
        id: proc
        Process {
            id: p
            property string roomId
            // First line: the notification's id (-p). Then, if clicked, "default".
            stdout: SplitParser {
                onRead: line => {
                    if (/^\d+$/.test(line)) { if (nf.live[p.roomId] && nf.live[p.roomId].proc === p) nf.live[p.roomId].id = line; }
                    else if (line === "default") nf.open(p.roomId);
                }
            }
            onExited: { if (nf.live[p.roomId] && nf.live[p.roomId].proc === p) nf.live[p.roomId].proc = null; p.destroy(); }
        }
    }
}
