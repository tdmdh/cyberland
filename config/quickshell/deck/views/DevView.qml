// Cyberdeck — Expanding Blade Bay.
//
// Each registered project (from ~/.config/hypr/bin/devprobe) slots into the
// bay as a machined monolithic blade. The selected blade expands smoothly in
// place into a full telemetry cockpit; sibling blades compress into hardware
// spines so the whole fleet's live/dirty/port state stays legible at a glance.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import "./common"

Item {
    id: view
    anchors.fill: parent

    readonly property string panelTitle: "CYBERDECK"
    readonly property string panelJp: "電脳卓"
    readonly property string panelHint: view.isArmed
        ? "⇧ENTER CONFIRM PURGE  •  ESC ABORT"
        : (view.selLive
           ? "← → / 1-9 SELECT  •  ENTER FOCUS  •  ⇧ENTER PURGE  •  T TERMINAL  •  R SYNC  •  ESC CLOSE"
           : "← → / 1-9 SELECT  •  ENTER LAUNCH  •  T TERMINAL  •  R SYNC  •  ESC CLOSE")
    readonly property int panelWidth: Theme.panelL
    readonly property int panelHeight: 590
    readonly property string placement: "center"

    signal closeRequested()

    property string armed: ""
    property var projects: []
    property var pending: []
    property int tick: 0
    property int selectedIndex: 0

    readonly property var sel: view.selectedIndex >= 0 && view.selectedIndex < view.projects.length
                               ? view.projects[view.selectedIndex] : null
    readonly property var selLive: view.sel ? (view.live[view.sel.key] ?? null) : null
    readonly property bool isArmed: !!view.sel && view.armed === view.sel.key

    // The deck calls this once per arrival (open or switch); blades Arrive on it.
    property int entry: 0
    function onEntered(): void {
        view.entry++;
    }

    function onActivated(): void {
        view.armed = "";
        if (view.projects.length > 0 && view.selectedIndex >= view.projects.length)
            view.selectedIndex = 0;
        view.probe();
    }

    function selectIndex(idx: int): void {
        if (view.projects.length === 0) return;
        const clamped = Math.max(0, Math.min(view.projects.length - 1, idx));
        if (clamped !== view.selectedIndex) {
            view.armed = "";
            view.selectedIndex = clamped;
            ensureVisibleTimer.restart();
        } else {
            view.armed = "";
        }
    }

    function handleKey(event): void {
        if (event.key === Qt.Key_Escape) {
            if (view.armed !== "") view.armed = "";
            else view.closeRequested();
            event.accepted = true;
        } else if (event.key === Qt.Key_Left || event.key === Qt.Key_Up || event.key === Qt.Key_H) {
            view.selectIndex(view.selectedIndex - 1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Right || event.key === Qt.Key_Down || event.key === Qt.Key_L) {
            view.selectIndex(view.selectedIndex + 1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            const isShift = (event.modifiers & Qt.ShiftModifier) !== 0;
            view.trigger(view.sel, isShift);
            event.accepted = true;
        } else if (event.key === Qt.Key_X || event.key === Qt.Key_K) {
            if (view.selLive) {
                view.trigger(view.sel, true);
                event.accepted = true;
            }
        } else if (event.key === Qt.Key_T || event.key === Qt.Key_O) {
            if (view.sel) view.openTerminal(view.sel);
            event.accepted = true;
        } else if (event.key === Qt.Key_R) {
            view.probe();
            event.accepted = true;
        } else if (event.key >= Qt.Key_1 && event.key <= Qt.Key_9) {
            const idx = event.key - Qt.Key_1;
            if (idx < view.projects.length) view.selectIndex(idx);
            event.accepted = true;
        }
    }

    // ---- probe process ---------------------------------------------------
    Process {
        id: probeProc
        command: [Quickshell.env("HOME") + "/.config/hypr/bin/devprobe"]
        stdout: SplitParser {
            onRead: line => {
                if (!line.trim()) return;
                try { view.pending.push(JSON.parse(line)); } catch (e) {}
            }
        }
        onExited: {
            view.projects = view.pending.slice();
            view.pending = [];
            if (view.selectedIndex >= view.projects.length)
                view.selectedIndex = Math.max(0, view.projects.length - 1);
            view.refreshLive();
        }
    }

    function probe(): void {
        if (probeProc.running) return;
        view.pending = [];
        probeProc.running = true;
    }

    // ---- live sessions ---------------------------------------------------
    readonly property var live: {
        view.tick;
        const keys = view.projects.map(p => p.key);
        let m = {};
        for (const t of Hyprland.toplevels.values) {
            const o = t.lastIpcObject;
            if (!o || !o.title) continue;
            const i = o.title.indexOf(":");
            if (i <= 0) continue;
            const key = o.title.slice(0, i).toLowerCase();
            if (keys.indexOf(key) < 0) continue;

            if (!m[key]) m[key] = { windows: 0, ws: 99, spaces: {}, titles: [], entries: [] };
            m[key].windows += 1;
            const cleanTitle = o.title.slice(i + 1).trim() || o.title;
            const ws = (o.workspace && o.workspace.id > 0) ? o.workspace.id : -1;
            m[key].titles.push(o.title);
            m[key].entries.push({
                title: cleanTitle,
                rawTitle: o.title,
                address: o.address || "",
                cls: (o.class || o.initialClass || "").toLowerCase(),
                ws: ws
            });
            if (ws > 0) {
                m[key].spaces[ws] = true;
                if (ws < m[key].ws) m[key].ws = ws;
            }
        }
        return m;
    }

    readonly property int liveCount: Object.keys(view.live).length

    function refreshLive(): void {
        Hyprland.refreshToplevels();
        view.tick += 1;
    }

    Connections {
        target: Hyprland
        function onRawEvent(_) { if (view.visible) debounce.restart(); }
    }
    Timer { id: debounce; interval: 120; onTriggered: view.refreshLive() }

    // ---- workspace assignment --------------------------------------------
    function assignWs(p): int {
        if (!p) return 1;
        let taken = {};
        for (const k in view.live) {
            if (k === p.key) continue;
            for (const ws in view.live[k].spaces) taken[ws] = true;
        }
        for (let b = p.base; b < p.base + 20; b++) {
            let free = true;
            for (let i = 0; i < p.span; i++) if (taken[b + i]) { free = false; break; }
            if (free) return b;
        }
        return p.base;
    }

    function wsNumberFor(p, liveObj): int {
        if (!p) return 0;
        if (liveObj && liveObj.ws < 99) return liveObj.ws;
        return view.assignWs(p);
    }

    function pad2(n): string {
        return n < 10 ? "0" + n : String(n);
    }

    // ---- actions ---------------------------------------------------------
    function ignite(p): void {
        if (!p) return;
        Quickshell.execDetached(["env", "DEV_WS=" + view.assignWs(p),
                                 p.path + "/dev.sh", "up"]);
        view.closeRequested();
    }

    function focusShard(p): void {
        if (!p) return;
        const l = view.live[p.key];
        if (l && l.ws < 99)
            Hyprland.dispatch("hl.dsp.focus({ workspace = " + l.ws + " })");
        view.closeRequested();
    }

    function focusWindow(addr: string): void {
        if (!addr) return;
        Hyprland.dispatch('hl.dsp.focus({ window = "address:' + addr + '" })');
        view.closeRequested();
    }

    function teardown(p): void {
        if (!p) return;
        const l = view.live[p.key];
        const ws = (l && l.ws < 99) ? l.ws : p.base;

        for (const t of Hyprland.toplevels.values) {
            const o = t.lastIpcObject;
            if (!o || !o.title || !o.address) continue;
            const i = o.title.indexOf(":");
            if (i <= 0) continue;
            const key = o.title.slice(0, i).toLowerCase();
            if (key === p.key.toLowerCase()) {
                Hyprland.dispatch("hl.dsp.window.close({ window = \"address:" + o.address + "\" })");
            }
        }

        Quickshell.execDetached(["sh", "-c", 'DEV_WS="$1" "$2/dev.sh" down', "sh", "" + ws, p.path]);
        view.armed = "";
        view.closeRequested();
    }

    function openTerminal(p): void {
        if (!p || !p.path) return;
        Prefs.terminal([], p.path);
        view.closeRequested();
    }

    function trigger(p, stop): void {
        if (!p) return;
        const isLive = !!view.live[p.key];
        if (stop) {
            if (!isLive) return;
            if (view.armed === p.key) {
                view.teardown(p);
            } else {
                view.armed = p.key;
                Sfx.play("arm");
            }
            return;
        }
        if (view.armed !== "") {
            view.armed = "";
            return;
        }
        if (isLive) view.focusShard(p); else view.ignite(p);
    }

    // ---- Header Component ------------------------------------------------
    property Component headerComponent: Component {
        Row {
            spacing: 8
            DynamicPill {
                label: "SHARDS"
                jp: "媒体"
                value: view.pad2(view.projects.length)
                subValue: "REGISTERED"
                tint: Theme.accent
                anchors.verticalCenter: parent.verticalCenter
            }
            DynamicPill {
                label: "LIVE"
                jp: "稼働"
                value: view.pad2(view.liveCount)
                subValue: view.liveCount > 0 ? "ACTIVE" : "IDLE"
                tint: view.liveCount > 0 ? Theme.accent : Theme.dim
                anchors.verticalCenter: parent.verticalCenter
            }
            Btn {
                text: "SYNC"
                jp: "同調"
                anchors.verticalCenter: parent.verticalCenter
                onClicked: view.probe()
            }
        }
    }

    // ---- Bay Geometry Math -----------------------------------------------
    readonly property int bladeGap: 12
    readonly property int bladeRadius: Theme.modern ? Theme.inner(Theme.radius, 6) : 0
    readonly property int wellRadius: Theme.modern ? 10 : 0
    readonly property int dockHeight: 44
    readonly property int bayW: Math.max(600, bladeFlick.width)
    readonly property int count: view.projects.length

    readonly property int collapsedW: {
        if (view.count <= 1) return view.bayW;
        if (view.count === 2) return Math.min(272, Math.floor((view.bayW - view.bladeGap) * 0.24));
        const avail = Math.floor((view.bayW - 720 - (view.count - 1) * view.bladeGap) / (view.count - 1));
        return Math.max(138, Math.min(196, avail));
    }

    readonly property int expandedW: {
        if (view.count <= 1) return view.bayW;
        return Math.max(700, view.bayW - (view.count - 1) * (view.collapsedW + view.bladeGap));
    }

    // Keep selected blade scrolled into view when 6+ shards overflow the bay
    Timer {
        id: ensureVisibleTimer
        interval: 20
        onTriggered: {
            if (bladeFlick.contentWidth <= bladeFlick.width) {
                bladeFlick.contentX = 0;
                return;
            }
            const targetLeft = view.selectedIndex * (view.collapsedW + view.bladeGap);
            const targetCenter = targetLeft + view.expandedW / 2 - bladeFlick.width / 2;
            const maxX = Math.max(0, bladeFlick.contentWidth - bladeFlick.width);
            bladeFlick.contentX = Math.max(0, Math.min(maxX, targetCenter));
        }
    }

    // ---- Empty State -----------------------------------------------------
    Column {
        anchors.centerIn: parent
        spacing: 8
        visible: view.projects.length === 0

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "NO SHARDS DETECTED"
            color: Theme.dim
            font.family: Theme.fontDisplay
            font.pixelSize: Theme.szLead
            font.letterSpacing: Theme.trkWide
            font.capitalization: Theme.labelCase
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "Add a dev.sh manifest under ~/codebase to register a shard"
            color: Theme.faint
            font.family: Theme.fontMono
            font.pixelSize: Theme.szBody
        }
    }

    // ---- Expanding Blade Bay ---------------------------------------------
    Flickable {
        id: bladeFlick
        visible: view.projects.length > 0
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
            bottom: dockBar.top
            bottomMargin: 14
        }
        contentWidth: Math.max(width, bladeRow.implicitWidth)
        contentHeight: height
        boundsBehavior: Flickable.StopAtBounds
        clip: false

        Behavior on contentX {
            NumberAnimation { duration: Theme.morphMs; easing.type: Easing.OutCubic }
        }

        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => {
                const dy = event.angleDelta.y !== 0 ? event.angleDelta.y : event.angleDelta.x;
                if (dy < 0) view.selectIndex(view.selectedIndex + 1);
                else if (dy > 0) view.selectIndex(view.selectedIndex - 1);
            }
        }

        Row {
            id: bladeRow
            height: bladeFlick.height
            spacing: view.bladeGap

            Repeater {
                model: view.projects

                Item {
                    id: blade
                    required property var modelData
                    required property int index

                    readonly property bool selected: view.selectedIndex === index
                    readonly property bool isLive: !!view.live[modelData.key]
                    readonly property var  liveObj: view.live[modelData.key] ?? null
                    readonly property bool isArmed: view.armed === modelData.key
                    readonly property int  wsNum: view.wsNumberFor(modelData, liveObj)
                    readonly property int  portCount: modelData.ports ? modelData.ports.length : 0
                    readonly property int  openPortCount: modelData.ports ? modelData.ports.filter(p => p.open).length : 0
                    readonly property bool spineHovered: spineMouse.containsMouse

                    Arrive { target: blade; index: blade.index; entry: view.entry }

                    width: blade.selected ? view.expandedW : view.collapsedW
                    height: bladeRow.height

                    Behavior on width {
                        NumberAnimation { duration: Theme.morphMs; easing.type: Easing.OutCubic }
                    }

                    // Outer ambient glow (outside clipped body so bloom never clips)
                    Glow {
                        edge: true
                        radius: view.bladeRadius
                        color: blade.isArmed ? Theme.alert : Theme.accent
                        on: blade.isArmed || (blade.selected && blade.isLive)
                        spread: blade.isArmed ? 18 : 14
                        strength: blade.isArmed ? 0.85 : 0.40
                    }

                    // Monolithic blade shell
                    Rectangle {
                        id: shell
                        anchors.fill: parent
                        radius: view.bladeRadius
                        color: {
                            if (blade.isArmed)
                                return Qt.rgba(Theme.alert.r, Theme.alert.g, Theme.alert.b, Theme.modern ? 0.14 : 0.22);
                            if (Theme.modern) {
                                if (blade.selected) return Theme.raisedHi;
                                return blade.spineHovered
                                    ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)
                                    : Theme.raised;
                            }
                            return blade.selected ? Theme.layer2 : Theme.layer1;
                        }
                        border.width: Theme.modern ? 0 : 1
                        border.color: blade.isArmed ? Theme.alert
                                    : (blade.selected ? Theme.accent : (blade.isLive ? Theme.accent2 : Theme.line2))

                        Behavior on color { ColorAnimation { duration: Theme.easeFastMs } }
                        Behavior on border.color { ColorAnimation { duration: Theme.easeFastMs } }

                        // Subtle top luminous hardware rail
                        Rectangle {
                            anchors {
                                top: parent.top
                                left: parent.left
                                right: parent.right
                                leftMargin: Theme.modern ? view.bladeRadius : 0
                                rightMargin: Theme.modern ? view.bladeRadius : 0
                            }
                            height: 2
                            radius: Theme.modern ? 1 : 0
                            color: blade.isArmed ? Theme.alert
                                 : (blade.isLive ? Theme.accent
                                 : (blade.selected ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.65) : "transparent"))
                            Glow {
                                on: blade.isArmed || blade.isLive || blade.selected
                                color: parent.color
                                radius: 1
                                spread: 12
                                grow: 1
                                strength: blade.isArmed || blade.isLive ? 0.9 : 0.45
                            }
                        }

                        // Cyber 26 corner reticles (hidden in Modern Cyber)
                        Bracket {
                            corner: "tl"
                            visible: !Theme.modern && blade.selected
                            anchors { left: parent.left; top: parent.top }
                            stroke: blade.isArmed ? Theme.alert : Theme.accent
                        }
                        Bracket {
                            corner: "br"
                            visible: !Theme.modern && blade.selected
                            anchors { right: parent.right; bottom: parent.bottom }
                            stroke: blade.isArmed ? Theme.alert : Theme.accent
                        }
                    }

                    // Clipped interior so content morphs cleanly with zero spillover
                    Item {
                        anchors.fill: parent
                        clip: true

                        // ====================================================
                        // COLLAPSED STATE: HARDWARE SPINE
                        // ====================================================
                        Item {
                            id: spineView
                            anchors.fill: parent
                            opacity: blade.selected ? 0.0 : 1.0
                            visible: opacity > 0.01
                            enabled: !blade.selected

                            Behavior on opacity {
                                NumberAnimation { duration: Theme.easeFastMs; easing.type: Easing.OutCubic }
                            }

                            MouseArea {
                                id: spineMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: view.selectIndex(blade.index)
                                onDoubleClicked: {
                                    view.selectIndex(blade.index);
                                    view.trigger(blade.modelData, false);
                                }
                            }

                            // Top slot index + live pip
                            Item {
                                anchors { top: parent.top; left: parent.left; right: parent.right; margins: 18; topMargin: 20 }
                                height: 18

                                Text {
                                    anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                                    text: view.pad2(blade.index + 1)
                                    color: blade.spineHovered ? Theme.text : Theme.dim
                                    font.family: Theme.fontMono
                                    font.pixelSize: Theme.szMicro
                                    font.weight: Font.Medium
                                }

                                Row {
                                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                    spacing: 6

                                    Text {
                                        visible: blade.isLive
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "ws " + view.pad2(blade.wsNum)
                                        color: Theme.accent
                                        font.family: Theme.fontMono
                                        font.pixelSize: Theme.szMicro
                                    }

                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 7; height: 7
                                        radius: Theme.modern ? 3.5 : 0
                                        color: blade.isArmed ? Theme.alert
                                             : (blade.isLive ? Theme.accent : Theme.socket)
                                        Glow {
                                            on: blade.isLive || blade.isArmed
                                            radius: 3.5
                                            color: parent.color
                                            spread: 10
                                            grow: 1
                                            strength: 0.9
                                        }
                                        SequentialAnimation on opacity {
                                            running: blade.isLive && !blade.isArmed
                                            loops: Animation.Infinite
                                            NumberAnimation { to: 0.35; duration: 750; easing.type: Easing.InOutSine }
                                            NumberAnimation { to: 1.0; duration: 750; easing.type: Easing.InOutSine }
                                        }
                                    }
                                }
                            }

                            // Center hardware identity stack
                            Column {
                                anchors {
                                    left: parent.left
                                    right: parent.right
                                    verticalCenter: parent.verticalCenter
                                    verticalCenterOffset: -12
                                    leftMargin: 16
                                    rightMargin: 16
                                }
                                spacing: 16

                                // Compact 5x5 Sigil Chamber
                                Rectangle {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: 64
                                    height: 64
                                    radius: view.wellRadius
                                    color: Theme.modern ? Theme.sunken : Theme.bg
                                    border.width: Theme.modern ? 0 : 1
                                    border.color: blade.isLive ? Theme.accentEdge : Theme.line2

                                    Column {
                                        anchors.centerIn: parent
                                        spacing: 2
                                        visible: !!blade.modelData.sigil

                                        Repeater {
                                            model: blade.modelData.sigil ? blade.modelData.sigil : []
                                            Row {
                                                id: miniRow
                                                required property var modelData
                                                spacing: 2
                                                Repeater {
                                                    model: 5
                                                    Rectangle {
                                                        required property int index
                                                        width: 7; height: 7
                                                        radius: Theme.modern ? 1.5 : 0
                                                        readonly property bool lit: miniRow.modelData.charAt(index) === "1"
                                                        color: lit
                                                            ? (blade.isArmed ? Theme.alert
                                                               : (blade.isLive ? Theme.accent
                                                                  : (blade.spineHovered ? Theme.text : Theme.faint)))
                                                            : (Theme.modern ? Theme.raised : "transparent")
                                                        border.width: lit || Theme.modern ? 0 : 1
                                                        border.color: Theme.line2
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                Column {
                                    width: parent.width
                                    spacing: 4

                                    Text {
                                        width: parent.width
                                        horizontalAlignment: Text.AlignHCenter
                                        text: blade.modelData.name
                                        color: blade.spineHovered ? Theme.text : (blade.isLive ? Theme.text : Theme.dim)
                                        font.family: Theme.fontDisplay
                                        font.pixelSize: Theme.szValue
                                        font.weight: Font.DemiBold
                                        font.letterSpacing: Theme.trkWide
                                        font.capitalization: Theme.modern ? Font.MixedCase : Font.AllUppercase
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        width: parent.width
                                        horizontalAlignment: Text.AlignHCenter
                                        text: blade.isLive
                                            ? ("live · " + blade.liveObj.windows + (blade.liveObj.windows === 1 ? " win" : " wins"))
                                            : "dormant"
                                        color: blade.isLive ? Theme.accent : Theme.faint
                                        font.family: Theme.fontMono
                                        font.pixelSize: Theme.szMicro
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        visible: blade.width >= 200
                                        width: parent.width
                                        topPadding: 6
                                        horizontalAlignment: Text.AlignHCenter
                                        text: blade.modelData.desc || ""
                                        color: Theme.faint
                                        font.family: Theme.fontDisplay
                                        font.pixelSize: Theme.szMicro
                                        wrapMode: Text.Wrap
                                        maximumLineCount: 2
                                        elide: Text.ElideRight
                                    }
                                }
                            }

                            // Bottom spine telemetry (ports LEDs + branch + dirty)
                            Column {
                                anchors {
                                    bottom: parent.bottom
                                    left: parent.left
                                    right: parent.right
                                    margins: 18
                                    bottomMargin: 20
                                }
                                spacing: 10

                                // Port LED micro-strip
                                Row {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    visible: blade.portCount > 0
                                    spacing: 6

                                    Repeater {
                                        model: blade.modelData.ports ? blade.modelData.ports : []
                                        Rectangle {
                                            required property var modelData
                                            width: 6; height: 6
                                            radius: Theme.modern ? 3 : 0
                                            color: modelData.open ? Theme.accent
                                                 : (blade.isLive ? Theme.warn : Theme.faint)
                                            opacity: modelData.open || blade.isLive ? 1.0 : 0.35
                                            Glow {
                                                on: modelData.open
                                                radius: 3
                                                color: Theme.accent
                                                spread: 8
                                                grow: 1
                                                strength: 0.85
                                            }
                                        }
                                    }
                                }

                                Column {
                                    width: parent.width
                                    spacing: 3

                                    Text {
                                        width: parent.width
                                        horizontalAlignment: Text.AlignHCenter
                                        text: blade.modelData.branch || "main"
                                        color: Theme.dim
                                        font.family: Theme.fontMono
                                        font.pixelSize: Theme.szMicro
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        width: parent.width
                                        horizontalAlignment: Text.AlignHCenter
                                        visible: blade.modelData.dirty !== undefined && blade.modelData.dirty > 0
                                        text: blade.modelData.dirty + " dirty"
                                        color: Theme.warn
                                        font.family: Theme.fontMono
                                        font.pixelSize: Theme.szMicro
                                    }
                                }
                            }
                        }

                        // ====================================================
                        // EXPANDED STATE: ACTIVE MONOLITH COCKPIT
                        // ====================================================
                        Item {
                            id: cockpit
                            // Anchor to full target width so text doesn't reflow awkwardly mid-morph
                            width: Math.max(view.expandedW, blade.width)
                            height: parent.height
                            opacity: blade.selected ? 1.0 : 0.0
                            visible: opacity > 0.01
                            enabled: blade.selected

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: blade.selected ? Theme.easeMs : Theme.easeFastMs
                                    easing.type: Easing.OutCubic
                                }
                            }

                            // Double-click empty area of active blade to launch/focus
                            MouseArea {
                                anchors.fill: parent
                                onDoubleClicked: view.trigger(blade.modelData, false)
                            }

                            Item {
                                id: inner
                                anchors {
                                    fill: parent
                                    leftMargin: 26
                                    rightMargin: 26
                                    topMargin: 24
                                    bottomMargin: 22
                                }

                                // ---- BAND 1: Hero Identity & Workspace Numeral ----
                                Item {
                                    id: heroBand
                                    anchors { top: parent.top; left: parent.left; right: parent.right }
                                    height: 100

                                    // Architectural 5x5 Sigil Chamber
                                    Item {
                                        id: sigilWrap
                                        anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                                        width: 96
                                        height: 96

                                        Rectangle {
                                            anchors.fill: parent
                                            radius: Theme.modern ? 14 : 0
                                            color: Theme.modern ? Theme.sunken : Theme.bg
                                            border.width: Theme.modern ? 0 : 1
                                            border.color: blade.isArmed ? Theme.alert
                                                        : (blade.isLive ? Theme.accent : Theme.line2)
                                        }

                                        Item {
                                            id: sigilGridWrap
                                            anchors.centerIn: parent
                                            width: 67
                                            height: 67

                                            Glow {
                                                on: blade.isLive || blade.isArmed
                                                color: blade.isArmed ? Theme.alert : Theme.accent
                                                radius: 8
                                                spread: 18
                                                strength: blade.isArmed ? 0.55 : 0.32
                                            }

                                            Column {
                                                anchors.centerIn: parent
                                                spacing: 3
                                                visible: !!blade.modelData.sigil

                                                Repeater {
                                                    model: blade.modelData.sigil ? blade.modelData.sigil : []
                                                    Row {
                                                        id: heroSigilRow
                                                        required property var modelData
                                                        spacing: 3
                                                        Repeater {
                                                            model: 5
                                                            Rectangle {
                                                                required property int index
                                                                width: 11; height: 11
                                                                radius: Theme.modern ? 2.5 : 0
                                                                readonly property bool lit: heroSigilRow.modelData.charAt(index) === "1"
                                                                color: lit
                                                                    ? (blade.isArmed ? Theme.alert
                                                                       : (blade.isLive ? Theme.accent : Theme.text))
                                                                    : (Theme.modern ? Theme.raised : "transparent")
                                                                opacity: lit ? (blade.isLive || blade.isArmed ? 1.0 : 0.85) : 1.0
                                                                border.width: lit || Theme.modern ? 0 : 1
                                                                border.color: Theme.line2
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    // Title, status & path
                                    Column {
                                        anchors {
                                            left: sigilWrap.right
                                            leftMargin: 22
                                            right: wsHero.left
                                            rightMargin: 20
                                            verticalCenter: parent.verticalCenter
                                        }
                                        spacing: 6

                                        // Eyebrow: slot + state chip + path
                                        Row {
                                            width: parent.width
                                            spacing: 10

                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: "SLOT " + view.pad2(blade.index + 1)
                                                color: Theme.dim
                                                font.family: Theme.fontMono
                                                font.pixelSize: Theme.szMicro
                                                font.capitalization: Theme.labelCase
                                                font.letterSpacing: Theme.trkLabel
                                            }

                                            Rectangle {
                                                anchors.verticalCenter: parent.verticalCenter
                                                height: 20
                                                width: badgeRow.implicitWidth + 14
                                                radius: Theme.modern ? height / 2 : 0
                                                color: blade.isArmed
                                                    ? Theme.alert
                                                    : (blade.isLive
                                                       ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.18)
                                                       : Theme.raised)
                                                border.width: Theme.modern ? 0 : 1
                                                border.color: blade.isArmed ? Theme.alert : (blade.isLive ? Theme.accent : Theme.line2)
                                                Glow {
                                                    on: blade.isArmed || blade.isLive
                                                    radius: parent.radius
                                                    color: blade.isArmed ? Theme.alert : Theme.accent
                                                    spread: 10
                                                    strength: 0.35
                                                }

                                                Row {
                                                    id: badgeRow
                                                    anchors.centerIn: parent
                                                    spacing: 6

                                                    Rectangle {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        visible: blade.isLive && !blade.isArmed
                                                        width: 5; height: 5
                                                        radius: Theme.modern ? 2.5 : 0
                                                        color: Theme.accent
                                                        SequentialAnimation on opacity {
                                                            running: blade.isLive && !blade.isArmed
                                                            loops: Animation.Infinite
                                                            NumberAnimation { to: 0.25; duration: 600 }
                                                            NumberAnimation { to: 1.0; duration: 600 }
                                                        }
                                                    }

                                                    Text {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        text: blade.isArmed ? "ARMED FOR PURGE"
                                                            : (blade.isLive ? "LIVE" : "DORMANT")
                                                        color: blade.isArmed ? Theme.onAccent
                                                             : (blade.isLive ? Theme.accent : Theme.dim)
                                                        font.family: Theme.fontDisplay
                                                        font.pixelSize: Theme.szMicro
                                                        font.weight: Font.DemiBold
                                                        font.letterSpacing: Theme.trkLabel
                                                        font.capitalization: Theme.labelCase
                                                    }
                                                }
                                            }

                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: blade.modelData.path ? blade.modelData.path.replace(Quickshell.env("HOME"), "~") : ""
                                                color: Theme.faint
                                                font.family: Theme.fontMono
                                                font.pixelSize: Theme.szMicro
                                                elide: Text.ElideMiddle
                                                width: Math.max(0, parent.width - 180)
                                            }
                                        }

                                        // Project Hero Title (Anurati in Modern Cyber)
                                        Row {
                                            width: parent.width
                                            spacing: 12

                                            Text {
                                                anchors.baseline: jpTitle.visible ? jpTitle.baseline : undefined
                                                text: blade.modelData.name
                                                color: blade.isArmed ? Theme.alert : Theme.text
                                                font.family: Theme.fontTitle
                                                font.pixelSize: 28
                                                font.weight: Theme.modern ? Font.Normal : Font.Bold
                                                font.letterSpacing: Theme.modern ? 5.0 : 3.0
                                                elide: Text.ElideRight
                                                width: Math.min(implicitWidth, parent.width - (jpTitle.visible ? jpTitle.implicitWidth + 12 : 0))
                                            }

                                            Text {
                                                id: jpTitle
                                                visible: Theme.showJP && !!blade.modelData.jp
                                                text: blade.modelData.jp || ""
                                                color: Theme.accent
                                                opacity: Theme.opacityJP
                                                font.family: Theme.fontJP
                                                font.pixelSize: Theme.szBody
                                                font.weight: Theme.weightJP
                                            }
                                        }

                                        // Description
                                        Text {
                                            width: parent.width
                                            text: blade.modelData.desc || ""
                                            color: Theme.dim
                                            font.family: Theme.fontDisplay
                                            font.pixelSize: Theme.szBody
                                            elide: Text.ElideRight
                                        }
                                    }

                                    // Giant Workspace Numeral (Theme.szHero)
                                    Column {
                                        id: wsHero
                                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                        spacing: -4

                                        Text {
                                            anchors.right: parent.right
                                            text: blade.isLive ? "ACTIVE WORKSPACE" : "TARGET WORKSPACE"
                                            color: blade.isLive ? Theme.accent : Theme.faint
                                            font.family: Theme.fontDisplay
                                            font.pixelSize: Theme.szMicro
                                            font.letterSpacing: Theme.trkLabel
                                            font.capitalization: Theme.labelCase
                                        }

                                        Row {
                                            anchors.right: parent.right
                                            spacing: 2

                                            Text {
                                                id: wsBig
                                                text: view.pad2(blade.wsNum)
                                                color: blade.isArmed ? Theme.alert
                                                     : (blade.isLive ? Theme.accent : Theme.faint)
                                                font.family: Theme.fontDisplay
                                                font.pixelSize: Theme.szHero
                                                font.weight: Font.Light
                                                font.letterSpacing: -1.5
                                            }

                                            Text {
                                                visible: blade.modelData.span > 1
                                                anchors.baseline: wsBig.baseline
                                                text: "–" + view.pad2(blade.wsNum + blade.modelData.span - 1)
                                                color: Theme.dim
                                                font.family: Theme.fontMono
                                                font.pixelSize: Theme.szLead
                                                font.weight: Font.Light
                                            }
                                        }
                                    }
                                }

                                // ---- BAND 2: 4-Column Telemetry Strip ----
                                Rectangle {
                                    id: telemetryStrip
                                    anchors {
                                        top: heroBand.bottom
                                        topMargin: 18
                                        left: parent.left
                                        right: parent.right
                                    }
                                    height: 74
                                    radius: view.wellRadius
                                    color: Theme.modern ? Theme.sunken : Theme.bg
                                    border.width: Theme.modern ? 0 : 1
                                    border.color: Theme.line2

                                    Row {
                                        anchors { fill: parent; leftMargin: 20; rightMargin: 20 }

                                        readonly property real colW: width / 4

                                        // Metric 1: Branch + Sync
                                        Item {
                                            width: parent.colW
                                            height: parent.height

                                            Column {
                                                anchors { left: parent.left; right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                                                spacing: 5

                                                Tag { label: "BRANCH"; jp: "枝" }

                                                Row {
                                                    spacing: 8
                                                    width: parent.width

                                                    Text {
                                                        id: branchVal
                                                        text: blade.modelData.branch || "main"
                                                        color: Theme.text
                                                        font.family: Theme.fontMono
                                                        font.pixelSize: Theme.szValue
                                                        font.weight: Font.Medium
                                                        elide: Text.ElideRight
                                                        width: Math.min(implicitWidth, parent.width - syncVal.implicitWidth - 8)
                                                    }
                                                    Text {
                                                        id: syncVal
                                                        anchors.baseline: branchVal.baseline
                                                        text: {
                                                            if (blade.modelData.ahead === undefined) return "";
                                                            const a = blade.modelData.ahead, b = blade.modelData.behind;
                                                            return (a > 0 || b > 0) ? ("+" + a + " −" + b) : "synced";
                                                        }
                                                        color: (blade.modelData.ahead > 0 || blade.modelData.behind > 0) ? Theme.accent : Theme.faint
                                                        font.family: Theme.fontMono
                                                        font.pixelSize: Theme.szMicro
                                                    }
                                                }
                                            }

                                            Rectangle {
                                                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                                width: 1; height: 34
                                                color: Theme.modern ? Theme.raised : Theme.line2
                                            }
                                        }

                                        // Metric 2: Working Tree Delta
                                        Item {
                                            width: parent.colW
                                            height: parent.height

                                            Column {
                                                anchors { left: parent.left; leftMargin: 18; right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                                                spacing: 5

                                                Tag { label: "WORKING TREE"; jp: "変更" }

                                                Row {
                                                    spacing: 6
                                                    Text {
                                                        id: dirtyVal
                                                        text: blade.modelData.dirty !== undefined
                                                            ? (blade.modelData.dirty > 0 ? String(blade.modelData.dirty) : "clean")
                                                            : "—"
                                                        color: blade.modelData.dirty > 0 ? Theme.warn : Theme.dim
                                                        font.family: Theme.fontMono
                                                        font.pixelSize: Theme.szValue
                                                        font.weight: Font.Medium
                                                    }
                                                    Text {
                                                        visible: blade.modelData.dirty > 0
                                                        anchors.baseline: dirtyVal.baseline
                                                        text: blade.modelData.dirty === 1 ? "file" : "files"
                                                        color: Theme.dim
                                                        font.family: Theme.fontDisplay
                                                        font.pixelSize: Theme.szMicro
                                                    }
                                                }
                                            }

                                            Rectangle {
                                                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                                width: 1; height: 34
                                                color: Theme.modern ? Theme.raised : Theme.line2
                                            }
                                        }

                                        // Metric 3: Containers
                                        Item {
                                            width: parent.colW
                                            height: parent.height

                                            Column {
                                                anchors { left: parent.left; leftMargin: 18; right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                                                spacing: 5

                                                Tag { label: "CONTAINERS"; jp: "容器" }

                                                Row {
                                                    spacing: 6
                                                    Text {
                                                        id: contVal
                                                        text: blade.modelData.containers !== undefined ? String(blade.modelData.containers) : "0"
                                                        color: blade.modelData.containers > 0 ? Theme.accent : Theme.dim
                                                        font.family: Theme.fontMono
                                                        font.pixelSize: Theme.szValue
                                                        font.weight: Font.Medium
                                                    }
                                                    Text {
                                                        anchors.baseline: contVal.baseline
                                                        text: "running"
                                                        visible: blade.modelData.containers > 0
                                                        color: Theme.dim
                                                        font.family: Theme.fontDisplay
                                                        font.pixelSize: Theme.szMicro
                                                    }
                                                }
                                            }

                                            Rectangle {
                                                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                                width: 1; height: 34
                                                color: Theme.modern ? Theme.raised : Theme.line2
                                            }
                                        }

                                        // Metric 4: Last Commit Age
                                        Item {
                                            width: parent.colW
                                            height: parent.height

                                            Column {
                                                anchors { left: parent.left; leftMargin: 18; right: parent.right; verticalCenter: parent.verticalCenter }
                                                spacing: 5

                                                Tag { label: "LAST ACTIVITY"; jp: "最新" }

                                                Row {
                                                    spacing: 5
                                                    Text {
                                                        id: ageVal
                                                        text: blade.modelData.last ? blade.modelData.last : "—"
                                                        color: Theme.text
                                                        font.family: Theme.fontMono
                                                        font.pixelSize: Theme.szValue
                                                        font.weight: Font.Medium
                                                    }
                                                    Text {
                                                        visible: !!blade.modelData.last
                                                        anchors.baseline: ageVal.baseline
                                                        text: "ago"
                                                        color: Theme.dim
                                                        font.family: Theme.fontDisplay
                                                        font.pixelSize: Theme.szMicro
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                // ---- BAND 3: Split Hardware Trays (Ports + Live Windows) ----
                                Item {
                                    id: traysBand
                                    anchors {
                                        top: telemetryStrip.bottom
                                        topMargin: 14
                                        bottom: commitStrip.top
                                        bottomMargin: 12
                                        left: parent.left
                                        right: parent.right
                                    }

                                    // Left Tray: Port Radar
                                    Rectangle {
                                        id: portTray
                                        anchors { top: parent.top; bottom: parent.bottom; left: parent.left }
                                        width: Math.round(parent.width * 0.42)
                                        radius: view.wellRadius
                                        color: Theme.modern ? Theme.sunken : Theme.bg
                                        border.width: Theme.modern ? 0 : 1
                                        border.color: Theme.line2

                                        Item {
                                            id: portHeader
                                            anchors { top: parent.top; left: parent.left; right: parent.right; margins: 16; topMargin: 14 }
                                            height: 16

                                            Tag {
                                                anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                                                label: "PORTS"
                                                jp: "港"
                                            }

                                            Text {
                                                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                                text: blade.portCount === 0
                                                    ? "none mapped"
                                                    : (blade.openPortCount + " / " + blade.portCount + " open")
                                                color: {
                                                    if (blade.portCount === 0) return Theme.faint;
                                                    if (blade.openPortCount === blade.portCount) return Theme.accent;
                                                    if (blade.isLive) return Theme.warn;
                                                    return Theme.dim;
                                                }
                                                font.family: Theme.fontMono
                                                font.pixelSize: Theme.szMicro
                                            }
                                        }

                                        Flow {
                                            anchors {
                                                top: portHeader.bottom
                                                topMargin: 14
                                                left: parent.left
                                                right: parent.right
                                                bottom: parent.bottom
                                                leftMargin: 16
                                                rightMargin: 16
                                                bottomMargin: 14
                                            }
                                            spacing: 8
                                            clip: true

                                            Repeater {
                                                model: blade.modelData.ports ? blade.modelData.ports : []
                                                Rectangle {
                                                    required property var modelData
                                                    height: 34
                                                    width: portChipRow.implicitWidth + 22
                                                    radius: Theme.ctlRadius
                                                    color: modelData.open
                                                        ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.14)
                                                        : (Theme.modern ? Theme.raised : Theme.layer1)
                                                    border.width: Theme.modern ? 0 : 1
                                                    border.color: modelData.open ? Theme.accent : Theme.line2

                                                    Row {
                                                        id: portChipRow
                                                        anchors.centerIn: parent
                                                        spacing: 8

                                                        Rectangle {
                                                            anchors.verticalCenter: parent.verticalCenter
                                                            width: 6; height: 6
                                                            radius: Theme.modern ? 3 : 0
                                                            color: modelData.open ? Theme.accent
                                                                 : (blade.isLive ? Theme.warn : Theme.faint)
                                                            opacity: modelData.open || blade.isLive ? 1.0 : 0.35
                                                            Glow {
                                                                on: modelData.open
                                                                radius: 3
                                                                color: Theme.accent
                                                                spread: 10
                                                                grow: 1
                                                                strength: 0.9
                                                            }
                                                        }

                                                        Text {
                                                            anchors.verticalCenter: parent.verticalCenter
                                                            text: ":" + modelData.port
                                                            color: modelData.open ? Theme.text : Theme.dim
                                                            font.family: Theme.fontMono
                                                            font.pixelSize: Theme.szBody
                                                            font.weight: modelData.open ? Font.DemiBold : Font.Normal
                                                        }

                                                        Text {
                                                            anchors.verticalCenter: parent.verticalCenter
                                                            text: modelData.open ? "up" : "idle"
                                                            color: modelData.open ? Theme.accent : Theme.faint
                                                            font.family: Theme.fontMono
                                                            font.pixelSize: Theme.szMicro
                                                        }
                                                    }
                                                }
                                            }
                                        }

                                        Text {
                                            visible: blade.portCount === 0
                                            anchors.centerIn: parent
                                            anchors.verticalCenterOffset: 10
                                            text: "no service ports declared in dev.sh"
                                            color: Theme.faint
                                            font.family: Theme.fontMono
                                            font.pixelSize: Theme.szMicro
                                        }
                                    }

                                    // Right Tray: Active Windows (clickable) or Standby Allocation
                                    Rectangle {
                                        anchors {
                                            top: parent.top
                                            bottom: parent.bottom
                                            left: portTray.right
                                            leftMargin: 14
                                            right: parent.right
                                        }
                                        radius: view.wellRadius
                                        color: Theme.modern ? Theme.sunken : Theme.bg
                                        border.width: Theme.modern ? 0 : 1
                                        border.color: Theme.line2

                                        Item {
                                            id: winHeader
                                            anchors { top: parent.top; left: parent.left; right: parent.right; margins: 16; topMargin: 14 }
                                            height: 16

                                            Tag {
                                                anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                                                label: blade.isLive ? "ACTIVE WINDOWS" : "DEPLOYMENT SPEC"
                                                jp: blade.isLive ? "稼働窓" : "待機"
                                            }

                                            Text {
                                                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                                text: blade.isLive
                                                    ? (blade.liveObj.windows + " running · click to focus")
                                                    : ("span " + blade.modelData.span + " · ready")
                                                color: blade.isLive ? Theme.accent : Theme.faint
                                                font.family: Theme.fontMono
                                                font.pixelSize: Theme.szMicro
                                            }
                                        }

                                        // Live clickable window chips
                                        Flickable {
                                            visible: blade.isLive && blade.liveObj && blade.liveObj.entries.length > 0
                                            anchors {
                                                top: winHeader.bottom
                                                topMargin: 12
                                                left: parent.left
                                                right: parent.right
                                                bottom: parent.bottom
                                                leftMargin: 16
                                                rightMargin: 16
                                                bottomMargin: 14
                                            }
                                            contentWidth: width
                                            contentHeight: winFlow.implicitHeight
                                            boundsBehavior: Flickable.StopAtBounds
                                            clip: true

                                            Flow {
                                                id: winFlow
                                                width: parent.width
                                                spacing: 8

                                                Repeater {
                                                    model: (blade.isLive && blade.liveObj) ? blade.liveObj.entries : []
                                                    Rectangle {
                                                        id: winChip
                                                        required property var modelData
                                                        height: 30
                                                        width: Math.min(winFlow.width, winChipRow.implicitWidth + 20)
                                                        radius: Theme.ctlRadius
                                                        color: winMouse.containsMouse
                                                            ? Theme.raisedHi
                                                            : (Theme.modern ? Theme.raised : Theme.layer1)
                                                        border.width: Theme.modern ? 0 : 1
                                                        border.color: winMouse.containsMouse ? Theme.accent : Theme.line2
                                                        Behavior on color { ColorAnimation { duration: Theme.easeFastMs } }

                                                        Row {
                                                            id: winChipRow
                                                            anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                                                            spacing: 8

                                                            Text {
                                                                visible: winChip.modelData.ws > 0
                                                                anchors.verticalCenter: parent.verticalCenter
                                                                text: view.pad2(winChip.modelData.ws)
                                                                color: Theme.accent
                                                                font.family: Theme.fontMono
                                                                font.pixelSize: Theme.szMicro
                                                                font.weight: Font.Bold
                                                            }

                                                            Text {
                                                                anchors.verticalCenter: parent.verticalCenter
                                                                text: winChip.modelData.title
                                                                color: Theme.text
                                                                font.family: Theme.fontMono
                                                                font.pixelSize: Theme.szMicro
                                                                elide: Text.ElideRight
                                                                width: Math.min(implicitWidth, winFlow.width - 56)
                                                            }
                                                        }

                                                        MouseArea {
                                                            id: winMouse
                                                            anchors.fill: parent
                                                            hoverEnabled: true
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: view.focusWindow(winChip.modelData.address)
                                                        }
                                                    }
                                                }
                                            }
                                        }

                                        // Dormant deployment summary with visual workspace slot blocks
                                        Column {
                                            visible: !blade.isLive
                                            anchors {
                                                top: winHeader.bottom
                                                topMargin: 14
                                                left: parent.left
                                                right: parent.right
                                                leftMargin: 16
                                                rightMargin: 16
                                            }
                                            spacing: 12

                                            Row {
                                                spacing: 8

                                                Repeater {
                                                    model: Math.max(1, blade.modelData.span || 1)
                                                    Rectangle {
                                                        required property int index
                                                        height: 34
                                                        width: 68
                                                        radius: Theme.ctlRadius
                                                        color: index === 0
                                                            ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.10)
                                                            : (Theme.modern ? Theme.raised : Theme.layer1)
                                                        border.width: Theme.modern ? 0 : 1
                                                        border.color: index === 0 ? Theme.accentEdge : Theme.line2

                                                        Row {
                                                            anchors.centerIn: parent
                                                            spacing: 5
                                                            Text {
                                                                anchors.verticalCenter: parent.verticalCenter
                                                                text: "WS"
                                                                color: Theme.faint
                                                                font.family: Theme.fontDisplay
                                                                font.pixelSize: Theme.szMicro
                                                                font.capitalization: Theme.labelCase
                                                            }
                                                            Text {
                                                                anchors.verticalCenter: parent.verticalCenter
                                                                text: view.pad2(blade.wsNum + index)
                                                                color: index === 0 ? Theme.accent : Theme.text
                                                                font.family: Theme.fontMono
                                                                font.pixelSize: Theme.szBody
                                                                font.weight: Font.Medium
                                                            }
                                                        }
                                                    }
                                                }
                                            }

                                            Text {
                                                width: parent.width
                                                text: "DEV_WS=" + blade.wsNum + "  " + (blade.modelData.path ? blade.modelData.path.replace(Quickshell.env("HOME"), "~") : "") + "/dev.sh up"
                                                color: Theme.faint
                                                font.family: Theme.fontMono
                                                font.pixelSize: Theme.szMicro
                                                elide: Text.ElideMiddle
                                            }
                                        }
                                    }
                                }

                                // ---- BAND 4: Full-width Commit Readout ----
                                Rectangle {
                                    id: commitStrip
                                    anchors { bottom: parent.bottom; left: parent.left; right: parent.right }
                                    height: 36
                                    radius: Theme.ctlRadius
                                    color: Theme.modern ? Theme.sunken : Theme.bg
                                    border.width: Theme.modern ? 0 : 1
                                    border.color: Theme.line2

                                    Row {
                                        anchors { fill: parent; leftMargin: 14; rightMargin: 14 }
                                        spacing: 10

                                        Text {
                                            id: commitTag
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: "HEAD"
                                            color: Theme.dim
                                            font.family: Theme.fontDisplay
                                            font.pixelSize: Theme.szMicro
                                            font.letterSpacing: Theme.trkLabel
                                            font.capitalization: Theme.labelCase
                                        }

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: blade.modelData.subject ? blade.modelData.subject : "no commit history"
                                            color: blade.modelData.subject ? Theme.text : Theme.faint
                                            font.family: Theme.fontMono
                                            font.pixelSize: Theme.szMicro
                                            elide: Text.ElideRight
                                            width: parent.width - commitTag.implicitWidth - 10
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // ---- Bottom Dock Bar: Fleet Slot Rail + Ignition Controls ------------
    Item {
        id: dockBar
        visible: view.projects.length > 0
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: view.dockHeight

        // Left: Fleet Slot Rail
        Row {
            anchors { left: parent.left; verticalCenter: parent.verticalCenter }
            spacing: 6

            Repeater {
                model: view.projects

                Rectangle {
                    id: railPill
                    required property var modelData
                    required property int index

                    readonly property bool isSel: view.selectedIndex === index
                    readonly property bool isLive: !!view.live[modelData.key]
                    readonly property bool isArmed: view.armed === modelData.key

                    height: 30
                    width: pillRow.implicitWidth + 20
                    radius: Theme.ctlRadius
                    color: isArmed
                        ? Qt.rgba(Theme.alert.r, Theme.alert.g, Theme.alert.b, 0.22)
                        : (isSel
                           ? (Theme.modern ? Theme.raisedHi : Theme.layer2)
                           : (pillMouse.containsMouse ? Theme.raised : "transparent"))
                    border.width: Theme.modern ? 0 : (isSel ? 1 : 0)
                    border.color: isArmed ? Theme.alert : Theme.accent

                    Behavior on color { ColorAnimation { duration: Theme.easeFastMs } }

                    // Active bottom accent indicator
                    Rectangle {
                        visible: railPill.isSel
                        anchors {
                            bottom: parent.bottom
                            horizontalCenter: parent.horizontalCenter
                        }
                        width: parent.width - 16
                        height: 2
                        radius: 1
                        color: railPill.isArmed ? Theme.alert : Theme.accent
                        Glow {
                            on: railPill.isSel
                            color: parent.color
                            radius: 1
                            spread: 8
                            grow: 1
                            strength: 0.8
                        }
                    }

                    Row {
                        id: pillRow
                        anchors.centerIn: parent
                        spacing: 6

                        Rectangle {
                            visible: railPill.isLive
                            anchors.verticalCenter: parent.verticalCenter
                            width: 5; height: 5
                            radius: Theme.modern ? 2.5 : 0
                            color: railPill.isArmed ? Theme.alert : Theme.accent
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: view.pad2(railPill.index + 1)
                            color: railPill.isSel ? Theme.accent : Theme.faint
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.szMicro
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: railPill.modelData.name
                            color: railPill.isArmed ? Theme.alert : (railPill.isSel ? Theme.text : Theme.dim)
                            font.family: Theme.fontDisplay
                            font.pixelSize: Theme.szMicro
                            font.weight: railPill.isSel ? Font.DemiBold : Font.Normal
                            font.letterSpacing: Theme.trkLabel
                            font.capitalization: Theme.labelCase
                        }
                    }

                    MouseArea {
                        id: pillMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: view.selectIndex(railPill.index)
                    }
                }
            }
        }

        // Right: Ignition & Safety Controls
        Row {
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            spacing: 10
            visible: !!view.sel

            // Keyboard-armed confirmation strip
            Row {
                visible: view.isArmed
                spacing: 10
                anchors.verticalCenter: parent.verticalCenter

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "PURGE " + (view.sel ? view.sel.name : "") + " (" + (view.selLive ? view.selLive.windows : 0) + " WINDOWS)?"
                    color: Theme.alert
                    font.family: Theme.fontDisplay
                    font.pixelSize: Theme.szBody
                    font.weight: Font.DemiBold
                    font.letterSpacing: Theme.trkLabel
                    font.capitalization: Theme.labelCase
                }

                Btn {
                    text: "CONFIRM PURGE"
                    jp: "強制排除"
                    active: true
                    tint: Theme.alert
                    implicitHeight: 32
                    onClicked: view.teardown(view.sel)
                }

                Btn {
                    text: "ABORT"
                    jp: "中断"
                    implicitHeight: 32
                    onClicked: view.armed = ""
                }
            }

            // Standard ignition bar
            Row {
                visible: !view.isArmed
                spacing: 10
                anchors.verticalCenter: parent.verticalCenter

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: Theme.modern && purgeBtn.visible && purgeBtn.hovered
                    text: "HOLD TO PURGE"
                    color: Theme.warn
                    font.family: Theme.fontDisplay
                    font.pixelSize: Theme.szMicro
                    font.letterSpacing: Theme.trkLabel
                    font.capitalization: Theme.labelCase
                }

                Btn {
                    id: purgeBtn
                    visible: !!view.selLive
                    text: "PURGE"
                    jp: "排除"
                    tint: Theme.alert
                    holdMs: Theme.modern ? 650 : 0
                    implicitHeight: 32
                    onClicked: view.trigger(view.sel, true)
                    onHeld: view.teardown(view.sel)
                }

                Btn {
                    text: "TERMINAL"
                    jp: "端末"
                    implicitHeight: 32
                    onClicked: view.openTerminal(view.sel)
                }

                Btn {
                    text: view.selLive ? "FOCUS SHARD" : "LAUNCH SHARD"
                    jp: view.selLive ? "同調" : "点火"
                    active: true
                    tint: Theme.accent
                    implicitHeight: 32
                    onClicked: view.trigger(view.sel, false)
                }
            }
        }
    }
}
