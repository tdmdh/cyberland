// The island's approval card: what is waiting, and how it gets answered.
//
// Claude Code's PermissionRequest hook (hypr/bin/qs-approve) parks a request
// here over IPC and blocks on a FIFO. shell.qml draws the head of the queue as
// the island's "approve" mode; SUPER+CTRL+Y / N (conf/binds.lua) answer it.
//
// Global chords rather than a focused card, on purpose: a y/n that grabbed the
// keyboard while you were typing would eat keystrokes, and nothing here ever
// takes focus. The hook fails open (no answer = the terminal asks as before),
// so every way this can go wrong ends in the old behaviour, not an approval.
//
//   qs -c frame ipc call island allow | deny | pending | detail | queue
import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root

    property var queue: []      // [{ tool, arg, term, sess, fifo, detail, at }], oldest first
    readonly property var top: root.queue.length > 0 ? root.queue[0] : null
    readonly property int count: root.queue.length

    // A chord already in flight when the card appears must not answer a request
    // nobody has read yet.
    readonly property int armMs: 400

    // The hook is the FIFO's reader, so this open() completes the moment it is
    // waiting; `timeout` bounds the case where it died and nothing ever reads.
    // An empty verdict is a bare EOF: the hook wakes, prints nothing, exits.
    function send(fifo: string, verdict: string): void {
        Quickshell.execDetached(["timeout", "5", "sh", "-c",
            "[ -p \"$1\" ] && printf \"%s\" \"$2\" > \"$1\"", "sh", fifo, verdict]);
    }

    function answer(verdict: string): void {
        const r = root.top;
        if (!r || Date.now() - r.at < root.armMs) return;
        root.send(r.fifo, verdict);
        root.queue = root.queue.slice(1);
    }

    // Take a request off the queue and wake its hook with nothing to say.
    function retire(fifo: string): void {
        root.send(fifo, "");
        root.queue = root.queue.filter(r => r.fifo !== fifo);
    }

    // The terminal answered first, or the session moved on: the card would be a
    // question nobody is asking. A parallel tool call finishing must not clear
    // it, so PostToolUse counts only for the very same tool and subject.
    // bus lines come from shell.qml's tail of agentbus.jsonl.
    function onBus(e): void {
        for (const r of root.queue) {
            if (r.sess !== e.sess) continue;
            if (e.ev === "Stop" || e.ev === "SessionEnd" || e.ev === "UserPromptSubmit"
                || (e.ev === "PostToolUse" && e.tool === r.tool && e.arg === r.arg))
                root.retire(r.fifo);
        }
    }

    IpcHandler {
        target: "island"

        // `detail` is the hover preview (the diff, the command and its
        // description); display only, the answer never depends on it.
        function ask(tool: string, arg: string, term: string, sess: string, fifo: string, detail: string): void {
            root.queue = root.queue.concat([{ tool: tool, arg: arg, term: term, sess: sess,
                                              fifo: fifo, detail: detail, at: Date.now() }]);
        }
        // The hook's exit trap: it is gone, so there is nobody left to wake.
        function drop(fifo: string): void {
            root.queue = root.queue.filter(r => r.fifo !== fifo);
        }
        function allow(): void { root.answer("allow"); }
        function deny(): void { root.answer("deny"); }
        function pending(): int { return root.count; }
        function detail(): string { return root.top ? root.top.detail : ""; }
        // The whole queue for qs-agentbay, minus the FIFOs: the answer still
        // only ever goes through allow/deny, to the head, after armMs.
        function queue(): string {
            return JSON.stringify(root.queue.map(r => ({ tool: r.tool, arg: r.arg, term: r.term,
                                                         sess: r.sess, detail: r.detail, at: r.at })));
        }
    }
}
