import QtQuick
import Quickshell
import Quickshell.Io
import "./common"

Item {
    id: view
    anchors.fill: parent

    readonly property string panelTitle: "RADAR"
    readonly property string panelJp: "端口"
    readonly property string panelHint: view.mode === "apps"
        ? "↑ ↓  MOVE  •  ENTER  SHUT DOWN  •  SHIFT+ENTER  FORCE KILL  •  TYPE TO FILTER  •  TAB  PORTS  •  ESC  CLOSE"
        : view.armedPid > 0
        ? "CONFIRM KILL: PRESS K AGAIN TO TERMINATE PID " + view.armedPid + "  •  ESC CLOSE"
        : "↑ ↓  MOVE  •  ENTER / O  BROWSER  •  K  KILL PID  •  TAB  APPS  •  R  REFRESH  •  ESC  CLOSE"
    readonly property int panelWidth: Theme.panelM
    readonly property int panelHeight: 640
    readonly property string placement: "center"

    signal closeRequested()

    property string query: ""
    property var sockets: []
    property int armedPid: 0

    // ---- apps mode ------------------------------------------------------
    // Running applications, one per process tree (hypr/bin/appprobe), and a
    // one-click shut down (hypr/bin/appquit): windows closed as their close
    // button would, steam via `steam -shutdown`, then a polite SIGTERM to
    // what is left. Only an app that outlives that offers FORCE KILL.
    property string mode: "ports"             // "ports" | "apps"
    property var apps: []
    property var quitState: ({})              // root pid -> "closing" | "running" | "waiting"

    function setMode(m: string): void {
        view.mode = m;
        view.armedPid = 0;
        socketList.currentIndex = 0;
        appList.currentIndex = 0;
        view.probe();
    }

    Process {
        id: appProbe
        command: [Quickshell.env("HOME") + "/.config/hypr/bin/appprobe"]
        stdout: StdioCollector {
            onStreamFinished: {
                const list = [];
                for (const line of text.split("\n")) {
                    if (!line.trim()) continue;
                    try { list.push(JSON.parse(line)); } catch (e) {}
                }
                view.apps = list;
                // Forget the state of apps that are gone.
                const st = {};
                for (const a of list) if (view.quitState[a.root]) st[a.root] = view.quitState[a.root];
                view.quitState = st;
            }
        }
    }
    // Live while the tab is open: a closing app's row follows it out.
    Timer {
        interval: 2000
        running: view.visible && view.mode === "apps"
        repeat: true
        onTriggered: view.probe()
    }

    readonly property var shownApps: {
        const q = view.query.trim().toLowerCase();
        if (q === "") return view.apps;
        return view.apps.filter(a => a.name.toLowerCase().indexOf(q) >= 0 || (a.title || "").toLowerCase().indexOf(q) >= 0);
    }
    readonly property int appsRam: view.apps.reduce((n, a) => n + a.rss_mb, 0)

    function setQuit(root: int, state: string): void {
        const st = Object.assign({}, view.quitState);
        if (state) st[root] = state; else delete st[root];
        view.quitState = st;
    }
    function shutDown(a: var, force: bool): void {
        if (!a || view.quitState[a.root] === "closing") return;
        view.setQuit(a.root, "closing");
        const args = [Quickshell.env("HOME") + "/.config/hypr/bin/appquit", "" + a.root, a.comm];
        if (force) args.push("--force");
        quitProc.createObject(view, { command: args, root: a.root }).running = true;
    }
    function currentApp(): var {
        return appList.currentIndex >= 0 && appList.currentIndex < view.shownApps.length
            ? view.shownApps[appList.currentIndex] : null;
    }
    Component {
        id: quitProc
        Process {
            id: qp
            property int root
            stdout: StdioCollector { id: qout }
            onExited: {
                let st = "";
                try { st = JSON.parse(qout.text).state; } catch (e) {}
                // closed / killed / gone: the row leaves on the next probe.
                view.setQuit(qp.root, st === "running" || st === "unkillable" ? "running" : st === "waiting" ? "waiting" : "");
                view.probe();
                qp.destroy();
            }
        }
    }

    // The deck calls this once per arrival (open or switch); rows Arrive on it.
    property int entry: 0
    function onEntered(): void { view.entry++; }

    function onActivated(): void {
        view.query = "";
        view.armedPid = 0;
        view.probe();
        filterInput.forceActiveFocus();
    }

    function handleKey(event): void {
        if (event.key === Qt.Key_Tab) {
            view.setMode(view.mode === "apps" ? "ports" : "apps");
            event.accepted = true;
            return;
        }
        if (view.mode === "apps" && view.appKey(event)) return;
        if (event.key === Qt.Key_Escape) {
            view.closeRequested();
            event.accepted = true;
        } else if (event.key === Qt.Key_Up) {
            socketList.decrementCurrentIndex();
            event.accepted = true;
        } else if (event.key === Qt.Key_Down) {
            socketList.incrementCurrentIndex();
            event.accepted = true;
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_O) {
            if (socketList.currentIndex >= 0 && socketList.currentIndex < view.shown.length) {
                const s = view.shown[socketList.currentIndex];
                view.openBrowser(s.port, s.bind);
            }
            event.accepted = true;
        } else if (event.key === Qt.Key_K) {
            if (socketList.currentIndex >= 0 && socketList.currentIndex < view.shown.length) {
                const s = view.shown[socketList.currentIndex];
                if (s.pid > 0) view.killPid(s.pid);
            }
            event.accepted = true;
        } else if (event.key === Qt.Key_R) {
            view.probe();
            event.accepted = true;
        }
    }

    // ---- probe process ---------------------------------------------------
    Process {
        id: probeProc
        command: [Quickshell.env("HOME") + "/.config/hypr/bin/portprobe"]
        stdout: StdioCollector {
            onStreamFinished: {
                let list = [];
                for (const line of text.split("\n")) {
                    if (!line.trim()) continue;
                    try {
                        list.push(JSON.parse(line));
                    } catch (e) { /* ignore partial */ }
                }
                view.sockets = list;
            }
        }
    }

    function probe(): void {
        if (view.mode === "apps") {
            if (!appProbe.running) appProbe.running = true;
        } else if (!probeProc.running) {
            probeProc.running = true;
        }
    }

    // Apps-tab keys; true when handled. No letters: they type into the filter,
    // and a filter starting with q must never shut the top app down.
    // Enter shuts down; Shift+Enter forces, and only once FORCE KILL is offered.
    function appKey(event): bool {
        switch (event.key) {
        case Qt.Key_Up: appList.decrementCurrentIndex(); break;
        case Qt.Key_Down: appList.incrementCurrentIndex(); break;
        case Qt.Key_Return: case Qt.Key_Enter: {
            const a = view.currentApp();
            const force = (event.modifiers & Qt.ShiftModifier) && a && view.quitState[a.root] === "running";
            view.shutDown(a, !!force);
            break;
        }
        default: return false;
        }
        event.accepted = true;
        return true;
    }

    readonly property var shown: {
        const q = view.query.trim().toLowerCase();
        if (q === "") return view.sockets;
        return view.sockets.filter(s => {
            return ("" + s.port).indexOf(q) >= 0
                || (s.proc && s.proc.toLowerCase().indexOf(q) >= 0)
                || (s.bind && s.bind.toLowerCase().indexOf(q) >= 0)
                || (s.user && s.user.toLowerCase().indexOf(q) >= 0)
                || (s.container && s.container.toLowerCase().indexOf(q) >= 0);
        });
    }

    readonly property int countPublic: view.sockets.filter(s => s.public).length
    readonly property int countDev: view.sockets.filter(s => s.port >= 1024 && s.port <= 9999).length

    // ---- actions ---------------------------------------------------------
    function openBrowser(port: int, bind: string): void {
        const host = (bind === "0.0.0.0" || bind === "::" || bind === "*") ? "localhost" : bind;
        Quickshell.execDetached(["xdg-open", "http://" + host + ":" + port]);
        view.closeRequested();
    }

    // Whether this row's process is the one armed. armedPid is 0 when nothing
    // is, and a socket with no visible process also has pid 0 -- so pid 0 is
    // never armed (every such row used to light red).
    function armedOn(pid: int): bool { return pid > 0 && view.armedPid === pid; }

    function killPid(pid: int): void {
        if (pid <= 1) return;
        if (view.armedPid !== pid) {
            view.armedPid = pid;
            return;
        }
        Quickshell.execDetached(["kill", "-15", "" + pid]);
        view.armedPid = 0;
        refreshTimer.restart();
    }

    Timer {
        id: refreshTimer
        interval: 400
        repeat: false
        onTriggered: view.probe()
    }

    // ---- Header Component ------------------------------------------------
    property Component headerComponent: Component {
        Row {
            spacing: 8
            DynamicPill {
                label: view.mode === "apps" ? "APPS" : "SOCKETS"
                jp: view.mode === "apps" ? "応用" : "総数"
                value: ("0" + (view.mode === "apps" ? view.shownApps.length : view.shown.length)).slice(-2)
                subValue: view.mode === "apps" ? (view.appsRam / 1024).toFixed(1) + "G RAM"
                        : view.query === "" ? "LISTENING" : "OF " + view.sockets.length
                anchors.verticalCenter: parent.verticalCenter
            }
            DynamicPill {
                label: "PUBLIC"
                jp: "公開"
                value: ("0" + view.countPublic).slice(-2)
                subValue: view.countPublic > 0 ? "EXPOSED" : "SECURE"
                warn: view.countPublic > 0
                anchors.verticalCenter: parent.verticalCenter
            }
            DynamicPill {
                label: "DEV"
                jp: "開発"
                value: ("0" + view.countDev).slice(-2)
                subValue: "LOCAL"
                tint: Theme.accent
                anchors.verticalCenter: parent.verticalCenter
            }
            Btn {
                text: "REFRESH"
                jp: "更新"
                anchors.verticalCenter: parent.verticalCenter
                onClicked: view.probe()
            }
        }
    }

    // ---- Body ------------------------------------------------------------
    Column {
        anchors.fill: parent
        spacing: 12

        Row {
            spacing: Theme.gap
            Btn { text: "PORTS"; jp: "端口"; active: view.mode === "ports"; onClicked: view.setMode("ports") }
            Btn { text: "APPS"; jp: "応用"; active: view.mode === "apps"; onClicked: view.setMode("apps") }
        }

        // Search / Filter row
        Item {
            width: parent.width
            height: Theme.modern ? 38 : 28

            // Modern Cyber: a well filling the bar, the text 12px in (not hung past it:
            // the body clips, and an overhanging well lost its edges).
            Well { anchors.fill: parent; lit: filterInput.activeFocus }

            Text {
                id: caret

                x: Theme.modern ? 12 : 0
                anchors.verticalCenter: parent.verticalCenter
                text: "/"
                color: Theme.accent
                font.family: Theme.fontMono
                font.pixelSize: Theme.szValue
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: caret.right
                anchors.leftMargin: 10
                anchors.right: parent.right
                anchors.rightMargin: Theme.modern ? 12 : 0
                text: view.query === "" ? "FILTER PORT / PROCESS / USER  絞込" : view.query
                color: view.query === "" ? Theme.dim : Theme.text
                font.family: view.query === "" ? Theme.fontDisplay : Theme.fontMono
                font.pixelSize: view.query === "" ? Theme.szBody : Theme.szValue
                font.letterSpacing: view.query === "" ? Theme.trkWide : Theme.trkTight
                font.capitalization: view.query === "" ? Theme.labelCase : Font.MixedCase
                elide: Text.ElideRight
            }

            TextInput {
                id: filterInput
                anchors.fill: parent
                opacity: 0
                focus: true
                text: view.query
                onTextChanged: {
                    view.query = text;
                    view.armedPid = 0;
                    socketList.currentIndex = 0;
                    appList.currentIndex = 0;
                }
                Keys.onEscapePressed: view.closeRequested()
                Keys.onUpPressed: (view.mode === "apps" ? appList : socketList).decrementCurrentIndex()
                Keys.onDownPressed: (view.mode === "apps" ? appList : socketList).incrementCurrentIndex()
                onAccepted: {
                    if (view.mode === "apps") { view.shutDown(view.currentApp(), false); return; }
                    if (socketList.currentIndex >= 0 && socketList.currentIndex < view.shown.length) {
                        const s = view.shown[socketList.currentIndex];
                        view.openBrowser(s.port, s.bind);
                    }
                }
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Tab) {
                        view.setMode(view.mode === "apps" ? "ports" : "apps");
                        event.accepted = true;
                        return;
                    }
                    if (view.mode === "apps") {
                        view.appKey(event);
                        return;
                    }
                    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_O) {
                        if (socketList.currentIndex >= 0 && socketList.currentIndex < view.shown.length) {
                            const s = view.shown[socketList.currentIndex];
                            view.openBrowser(s.port, s.bind);
                        }
                        event.accepted = true;
                    } else if (event.key === Qt.Key_K) {
                        if (socketList.currentIndex >= 0 && socketList.currentIndex < view.shown.length) {
                            const s = view.shown[socketList.currentIndex];
                            if (s.pid > 0) view.killPid(s.pid);
                        }
                        event.accepted = true;
                    } else if (event.key === Qt.Key_R) {
                        view.probe();
                        event.accepted = true;
                    }
                }
            }
        }

        Rectangle { visible: !Theme.modern; width: parent.width; height: 1; color: Theme.edge }

        // Sockets List View
        Item {
            width: parent.width
            // Modern Cyber: what is left under the taller bar (y is the Column's).
            height: Theme.modern ? parent.height - y : parent.height - 82
            clip: true

            // ---- apps ---------------------------------------------------
            ListView {
                id: appList
                anchors.fill: parent
                visible: view.mode === "apps"
                clip: true
                model: view.shownApps
                spacing: 2
                currentIndex: 0
                boundsBehavior: Flickable.StopAtBounds

                delegate: Rectangle {
                    id: appRow
                    required property var modelData
                    required property int index
                    readonly property string st: view.quitState[modelData.root] || ""
                    width: appList.width
                    height: 44
                    radius: Theme.ctlRadius
                    // Modern Cyber: raised when current; still running after a
                    // shut down is an alert edge, lit.
                    color: Theme.modern ? (ListView.isCurrentItem ? Theme.raisedHi : appMouse.containsMouse ? Theme.raised : "transparent")
                         : ListView.isCurrentItem ? Theme.card : (appMouse.containsMouse ? Qt.rgba(Theme.layer2.r, Theme.layer2.g, Theme.layer2.b, 0.3) : "transparent")
                    border.width: Theme.modern ? 0 : 1
                    border.color: appRow.st === "running" ? Theme.alert : (ListView.isCurrentItem ? Theme.edge : "transparent")
                    Glow { edge: true; radius: appRow.radius; color: Theme.alert; on: appRow.st === "running"; spread: 12 }
                    Arrive { target: appRow; index: appRow.index; entry: view.entry }

                    MouseArea {
                        id: appMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: appList.currentIndex = appRow.index
                    }

                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        spacing: 16
                        Column {
                            width: 300
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2
                            Text {
                                width: parent.width
                                elide: Text.ElideRight
                                text: appRow.modelData.name
                                color: appRow.ListView.isCurrentItem ? Theme.accent : Theme.text
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.szValue
                                font.weight: Font.DemiBold
                            }
                            Text {
                                width: parent.width
                                elide: Text.ElideRight
                                visible: text !== ""
                                text: appRow.modelData.title || ""
                                color: Theme.dim
                                font.family: Theme.fontDisplay
                                font.pixelSize: Theme.szMicro
                            }
                        }
                        Readout { label: "RAM"; value: appRow.modelData.rss_mb >= 1024 ? (appRow.modelData.rss_mb / 1024).toFixed(1) + "G" : appRow.modelData.rss_mb + "M" }
                        Readout { label: "PROCS"; value: "" + appRow.modelData.procs }
                        Readout { label: "WIN"; value: "" + appRow.modelData.windows }
                    }

                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        spacing: 12
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: text !== ""
                            text: appRow.st === "closing" ? "CLOSING…"
                                : appRow.st === "running" ? "STILL RUNNING"
                                : appRow.st === "waiting" ? "A DIALOG IS OPEN — ANSWER IT" : ""
                            color: appRow.st === "closing" ? Theme.dim : Theme.warn
                            font.family: Theme.fontDisplay
                            font.pixelSize: Theme.szMicro
                            font.letterSpacing: Theme.trkLabel
                            font.capitalization: Theme.labelCase
                        }
                        Btn {
                            width: 132
                            text: appRow.st === "running" ? "FORCE KILL" : "SHUT DOWN"
                            jp: appRow.st === "running" ? "強制" : "終了"
                            tint: appRow.st === "running" ? Theme.alert : Theme.accent
                            active: appRow.st === "running"
                            enabled: appRow.st !== "closing"
                            onClicked: view.shutDown(appRow.modelData, appRow.st === "running")
                        }
                    }
                }

                Text {
                    anchors.centerIn: parent
                    visible: appList.count === 0
                    text: view.query === "" ? "NO APPLICATIONS RUNNING" : "NO APP MATCHES"
                    color: Theme.dim
                    font.family: Theme.fontDisplay
                    font.pixelSize: Theme.szBody
                    font.letterSpacing: Theme.trkWide
                    font.capitalization: Theme.labelCase
                }
            }

            ListView {
                id: socketList
                visible: view.mode === "ports"
                anchors.fill: parent
                clip: true
                model: view.shown
                spacing: 2
                highlightFollowsCurrentItem: true
                currentIndex: 0
                boundsBehavior: Flickable.StopAtBounds

                delegate: Rectangle {
                    id: row
                    readonly property var itemData: modelData
                    readonly property int rowIndex: index
                    width: socketList.width
                    height: 36
                    radius: Theme.ctlRadius
                    color: Theme.modern ? (ListView.isCurrentItem ? Theme.raisedHi : rowMouse.containsMouse ? Theme.raised : "transparent")
                         : ListView.isCurrentItem ? Theme.card : (rowMouse.containsMouse ? Qt.rgba(Theme.layer2.r, Theme.layer2.g, Theme.layer2.b, 0.3) : "transparent")
                    border.width: Theme.modern ? 0 : 1
                    border.color: view.armedOn(modelData.pid) ? Theme.alert : (ListView.isCurrentItem ? Theme.edge : "transparent")
                    Glow { edge: true; radius: row.radius; color: Theme.alert; on: view.armedOn(row.itemData.pid); spread: 12 }
                    Arrive { target: row; index: row.rowIndex; entry: view.entry }

                    // Top specular hairline catch
                    Rectangle {
                        anchors { top: parent.top; left: parent.left; right: parent.right }
                        anchors.leftMargin: 1; anchors.rightMargin: 1
                        height: 1
                        visible: row.ListView.isCurrentItem && !Theme.modern
                        color: Theme.accentEdge
                    }

                    MouseArea {
                        id: rowMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: socketList.currentIndex = index
                        onDoubleClicked: view.openBrowser(modelData.port, modelData.bind)
                    }

                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        spacing: 12

                        // Proto Badge
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 38
                            height: 18
                            radius: Theme.modern ? 4 : 0
                            color: modelData.proto === "tcp" ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.18) : Qt.rgba(Theme.dim.r, Theme.dim.g, Theme.dim.b, 0.18)
                            border.width: Theme.modern ? 0 : 1
                            border.color: modelData.proto === "tcp" ? Theme.accent : Theme.dim

                            Text {
                                anchors.centerIn: parent
                                text: modelData.proto.toUpperCase()
                                color: modelData.proto === "tcp" ? Theme.accent : Theme.dim
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.szMicro
                                font.weight: Font.Bold
                            }
                        }

                        // Port
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 64
                            text: "" + modelData.port
                            color: ListView.isCurrentItem ? Theme.accent : Theme.text
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.szValue
                            font.weight: Font.DemiBold
                        }

                        // Binding
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 92
                            height: 18
                            radius: Theme.modern ? 4 : 0
                            color: modelData.public ? Qt.rgba(Theme.warn.r, Theme.warn.g, Theme.warn.b, 0.18) : "transparent"
                            border.width: modelData.public && !Theme.modern ? 1 : 0
                            border.color: Theme.warn

                            Text {
                                anchors.centerIn: parent
                                text: modelData.public ? "PUBLIC " + modelData.bind : modelData.bind
                                color: modelData.public ? Theme.warn : Theme.dim
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.szMicro
                            }
                        }

                        // Process Name
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 140
                            text: modelData.proc
                            color: Theme.text
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.szBody
                            elide: Text.ElideRight
                        }

                        // PID
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 70
                            text: modelData.pid > 0 ? "PID " + modelData.pid : "--"
                            color: view.armedOn(modelData.pid) ? Theme.alert : Theme.dim
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.szMicro
                            font.weight: view.armedOn(modelData.pid) ? Font.Bold : Font.Normal
                        }

                        // Container Badge if present
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: modelData.container !== ""
                            width: cText.implicitWidth + 8
                            height: 18
                            radius: Theme.modern ? 4 : 0
                            color: Theme.modern ? Qt.rgba(Theme.accent2.r, Theme.accent2.g, Theme.accent2.b, 0.18) : Theme.layer3
                            border.width: Theme.modern ? 0 : 1
                            border.color: Theme.accent2

                            Text {
                                id: cText
                                anchors.centerIn: parent
                                text: modelData.container
                                color: Theme.accent2
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.szMicro
                            }
                        }

                        // User / Owner
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.user
                            color: Theme.dim
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.szMicro
                        }
                    }

                    // Action Hint / Armed status
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        visible: ListView.isCurrentItem
                        text: view.armedOn(modelData.pid)
                            ? "PRESS K TO KILL"
                            : (modelData.pid > 0 ? "[K] KILL  •  [ENTER] HTTP" : "[ENTER] HTTP")
                        color: view.armedOn(modelData.pid) ? Theme.alert : Theme.accent2
                        font.family: Theme.fontDisplay
                        font.pixelSize: Theme.szMicro
                        font.letterSpacing: Theme.trkLabel
                        font.capitalization: Theme.labelCase
                    }
                }
            }
        }
    }
}
