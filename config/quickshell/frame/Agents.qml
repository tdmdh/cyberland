// The agent sessions the island's card can show: the bus folded into a map, and
// the live ones as a list. The folding itself is agents.js, which has the tests.
//
// shell.qml feeds this from its one tail of agentbus.jsonl and calls sweep()
// from its existing 2s timer: a session that dies without a SessionEnd goes
// quiet without saying so, and nothing else would notice.
import QtQuick
import Quickshell
import "agents.js" as A

Scope {
    id: root

    property var map: ({})      // cli:sess -> session
    property var live: []       // running or waiting on you, most recent first

    function ingest(e): void {
        const m = A.reduce(root.map, e, Date.now());
        if (m === root.map) return;
        root.map = m;
        root.live = A.live(m, Date.now());
    }

    // Reassigns only when who is live, or in what state, changed: the card
    // rebuilds on every assignment, and this runs every two seconds.
    function sweep(): void {
        const l = A.live(root.map, Date.now());
        if (A.sig(l) !== A.sig(root.live)) root.live = l;
    }
}
