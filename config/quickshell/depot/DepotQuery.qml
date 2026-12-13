// One read through hypr/bin/depot: run() it; `result` is the parsed JSON once
// it lands (not `data`: Item has one). Reads never need root.
import QtQuick
import Quickshell.Io

Item {
    id: q
    visible: false

    property var    args: []
    property var    result: null
    property string error: ""
    readonly property bool busy: proc.running

    function run() {
        if (proc.running) return;
        proc.command = [win.depot].concat(q.args);
        proc.running = true;
    }

    Process {
        id: proc
        stdout: StdioCollector {
            onStreamFinished: {
                try { q.result = JSON.parse(text); q.error = ""; }
                catch (e) { q.error = "NO ANSWER FROM DEPOT"; }
            }
        }
    }
}
