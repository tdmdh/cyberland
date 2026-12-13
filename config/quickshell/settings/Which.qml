// Which of `names` are on PATH, as `found` (name -> true). Asked again
// whenever `names` changes; `done` once the first answer is in.
import QtQuick
import Quickshell.Io

Item {
    id: w
    visible: false

    property var names: []
    property var found: ({})
    property bool done: false

    onNamesChanged: Qt.callLater(w.ask)
    Component.onCompleted: w.ask()

    function ask() {
        if (w.names.length === 0 || proc.running) return;
        proc.command = ["sh", "-c", 'for c; do command -v "$c" >/dev/null 2>&1 && echo "$c"; done; true', "sh"]
                       .concat(w.names);
        proc.running = true;
    }

    Process {
        id: proc
        stdout: StdioCollector {
            onStreamFinished: {
                const f = {};
                for (const l of text.split("\n")) if (l !== "") f[l] = true;
                w.found = f;
                w.done = true;
            }
        }
    }
}
