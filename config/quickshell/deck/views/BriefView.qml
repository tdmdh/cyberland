import QtQuick
import Quickshell
import Quickshell.Io
import "./common"

// The boot briefing (hypr/bin/brief):
// Constellation layout with the Cortex Neural Briefing as an elevated floating flat
// card in the center, flanked by the 7-day Workspace Velocity matrix on the left
// and the Intel & Threat Radar on the right.
//
// Edge to edge and bare: no ruler, no conduit. The cached briefing comes back
// on reopen; the first open of a boot writes a fresh one (the script decides).
Item {
    id: view
    anchors.fill: parent

    readonly property string panelTitle: "BRIEF"
    readonly property string panelJp: "報告"
    readonly property string panelHint: "↑ ↓ / J K  SELECT  •  ENTER  ACT / OPEN  •  SPACE  ASK CORTEX  •  R  REWRITE  •  ESC  CLOSE"
    readonly property bool bare: true
    readonly property bool edge: true
    readonly property string scrimMode: "dim"

    signal closeRequested()

    readonly property string bin: Quickshell.env("HOME") + "/.config/hypr/bin/"

    property var field: null
    property var news: ({ items: [], offline: false })
    property string raw: ""          // the briefing, as Cortex writes it
    property string at: ""
    property string model: ""
    property bool stale: false
    property string error: ""
    property bool writing: false
    property int cur: -1             // the focused line index
    property string hoverKey: ""     // temporary focus key from mouse hover

    property int entry: 0
    function onEntered(): void { view.entry++; }

    // SPACE: one question to the `brief` session; the answer is displayed in
    // a non-destructive conversation drawer without wiping the briefing.
    property bool asking: false
    property string question: ""
    property string answer: ""
    property bool answering: false

    // "[cortex] 14 files uncommitted" -> { tag, text, key, category }
    function parse(s) {
        return s.split("\n").map(l => l.trim()).filter(l => l !== "").map(l => {
            const m = /^\[([^\]]+)\]\s*(.*)$/.exec(l);
            if (!m) return { tag: "", text: l, key: "", category: "NOTE" };
            const fullTag = m[1].trim();
            const tagLower = fullTag.toLowerCase();

            // Handle potential structured prefix like [CRITICAL:news:26] or [RESUME:noname]
            let cat = "";
            let baseTag = tagLower;
            if (tagLower.includes(":")) {
                const parts = tagLower.split(":");
                const p0 = parts[0];
                if (p0 === "critical" || p0 === "alert" || p0 === "resume" || p0 === "stalled" || p0 === "radar" || p0 === "vitals") {
                    cat = p0.toUpperCase();
                    baseTag = parts.slice(1).join(":");
                }
            }

            const n = /^news:\s*(\d+)$/.exec(baseTag);
            const key = n ? "n:" + n[1] : baseTag === "activity" ? "activity" : view.project("p:" + baseTag) ? "p:" + baseTag : "";

            // Auto-classify category if not explicitly given
            if (!cat) {
                const txt = m[2].toLowerCase();
                if (key.startsWith("n:")) {
                    if (txt.includes("remote code execution") || txt.includes("manual intervention") ||
                        txt.includes("vulnerability") || txt.includes("malicious") || txt.includes("incident") ||
                        txt.includes("exploit") || (view.newsItem(key) && view.newsItem(key).label === "ARCH")) {
                        cat = "ALERT";
                    } else {
                        cat = "INTEL";
                    }
                } else if (key.startsWith("p:")) {
                    const p = view.project(key);
                    if (p && p.dirty > 0) cat = "RESUME";
                    else if (txt.includes("stalled") || txt.includes("untouched") || txt.includes("last commit")) cat = "STALLED";
                    else cat = "RESUME";
                } else if (key === "activity") {
                    cat = "VITALS";
                } else {
                    cat = "NOTE";
                }
            }

            return { tag: fullTag, text: m[2], key: key, category: cat };
        });
    }

    readonly property var lines: view.parse(view.raw)
    readonly property var lit: {
        const s = {};
        for (const l of view.lines) if (l.key) s[l.key] = true;
        return s;
    }

    readonly property string focusKey: {
        if (view.hoverKey !== "") return view.hoverKey;
        if (view.cur >= 0 && view.cur < view.lines.length) return view.lines[view.cur].key;
        return "";
    }

    function project(key) {
        if (!view.field) return null;
        return view.field.projects.find(p => "p:" + p.id.toLowerCase() === key) || null;
    }
    function newsItem(key) {
        return view.news.items.find(i => "n:" + i.id === key) || null;
    }
    function glow(key) {
        if (!key) return 0;
        return key === view.focusKey ? 2 : view.lit[key] ? 1 : 0;
    }

    function categoryColor(cat) {
        if (cat === "ALERT" || cat === "CRITICAL") return Theme.alert;
        if (cat === "RESUME") return Theme.accent;
        if (cat === "STALLED") return Theme.warn;
        if (cat === "VITALS") return Theme.accent2;
        return Theme.dim;
    }

    function categoryBg(cat) {
        const c = view.categoryColor(cat);
        return Qt.rgba(c.r, c.g, c.b, 0.14);
    }

    readonly property var lanes: {
        if (!view.field) return [];
        const out = view.field.projects.map(p => ({
            key: "p:" + p.id.toLowerCase(),
            label: p.id,
            days: p.days,
            path: p.path,
            dirty: p.dirty,
            note: p.dirty ? p.dirty + "±" : ""
        }));
        for (const t of view.field.tracks)
            out.push({
                key: "activity",
                label: t.label.toLowerCase(),
                days: t.days,
                note: t.unit.toLowerCase(),
                track: true
            });
        return out;
    }

    readonly property var feeds: {
        const seen = [];
        for (const i of view.news.items) if (seen.indexOf(i.label) < 0) seen.push(i.label);
        return seen;
    }

    function dayLabel(d) {
        return ["SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"][new Date(d + "T12:00:00").getDay()] + " " + d.slice(8);
    }

    function shortDayLabel(d) {
        return ["SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"][new Date(d + "T12:00:00").getDay()];
    }

    // ---- running ----------------------------------------------------------
    function run(force) {
        if (gen.running) return;
        view.raw = ""; view.error = ""; view.stale = false; view.cur = -1;
        view.writing = true;
        gen.command = [view.bin + "brief"].concat(force ? ["--force"] : []);
        gen.running = true;
    }

    function chunk(line) {
        let c;
        try { c = JSON.parse(line); } catch (e) { return; }
        if (c.type === "field") view.field = c;
        else if (c.type === "news") view.news = c;
        else if (c.type === "token") view.raw += c.content || "";
        else if (c.type === "error") view.error = c.error || "";
        else if (c.type === "brief") {
            view.raw = c.text; view.at = c.at; view.model = c.model;
            view.stale = c.stale; view.error = c.error; view.writing = false;
        }
    }

    function act(l) {
        if (!l || !l.key) return;
        if (l.key.startsWith("n:")) {
            const it = view.newsItem(l.key);
            if (!it || !/^https?:\/\//.test(it.link)) return;
            Qt.openUrlExternally(it.link);
        } else if (l.key.startsWith("p:")) {
            const p = view.project(l.key);
            if (!p) return;
            Prefs.terminal([], p.path);
        } else {
            Quickshell.execDetached([view.bin + "qs-do", "almanac", "today"]);
        }
        view.closeRequested();
    }

    function ask() {
        if (gen.running || view.answering) return;
        view.asking = true;
        askInput.text = "";
        askInput.forceActiveFocus();
    }

    function send(q) {
        view.asking = false;
        if (q.trim() === "") return;
        view.question = q.trim();
        view.answer = "";
        view.answering = true;
        askProc.command = [view.bin + "cortex", "prompt", "--raw", "--no-tools", "-s", "brief", view.question];
        askProc.running = true;
    }

    function unask() {
        askProc.running = false;
        view.asking = false; view.answering = false;
        view.question = ""; view.answer = "";
    }

    function onActivated(): void {
        view.unask();
        title.trigger();
        if (!view.field && !gen.running) view.run(false);
    }

    function handleKey(event): void {
        const k = event.key;
        if (view.asking) {
            if (k === Qt.Key_Escape) {
                view.asking = false;
                event.accepted = true;
            }
            return;
        }
        if (k === Qt.Key_Escape) {
            if (view.answer !== "" || view.answering) {
                view.unask();
                event.accepted = true;
            } else {
                view.closeRequested();
                event.accepted = true;
            }
        } else if (k === Qt.Key_Down || k === Qt.Key_J) {
            view.cur = Math.min(view.lines.length - 1, view.cur + 1);
            event.accepted = true;
        } else if (k === Qt.Key_Up || k === Qt.Key_K) {
            view.cur = Math.max(0, view.cur - 1);
            event.accepted = true;
        } else if (k === Qt.Key_Return || k === Qt.Key_Enter) {
            if (view.cur >= 0 && view.cur < view.lines.length) {
                view.act(view.lines[view.cur]);
            }
            event.accepted = true;
        } else if (k === Qt.Key_Space) {
            view.ask();
            event.accepted = true;
        } else if (k === Qt.Key_R) {
            view.unask();
            view.run(true);
            event.accepted = true;
        }
    }

    Process {
        id: gen
        stdout: SplitParser { onRead: data => view.chunk(data) }
        onExited: code => {
            if (view.writing && code !== 0 && !view.error) view.error = "brief exited " + code;
            view.writing = false;
        }
    }

    Process {
        id: askProc
        stdout: SplitParser {
            onRead: data => {
                let c;
                try { c = JSON.parse(data); } catch (e) { return; }
                if (c.type === "token") view.answer += c.content || "";
                else if (c.type === "error") view.answer += "\n" + c.error;
            }
        }
        onExited: view.answering = false
    }

    Process {
        id: newsProc
        command: [view.bin + "brief", "--news"]
        stdout: SplitParser {
            onRead: data => {
                try { const c = JSON.parse(data); if (!c.offline) view.news = c; } catch (e) {}
            }
        }
    }
    Timer {
        interval: 60000
        repeat: true
        running: view.visible && view.news.offline && !gen.running
        onTriggered: newsProc.running = true
    }

    // Dismiss when clicking outside the floating cards
    MouseArea {
        anchors.fill: parent
        onClicked: view.closeRequested()
    }

    // ---- TOP HORIZON: TITLE & STATUS RIBBON ---------------------------------
    Item {
        id: topBar
        x: Theme.bay
        y: Theme.bay - 12
        width: view.width - Theme.bay * 2
        height: 38

        Row {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.gutter

            GlitchText {
                id: title
                text: view.panelTitle
                jp: view.panelJp
                color: Theme.text
                jpColor: Theme.accent
                fontFamily: Theme.fontTitle
                pixelSize: Theme.szLead
                letterSpacing: Theme.trkTitle
                weight: Theme.modern ? Font.Normal : Font.DemiBold
            }

            Rectangle {
                width: 1; height: 18
                color: Theme.line2
                anchors.verticalCenter: parent.verticalCenter
                visible: !Theme.modern
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: view.field ? "WINDOW: " + view.field.window.map(d => view.dayLabel(d)).join("  →  ") : ""
                color: Theme.dim
                font { family: Theme.fontMono; pixelSize: Theme.szBody; letterSpacing: Theme.trkTight }
            }
        }

        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.pad

            Rectangle {
                height: 26
                width: statusRow.implicitWidth + 20
                radius: Theme.ctlRadius
                color: view.stale || (view.error && !view.writing) ? Qt.rgba(Theme.warn.r, Theme.warn.g, Theme.warn.b, 0.12)
                     : Theme.modern ? Theme.raised : Qt.rgba(Theme.layer2.r, Theme.layer2.g, Theme.layer2.b, 0.5)
                border.width: Theme.modern ? 0 : 1
                border.color: view.stale ? Theme.warn : Theme.edge

                Row {
                    id: statusRow
                    anchors.centerIn: parent
                    spacing: 6
                    Rectangle {
                        width: 6; height: 6; radius: 3
                        anchors.verticalCenter: parent.verticalCenter
                        color: view.writing ? Theme.accent : view.stale ? Theme.warn : view.error ? Theme.alert : Theme.accent
                        SequentialAnimation on opacity {
                            running: view.writing
                            loops: Animation.Infinite
                            NumberAnimation { to: 0.2; duration: 400 }
                            NumberAnimation { to: 1.0; duration: 400 }
                        }
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: view.writing ? "CORTEX WRITING ▍"
                            : view.stale ? "STALE · " + view.at.replace("T", " ")
                            : view.error ? view.error
                            : view.at ? view.at.replace("T", " ") + " · " + view.model : "STANDBY"
                        color: view.stale ? Theme.warn : view.error ? Theme.alert : Theme.dim
                        font { family: Theme.fontMono; pixelSize: Theme.szMicro; letterSpacing: Theme.trkTight }
                    }
                }
            }

            Rectangle {
                height: 26
                width: 32
                radius: Theme.ctlRadius
                color: Theme.modern ? (refreshMa.containsMouse ? Theme.raisedHi : Theme.raised)
                                    : (refreshMa.containsMouse ? Theme.cardHover : Theme.card)
                border.width: Theme.modern ? 0 : 1
                border.color: refreshMa.containsMouse ? Theme.accentEdge : Theme.edge

                Text {
                    anchors.centerIn: parent
                    text: "R"
                    color: refreshMa.containsMouse ? Theme.accent : Theme.dim
                    font { family: Theme.fontMono; pixelSize: Theme.szMicro; weight: Font.Bold }
                }

                MouseArea {
                    id: refreshMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { view.unask(); view.run(true); }
                }
            }
        }
    }

    // ---- CARDS CONSTELLATION AREA -------------------------------------------
    Item {
        id: cardsArea
        x: Theme.bay
        y: Theme.bay * 2
        width: view.width - Theme.bay * 2
        height: view.height - y - Theme.bay - 32

        readonly property int totalW: cardsArea.width
        readonly property int centerW: Math.max(680, Math.min(940, Math.round(totalW * 0.44)))
        readonly property int outerW: Math.max(300, Math.round((totalW - centerW - Theme.gutter * 2) / 2))

        // =====================================================================
        // CARD 1: LEFT SATELLITE (WORKSPACE & 7-DAY VELOCITY MATRIX)
        // =====================================================================
        Rectangle {
            id: leftCard
            x: 0
            y: 0
            width: cardsArea.outerW
            height: cardsArea.height
            color: Theme.modern ? Theme.slab : Qt.rgba(Theme.layer1.r, Theme.layer1.g, Theme.layer1.b, 0.88)
            radius: Theme.radius
            border.width: Theme.modern ? 0 : 1
            border.color: Theme.edge
            clip: true

            Corners {
                anchors.fill: parent
                stroke: Theme.line
                visible: !Theme.modern
            }

            MouseArea { anchors.fill: parent } // Consume clicks so deck does not close

            Column {
                anchors.fill: parent
                anchors.margins: Theme.pad
                spacing: Theme.pad

                // Card Header
                Row {
                    width: parent.width
                    Tag {
                        label: "WORKSPACE"
                        jp: "作業領域"
                        size: Theme.szBody
                    }
                    Item { width: parent.width - 240; height: 1 }
                    Text {
                        text: "7-DAY VELOCITY"
                        color: Theme.dim
                        anchors.verticalCenter: parent.verticalCenter
                        font { family: Theme.fontMono; pixelSize: Theme.szMicro; letterSpacing: Theme.trkLabel }
                    }
                }

                // 7-Day Day Column Headers
                Item {
                    width: parent.width
                    height: 18

                    Item {
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        width: 140
                        height: parent.height

                        Row {
                            anchors.fill: parent
                            Repeater {
                                model: view.field ? view.field.days : []
                                Item {
                                    required property string modelData
                                    width: 20
                                    height: parent.height
                                    Text {
                                        anchors.centerIn: parent
                                        text: view.shortDayLabel(modelData).slice(0, 1)
                                        color: modelData === view.field.today ? Theme.accent : Theme.faint
                                        font { family: Theme.fontMono; pixelSize: Theme.szMicro; weight: modelData === view.field.today ? Font.Bold : Font.Normal }
                                    }
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    width: parent.width; height: 1
                    color: Theme.line2
                }

                // Projects List
                Flickable {
                    id: projectsFlick
                    width: parent.width
                    height: leftCard.height - 130
                    contentHeight: projectCol.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    Column {
                        id: projectCol
                        width: parent.width
                        spacing: 4

                        Repeater {
                            model: view.lanes
                            Rectangle {
                                id: laneRow
                                required property var modelData
                                required property int index
                                readonly property int st: view.glow(modelData.key)
                                readonly property real max: Math.max(1, ...(view.field ? view.field.days.map(d => modelData.days[d] || 0) : [1]))

                                width: projectCol.width
                                height: 38
                                radius: Theme.ctlRadius
                                color: st === 2 ? Theme.accentWash
                                     : st === 1 ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.05)
                                     : pMa.containsMouse ? Theme.raised
                                     : "transparent"
                                border.width: st === 2 ? 1 : 0
                                border.color: Theme.accentEdge

                                Row {
                                    anchors.left: parent.left
                                    anchors.leftMargin: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 6
                                    width: parent.width - 150

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: laneRow.modelData.label
                                        elide: Text.ElideRight
                                        width: Math.min(implicitWidth, parent.width - 40)
                                        color: laneRow.st === 2 ? Theme.accent : laneRow.st === 1 ? Theme.text : Theme.dim
                                        font { family: Theme.fontMono; pixelSize: Theme.szBody; weight: laneRow.st ? Font.DemiBold : Font.Normal }
                                    }

                                    // Dirty pill badge
                                    Rectangle {
                                        visible: !!laneRow.modelData.dirty
                                        anchors.verticalCenter: parent.verticalCenter
                                        height: 16
                                        width: dirtyTxt.implicitWidth + 8
                                        radius: Theme.ctlRadius
                                        color: Qt.rgba(Theme.warn.r, Theme.warn.g, Theme.warn.b, 0.18)
                                        border.width: 1
                                        border.color: Theme.warn

                                        Text {
                                            id: dirtyTxt
                                            anchors.centerIn: parent
                                            text: (laneRow.modelData.dirty || 0) + "±"
                                            color: Theme.warn
                                            font { family: Theme.fontMono; pixelSize: Theme.szMicro; weight: Font.Bold }
                                        }
                                    }
                                }

                                // 7 Sparkline Bars
                                Item {
                                    anchors.right: parent.right
                                    anchors.rightMargin: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 140
                                    height: 26

                                    Row {
                                        anchors.fill: parent
                                        spacing: 4
                                        Repeater {
                                            model: view.field ? view.field.days : []
                                            Item {
                                                required property string modelData
                                                required property int index
                                                readonly property real v: laneRow.modelData.days[modelData] || 0
                                                width: 16
                                                height: 26

                                                Rectangle {
                                                    anchors.bottom: parent.bottom
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    width: 12
                                                    height: v > 0 ? Math.max(3, Math.round(v / laneRow.max * 22)) : 1
                                                    radius: 1
                                                    color: laneRow.st === 2 ? Theme.accent
                                                         : laneRow.st === 1 ? Theme.accent
                                                         : v > 0 ? Theme.text : Theme.line2
                                                    opacity: modelData === (view.field ? view.field.today : "") ? 1.0 : 0.75
                                                }
                                            }
                                        }
                                    }
                                }

                                MouseArea {
                                    id: pMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onEntered: view.hoverKey = laneRow.modelData.key
                                    onExited: if (view.hoverKey === laneRow.modelData.key) view.hoverKey = ""
                                    onClicked: {
                                        if (laneRow.modelData.path) Prefs.terminal([], laneRow.modelData.path);
                                        else Quickshell.execDetached([view.bin + "qs-do", "almanac", "today"]);
                                        view.closeRequested();
                                    }
                                }
                            }
                        }
                    }
                }

                // Bottom Vitals / Summary
                Rectangle {
                    width: parent.width; height: 1
                    color: Theme.line2
                }

                Text {
                    text: "CLICK PROJECT TO LAUNCH TERMINAL"
                    color: Theme.faint
                    font { family: Theme.fontMono; pixelSize: Theme.szMicro; letterSpacing: Theme.trkLabel }
                }
            }
        }

        // =====================================================================
        // CARD 2: CENTER CORE (CORTEX NEURAL BRIEFING)
        // =====================================================================
        Rectangle {
            id: centerCard
            x: cardsArea.outerW + Theme.gutter
            width: cardsArea.centerW
            height: Math.min(cardsArea.height, centerCardContent.implicitHeight + Theme.pad * 3)
            anchors.verticalCenter: parent.verticalCenter
            color: Theme.modern ? Theme.slab : Qt.rgba(Theme.layer1.r, Theme.layer1.g, Theme.layer1.b, 0.94)
            radius: Theme.radius
            border.width: 1
            border.color: view.cur >= 0 ? Theme.accentEdge : Theme.edge
            clip: true

            Corners {
                anchors.fill: parent
                stroke: Theme.accent
                visible: !Theme.modern
            }

            Behavior on height {
                NumberAnimation { duration: Theme.morphMs; easing.type: Easing.OutCubic }
            }

            MouseArea { anchors.fill: parent } // Consume clicks

            Column {
                id: centerCardContent
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: Theme.gutter
                spacing: Theme.pad

                // Header
                Row {
                    width: parent.width
                    Tag {
                        label: "CORTEX BRIEFING"
                        jp: "神経報告"
                        size: Theme.szLead
                    }
                    Item { width: parent.width - 280; height: 1 }
                    Rectangle {
                        height: 22
                        width: modelText.implicitWidth + 16
                        radius: Theme.ctlRadius
                        color: Theme.raised
                        border.width: Theme.modern ? 0 : 1
                        border.color: Theme.edge
                        anchors.verticalCenter: parent.verticalCenter
                        Text {
                            id: modelText
                            anchors.centerIn: parent
                            text: view.model ? view.model : "CORTEX"
                            color: Theme.accent
                            font { family: Theme.fontMono; pixelSize: Theme.szMicro; letterSpacing: Theme.trkLabel }
                        }
                    }
                }

                Rectangle {
                    width: parent.width; height: 1
                    color: Theme.line2
                }

                // The Briefing Lines
                Column {
                    width: parent.width
                    spacing: 6

                    Repeater {
                        model: view.lines
                        Rectangle {
                            id: lineRow
                            required property var modelData
                            required property int index
                            readonly property bool focused: index === view.cur
                            readonly property color catCol: view.categoryColor(modelData.category)
                            readonly property color catBg: view.categoryBg(modelData.category)

                            width: parent.width
                            height: Math.max(34, lineText.implicitHeight + 14)
                            radius: Theme.ctlRadius
                            color: focused ? (Theme.modern ? Theme.raisedHi : Theme.cardActive)
                                 : rowMa.containsMouse ? Theme.raised
                                 : "transparent"
                            border.width: focused ? 1 : 0
                            border.color: catCol

                            // Left focus rail indicator
                            Rectangle {
                                anchors.left: parent.left
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                width: 3
                                radius: 1
                                color: lineRow.catCol
                                visible: lineRow.focused
                            }

                            Row {
                                anchors.fill: parent
                                anchors.leftMargin: lineRow.focused ? 10 : 8
                                anchors.rightMargin: 8
                                spacing: Theme.pad

                                // Category Pill
                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 68
                                    height: 20
                                    radius: Theme.ctlRadius
                                    color: lineRow.catBg
                                    border.width: 1
                                    border.color: lineRow.catCol

                                    Text {
                                        anchors.centerIn: parent
                                        text: lineRow.modelData.category
                                        color: lineRow.catCol
                                        font { family: Theme.fontMono; pixelSize: Theme.szMicro; weight: Font.Bold; letterSpacing: Theme.trkLabel }
                                    }
                                }

                                // Entity Tag
                                Text {
                                    anchors.baseline: lineText.baseline
                                    width: 100
                                    elide: Text.ElideRight
                                    text: lineRow.modelData.tag ? lineRow.modelData.tag.toUpperCase() : ""
                                    color: lineRow.modelData.key ? Theme.accent : Theme.dim
                                    font { family: Theme.fontMono; pixelSize: Theme.szMicro; letterSpacing: Theme.trkLabel }
                                }

                                // Briefing Statement
                                Text {
                                    id: lineText
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width - 200
                                    wrapMode: Text.Wrap
                                    textFormat: Text.PlainText
                                    text: lineRow.modelData.text
                                    color: lineRow.focused ? Theme.text : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.88)
                                    font { family: Theme.fontDisplay; pixelSize: Theme.szValue }
                                }
                            }

                            MouseArea {
                                id: rowMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: view.hoverKey = lineRow.modelData.key
                                onExited: if (view.hoverKey === lineRow.modelData.key) view.hoverKey = ""
                                onClicked: view.cur = lineRow.index
                                onDoubleClicked: view.act(lineRow.modelData)
                            }
                        }
                    }

                    // Empty / Generating state
                    Item {
                        width: parent.width
                        height: 48
                        visible: view.lines.length === 0
                        Text {
                            anchors.centerIn: parent
                            text: view.writing ? "▍ CORTEX WRITING BRIEFING..." : view.error ? "NO BRIEFING · " + view.error : "NO BRIEFING AVAILABLE"
                            color: view.writing ? Theme.accent : Theme.warn
                            font { family: Theme.fontMono; pixelSize: Theme.szValue }
                        }
                    }
                }

                // Non-Destructive Conversation Drawer ("Ask Cortex")
                Column {
                    width: parent.width
                    spacing: 8
                    visible: view.question !== "" || view.answering || view.asking

                    Rectangle {
                        width: parent.width; height: 1
                        color: Theme.line2
                    }

                    // User Question
                    Row {
                        width: parent.width
                        spacing: 8
                        visible: view.question !== ""
                        Text {
                            text: "YOU ›"
                            color: Theme.accent
                            font { family: Theme.fontMono; pixelSize: Theme.szBody; weight: Font.Bold }
                        }
                        Text {
                            width: parent.width - 60
                            wrapMode: Text.Wrap
                            textFormat: Text.PlainText
                            text: view.question
                            color: Theme.text
                            font { family: Theme.fontDisplay; pixelSize: Theme.szBody }
                        }
                    }

                    // Cortex Streamed Answer
                    Row {
                        width: parent.width
                        spacing: 8
                        visible: view.question !== ""
                        Text {
                            text: "CORTEX ›"
                            color: Theme.accent2
                            font { family: Theme.fontMono; pixelSize: Theme.szBody; weight: Font.Bold }
                        }
                        Text {
                            width: parent.width - 80
                            wrapMode: Text.Wrap
                            textFormat: Text.PlainText
                            text: view.answer + (view.answering ? " ▍" : "")
                            color: Theme.text
                            font { family: Theme.fontDisplay; pixelSize: Theme.szValue }
                        }
                    }

                    // Inline Ask Input
                    Row {
                        width: parent.width
                        spacing: Theme.pad
                        visible: view.asking

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "ASK CORTEX ›"
                            color: Theme.accent
                            font { family: Theme.fontMono; pixelSize: Theme.szValue; weight: Font.Bold }
                        }

                        Item {
                            width: parent.width - 130
                            height: 32

                            Well {
                                anchors.fill: parent
                                lit: askInput.activeFocus
                            }

                            TextInput {
                                id: askInput
                                anchors.fill: parent
                                anchors.margins: 6
                                color: Theme.text
                                selectionColor: Theme.accentDim
                                font { family: Theme.fontMono; pixelSize: Theme.szBody }
                                Keys.onEscapePressed: e => { view.asking = false; e.accepted = true; }
                                Keys.onReturnPressed: view.send(text)
                                Keys.onEnterPressed: view.send(text)
                            }
                        }
                    }
                }

                // Center Card Key Hints Footer
                Text {
                    text: view.asking ? "ESC  CANCEL QUESTION  •  ENTER  SUBMIT"
                        : view.answering || view.answer !== "" ? "ESC  CLEAR ANSWER  •  SPACE  ASK AGAIN"
                        : "↑ ↓ / J K  STEP  •  ENTER  OPEN  •  SPACE  ASK CORTEX  •  R  REWRITE  •  ESC  CLOSE"
                    color: Theme.faint
                    font { family: Theme.fontMono; pixelSize: Theme.szMicro; letterSpacing: Theme.trkLabel; capitalization: Theme.labelCase }
                }
            }
        }

        // =====================================================================
        // CARD 3: RIGHT SATELLITE (INTEL & THREAT RADAR)
        // =====================================================================
        Rectangle {
            id: rightCard
            x: cardsArea.outerW + cardsArea.centerW + Theme.gutter * 2
            y: 0
            width: cardsArea.outerW
            height: cardsArea.height
            color: Theme.modern ? Theme.slab : Qt.rgba(Theme.layer1.r, Theme.layer1.g, Theme.layer1.b, 0.88)
            radius: Theme.radius
            border.width: Theme.modern ? 0 : 1
            border.color: Theme.edge
            clip: true

            Corners {
                anchors.fill: parent
                stroke: Theme.line
                visible: !Theme.modern
            }

            MouseArea { anchors.fill: parent } // Consume clicks

            Column {
                anchors.fill: parent
                anchors.margins: Theme.pad
                spacing: Theme.pad

                // Card Header
                Row {
                    width: parent.width
                    Tag {
                        label: "INTEL RADAR"
                        jp: "情報レーダー"
                        size: Theme.szBody
                    }
                    Item { width: parent.width - 240; height: 1 }
                    Text {
                        text: view.news.offline ? "OFFLINE · RETRYING" : view.news.items.length + " DISPATCHES"
                        color: view.news.offline ? Theme.warn : Theme.dim
                        anchors.verticalCenter: parent.verticalCenter
                        font { family: Theme.fontMono; pixelSize: Theme.szMicro; letterSpacing: Theme.trkLabel }
                    }
                }

                Rectangle {
                    width: parent.width; height: 1
                    color: Theme.line2
                }

                // News Feeds List
                Flickable {
                    id: newsFlick
                    width: parent.width
                    height: rightCard.height - 80
                    contentHeight: feedsCol.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    Column {
                        id: feedsCol
                        width: parent.width
                        spacing: Theme.pad

                        Repeater {
                            model: view.feeds
                            Column {
                                id: feedBlock
                                required property string modelData
                                width: feedsCol.width
                                spacing: 4

                                // Feed Section Header
                                Row {
                                    spacing: 6
                                    Rectangle {
                                        height: 18
                                        width: feedLabel.implicitWidth + 12
                                        radius: Theme.ctlRadius
                                        color: feedBlock.modelData === "ARCH" ? Qt.rgba(Theme.alert.r, Theme.alert.g, Theme.alert.b, 0.16)
                                             : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.10)
                                        border.width: 1
                                        border.color: feedBlock.modelData === "ARCH" ? Theme.alert : Theme.accentEdge

                                        Text {
                                            id: feedLabel
                                            anchors.centerIn: parent
                                            text: feedBlock.modelData
                                            color: feedBlock.modelData === "ARCH" ? Theme.alert : Theme.accent
                                            font { family: Theme.fontMono; pixelSize: Theme.szMicro; weight: Font.Bold; letterSpacing: Theme.trkLabel }
                                        }
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: feedBlock.modelData === "ARCH" ? "SYSTEM ADVISORIES"
                                            : feedBlock.modelData === "HN" ? "TECH PULSE"
                                            : "GLOBAL DISPATCH"
                                        color: Theme.faint
                                        font { family: Theme.fontMono; pixelSize: Theme.szMicro; letterSpacing: Theme.trkLabel }
                                    }
                                }

                                // Feed Items
                                Repeater {
                                    model: view.news.items.filter(i => i.label === feedBlock.modelData)
                                    Rectangle {
                                        id: newsRow
                                        required property var modelData
                                        readonly property int st: view.glow("n:" + modelData.id)

                                        width: feedBlock.width
                                        height: newsText.implicitHeight + 10
                                        radius: Theme.ctlRadius
                                        color: st === 2 ? Theme.accentWash
                                             : st === 1 ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.08)
                                             : nMa.containsMouse ? Theme.raised
                                             : "transparent"
                                        border.width: st === 2 ? 1 : 0
                                        border.color: Theme.accentEdge

                                        // Left indicator if cited
                                        Rectangle {
                                            anchors.left: parent.left
                                            anchors.top: parent.top
                                            anchors.bottom: parent.bottom
                                            width: 2
                                            radius: 1
                                            color: Theme.accent
                                            visible: newsRow.st > 0
                                        }

                                        Text {
                                            id: newsText
                                            anchors.verticalCenter: parent.verticalCenter
                                            anchors.left: parent.left
                                            anchors.right: parent.right
                                            anchors.leftMargin: newsRow.st > 0 ? 8 : 4
                                            anchors.rightMargin: 4
                                            elide: Text.ElideRight
                                            textFormat: Text.PlainText
                                            text: newsRow.modelData.title
                                            color: newsRow.st === 2 ? Theme.accent : newsRow.st === 1 ? Theme.text : Theme.dim
                                            font { family: Theme.fontDisplay; pixelSize: Theme.szBody; weight: newsRow.st ? Font.Medium : Font.Normal }
                                        }

                                        MouseArea {
                                            id: nMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onEntered: view.hoverKey = "n:" + newsRow.modelData.id
                                            onExited: if (view.hoverKey === "n:" + newsRow.modelData.id) view.hoverKey = ""
                                            onClicked: view.act({ key: "n:" + newsRow.modelData.id })
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    width: parent.width; height: 1
                    color: Theme.line2
                }

                Text {
                    text: "CLICK HEADLINE TO OPEN IN BROWSER"
                    color: Theme.faint
                    font { family: Theme.fontMono; pixelSize: Theme.szMicro; letterSpacing: Theme.trkLabel }
                }
            }
        }
    }
}
