//@ pragma IconTheme breeze-dark
// Unified Modal Deck Host: Apple x Cyberpunk Floating Neural-Glass Morphism Deck.
//
// Consolidates floating modal panels into a single, high-performance Quickshell daemon
// with a persistent glass chassis that glides and resizes between views
// (Easing.OutCubic; bounce is reserved for the island).
//
// Panels are the views/ files; bin/qs-panel lists the ids. Each is Theme.panelS,
// Theme.panelM or fullBleed wide, centred (notify sits right), and either a
// fixed panelHeight or -1 to fit its content. `edge` (brief) is the whole
// screen, bare.
//
// IPC Interface:
//   qs -c deck ipc call deck toggle <panelName>
//   qs -c deck ipc call deck open <panelName>
//   qs -c deck ipc call deck close
//   qs -c deck ipc call deck order "<line>"     as if typed into the conduit

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "./common"
import "./views"

ShellRoot {
    id: root

    // ---- State & Navigation ----------------------------------------------
    property string activePanelId: ""
    property string previousPanelId: ""
    property bool isOpen: false
    property var activeView: null

    // Cache of instantiated view items for instant <1ms zero-latency morphing
    property var viewCache: ({})

    function getView(id: string): Item {
        if (root.viewCache[id]) return root.viewCache[id];
        return null;
    }

    function placementFor(id: string): string {
        const item = root.getView(id);
        if (item && item.placement) return item.placement;
        if (id === "launcher") return "bottom";
        if (id === "notify") return "right";
        return "center";
    }

    function defaultWidthFor(id: string): int {
        const item = root.getView(id);
        if (item && item.panelWidth) return item.panelWidth;
        if (id === "launcher") return 680;
        if (id === "notify") return Theme.panelS;
        if (id === "forge" || id === "dev") return Theme.panelL;
        return 1080;
    }

    function defaultHeightFor(id: string): int {
        const item = root.getView(id);
        if (item) {
            if (item.fullBleed) return winH - 96;
            const h = item.panelHeight;
            return h > 0 ? h : Math.min(item.implicitHeight + root.chrome, winH - 96);
        }
        if (id === "launcher") return 44;
        return 560;
    }

    function isBareFor(id: string): bool {
        const item = root.getView(id);
        if (item && item.bare !== undefined) return !!item.bare;
        if (id === "launcher") return true;
        return false;
    }

    function restoreFocus(): void {
        keyCatch.forceActiveFocus();
        const item = root.getView(root.activePanelId);
        if (item && typeof item.onActivated === "function") {
            item.onActivated();
        }
    }

    // Once per arrival (open or switch), unlike onActivated, which a click on
    // the background or an Esc also runs: a view's entrance animation goes here.
    function entered(item): void {
        if (item && typeof item.onEntered === "function") item.onEntered();
    }

    function openDeck(id: string): void {
        const targetId = id || "control";
        root.conduitStatus = "";
        root.previousPanelId = "";
        root.activePanelId = targetId;

        // Ensure target loader is active
        root.ensureLoader(targetId);

        // Calculate initial launch coordinates
        const item = root.getView(targetId);
        root.activeView = item;

        let sx = 0;
        let sy = 24;
        const place = root.placementFor(targetId);
        if (place === "top") sy = -48;
        else if (place === "bottom") sy = 56;
        else if (place === "right") sx = 32;
        else if (place === "left") sx = -32;
        else if (place === "spotlight") sy = -12;

        chassisSlide.x = sx;
        chassisSlide.y = sy;
        chassis.scale = 0.965;
        chassis.opacity = 0.0;
        scrimRect.opacity = 0.0;

        openAnim.fromX = sx;
        openAnim.fromY = sy;
        openAnim.restart();

        unmap.stop();
        win.visible = true;
        root.isOpen = true;

        chassis.glitch();
        root.entered(item);
        root.restoreFocus();
        Qt.callLater(root.restoreFocus);
    }

    function morphTo(id: string): void {
        if (root.activePanelId === id) return;
        root.conduitStatus = "";

        root.previousPanelId = root.activePanelId;
        root.activePanelId = id;

        root.ensureLoader(id);
        const item = root.getView(id);
        root.activeView = item;
        scrimRect.opacity = root.targetScrim;

        // Crossfade content smoothly
        crossfadeAnim.restart();

        chassis.glitch();
        root.entered(item);
        root.restoreFocus();
        Qt.callLater(root.restoreFocus);
    }

    function closeDeck(): void {
        if (!root.isOpen) return;
        closeAnim.restart();
    }

    function ensureLoader(id: string): void {
        if (id === "control") loaderControl.active = true;
        else if (id === "music") loaderMusic.active = true;
        else if (id === "cyberpad") loaderCyberpad.active = true;
        else if (id === "keys") loaderKeys.active = true;
        else if (id === "clip") loaderClip.active = true;
        else if (id === "todo") loaderTodo.active = true;
        else if (id === "sensor") loaderSensor.active = true;
        else if (id === "radar") loaderRadar.active = true;
        else if (id === "dev") loaderDev.active = true;
        else if (id === "nodemap") loaderNodemap.active = true;
        else if (id === "expose") loaderExpose.active = true;
        else if (id === "palette") loaderPalette.active = true;
        else if (id === "launcher") loaderLauncher.active = true;
        else if (id === "notify") loaderNotify.active = true;
        else if (id === "spectrum") loaderSpectrum.active = true;
        else if (id === "forge") loaderForge.active = true;
        else if (id === "brief") loaderBrief.active = true;
    }

    // ---- The conduit ------------------------------------------------------
    // The chassis' bottom line. A verb (a hint with one key behind it) is
    // pressed as that key, into the view. A typed line is, in order: a panel
    // to morph to, a verb by its label or key, an app and an order for qs-do,
    // or else a query for the launcher.
    readonly property var panelIds: ["control", "music", "cyberpad", "keys", "clip", "todo", "sensor", "radar",
                                     "dev", "nodemap", "expose", "palette", "launcher", "notify", "spectrum", "forge", "brief"]
    property string conduitStatus: ""

    function press(key: string): void {
        const e = chassis.keyEvent(key);
        if (!e) return;
        if (e.key === Qt.Key_Escape) { root.closeDeck(); return; }
        // Not restoreFocus: a view's onActivated resets it (a filter, an armed
        // kill), and K-then-K must reach Radar as two presses of one arm.
        if (root.activeView && typeof root.activeView.handleKey === "function") root.activeView.handleKey(e);
    }

    function order(line: string): void {
        const t = line.trim(), lt = t.toLowerCase(), w = t.split(/\s+/);
        root.conduitStatus = "";
        if (t === "") return;
        if (w.length === 1 && root.panelIds.indexOf(lt) >= 0) { root.morphTo(lt); return; }
        const live = chassis.verbs.filter(v => !v.inert);
        const exact = live.filter(v => v.label.toLowerCase() === lt || v.key.toLowerCase() === lt);
        const prefix = live.filter(v => v.label.toLowerCase().startsWith(lt));
        const v = exact.length ? exact[0] : prefix.length === 1 ? prefix[0] : null;
        if (v) { root.press(v.key); return; }
        doProc.line = t;
        doProc.command = ["sh", "-c", '"$0" "$@" 2>&1; echo "rc=$?"',
                          Quickshell.env("HOME") + "/.config/hypr/bin/qs-do"].concat(w);
        doProc.running = true;
    }

    // qs-do is the authority on app names; "no app called" means the line
    // was not for an app, and the launcher gets it.
    Process {
        id: doProc
        property string line
        stdout: StdioCollector {
            onStreamFinished: {
                const out = text.trim(), rc = (/rc=(\d+)$/.exec(out) || [0, "1"])[1];
                if (rc === "0") { root.closeDeck(); return; }
                if (/no app called/.test(out)) {
                    root.ensureLoader("launcher");
                    const l = root.getView("launcher");
                    if (l) l.seedText = doProc.line;
                    root.morphTo("launcher");
                    return;
                }
                root.conduitStatus = out.replace(/\nrc=\d+$/, "").replace(/^qs-do: /, "").toUpperCase();
            }
        }
    }

    // ---- IPC Handler -----------------------------------------------------
    IpcHandler {
        target: "deck"

        function toggle(id: string): void {
            const targetId = id && id !== "" ? id : "control";
            if (!root.isOpen) {
                root.openDeck(targetId);
            } else if (root.activePanelId === targetId) {
                root.closeDeck();
            } else {
                root.morphTo(targetId);
            }
        }

        function open(id: string): void {
            const targetId = id && id !== "" ? id : "control";
            if (!root.isOpen) root.openDeck(targetId);
            else root.morphTo(targetId);
        }

        function close(): void {
            root.closeDeck();
        }

        // The conduit's Enter, from outside: a panel, a verb, an app order,
        // or a launcher query.
        function order(line: string): void {
            if (!root.isOpen) root.openDeck("control");
            root.order(line);
        }

        function current(): string {
            return root.isOpen ? root.activePanelId : "closed";
        }

        function notifChanged(): void {
            if (root.activePanelId === "notify") {
                const item = root.getView("notify");
                if (item && typeof item.refresh === "function") {
                    item.refresh();
                }
            }
        }
    }

    // ---- Geometry Target Bindings ----------------------------------------
    readonly property int winW: win.width > 0 ? win.width : 2560
    readonly property int winH: win.height > 0 ? win.height : 1440

    readonly property bool targetFullBleed: root.activeView ? !!root.activeView.fullBleed : false
    readonly property bool targetEdge: root.activeView ? !!root.activeView.edge : false
    readonly property int targetW: root.activeView ? (targetEdge ? winW : targetFullBleed ? winW - 96 : root.activeView.panelWidth) : root.defaultWidthFor(root.activePanelId)
    // A view may opt out of the deck's framing:
    //   bare: true    no title, rules or footer; the view fills the chassis
    //   scrim: false  leave the desktop undimmed (clicks outside still close)
    //   scrimMode: "none" | "dim" | "opaque"
    property string scrimMode: "none"
    readonly property bool targetBare: root.isBareFor(root.activePanelId)
    readonly property string targetScrimMode: {
        if (root.activeView && root.activeView.scrimMode !== undefined) return root.activeView.scrimMode;
        if (root.activeView && root.activeView.scrim === false) return "none";
        if (root.activePanelId === "launcher") return "none";
        return root.scrimMode;
    }
    readonly property real targetScrim: {
        if (root.targetScrimMode === "none") return 0.0;
        if (root.targetScrimMode === "opaque") return 0.95;
        if (root.targetScrimMode === "dim") return 0.60;
        return 0.0;
    }

    // panelHeight -1 = fit the view's implicitHeight, as Panel.qml's -1 does.
    // chrome: the height of everything around the body, from Chrome itself.
    readonly property int chrome: chassis.chrome
    readonly property int targetH: root.activeView ? (targetEdge ? winH : targetFullBleed ? winH - 96 : (root.activeView.panelHeight > 0 ? root.activeView.panelHeight : Math.min(root.activeView.implicitHeight + root.chrome, winH - 96))) : root.defaultHeightFor(root.activePanelId)
    readonly property string targetPlacement: root.placementFor(root.activePanelId)

    readonly property real targetX: {
        if (targetEdge) return 0;
        if (targetPlacement === "right") return winW - targetW - 14;
        if (targetPlacement === "left") return 14;
        return (winW - targetW) / 2;
    }

    readonly property real targetY: {
        if (targetEdge) return 0;
        if (targetPlacement === "top") return 48;
        // Fixed top edge, so a view that grows (the launcher as results
        // arrive) grows downward instead of re-centring.
        if (targetPlacement === "spotlight") return Math.round(winH * 0.22);
        if (targetPlacement === "bottom") return winH - targetH - 48;
        return (winH - targetH) / 2;
    }

    // ---- Window Surface --------------------------------------------------
    PanelWindow {
        id: win
        visible: false
        WlrLayershell.namespace: "quickshell:deck"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        color: "transparent"
        anchors { top: true; bottom: true; left: true; right: true }

        onVisibleChanged: {
            if (visible) root.restoreFocus();
        }

        // Global Backdrop Scrim
        Rectangle {
            id: scrimRect
            anchors.fill: parent
            color: Theme.bg
            opacity: 0.0

            Behavior on opacity {
                NumberAnimation { duration: Theme.easeMs; easing.type: Easing.OutQuad }
            }

            MouseArea {
                anchors.fill: parent
                onClicked: root.closeDeck()
            }
        }

        // Global Key Interceptor
        Item {
            id: keyCatch
            anchors.fill: parent
            focus: true

            Keys.priority: Keys.BeforeItem
            Keys.onEscapePressed: event => {
                root.closeDeck();
                event.accepted = true;
            }

            Keys.onPressed: event => {
                if (event.key === Qt.Key_Escape) {
                    root.closeDeck();
                    event.accepted = true;
                    return;
                }
                if (event.key === Qt.Key_K && (event.modifiers & Qt.ControlModifier) && !root.targetBare) {
                    chassis.focusConduit();
                    event.accepted = true;
                    return;
                }
                if (root.activeView && typeof root.activeView.handleKey === "function") {
                    root.activeView.handleKey(event);
                }
            }

            // =================================================================
            // ---- MORPHING GLASS CHASSIS -------------------------------------
            // =================================================================
            Chrome {
                id: chassis
                x: root.targetX
                y: root.targetY
                width: root.targetW
                height: root.targetH
                transform: Translate {
                    id: chassisSlide
                    x: 0
                    y: 0
                }
                title: root.activeView ? root.activeView.panelTitle : "DECK"
                jp: root.activeView ? root.activeView.panelJp : "卓"
                hint: root.activeView ? root.activeView.panelHint : "ESC  CLOSE"
                bare: root.targetBare
                dark: root.targetScrim === 0
                typing: true
                status: root.conduitStatus
                mark: root.panelIds.indexOf(root.activePanelId) < 0 ? ""
                    : root.activePanelId + "·" + String(root.panelIds.indexOf(root.activePanelId) + 1).padStart(2, "0")
                onBackgroundClicked: root.restoreFocus()
                onVerb: key => root.press(key)
                onCommand: line => root.order(line)
                onCleared: root.restoreFocus()

                headerItems: Loader {
                    id: headerSlot
                    sourceComponent: root.activeView ? root.activeView.headerComponent : null
                }

                Behavior on x {
                    enabled: root.isOpen && !openAnim.running && !closeAnim.running
                    NumberAnimation {
                        duration: Theme.morphMs
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on y {
                    enabled: root.isOpen && !openAnim.running && !closeAnim.running
                    NumberAnimation {
                        duration: Theme.morphMs
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on width {
                    enabled: root.isOpen && !openAnim.running && !closeAnim.running
                    NumberAnimation {
                        duration: Theme.morphMs
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on height {
                    enabled: root.isOpen && !openAnim.running && !closeAnim.running
                    NumberAnimation {
                        duration: Theme.morphMs
                        easing.type: Easing.OutCubic
                    }
                }

                // View Close Signal Interceptor
                Connections {
                    target: root.activeView
                    ignoreUnknownSignals: true
                    function onCloseRequested() { root.closeDeck(); }
                }

                // Lazy View Loaders with Caching
                Loader {
                    id: loaderControl
                    anchors.fill: parent
                    active: false
                    asynchronous: false
                    sourceComponent: ControlView {}
                    opacity: root.activePanelId === "control" ? 1.0 : 0.0
                    visible: opacity > 0.01
                    onLoaded: {
                        root.viewCache["control"] = item;
                        if (root.activePanelId === "control") {
                            root.activeView = item;
                            root.restoreFocus();
                        }
                    }
                }

                Loader {
                    id: loaderMusic
                    anchors.fill: parent
                    active: false
                    asynchronous: false
                    sourceComponent: MusicView {}
                    opacity: root.activePanelId === "music" ? 1.0 : 0.0
                    visible: opacity > 0.01
                    onLoaded: {
                        root.viewCache["music"] = item;
                        if (root.activePanelId === "music") {
                            root.activeView = item;
                            root.restoreFocus();
                        }
                    }
                }

                Loader {
                    id: loaderCyberpad
                    anchors.fill: parent
                    active: false
                    asynchronous: false
                    sourceComponent: CyberpadView {}
                    opacity: root.activePanelId === "cyberpad" ? 1.0 : 0.0
                    visible: opacity > 0.01
                    onLoaded: {
                        root.viewCache["cyberpad"] = item;
                        if (root.activePanelId === "cyberpad") {
                            root.activeView = item;
                            root.restoreFocus();
                        }
                    }
                }

                Loader {
                    id: loaderKeys
                    anchors.fill: parent
                    active: false
                    asynchronous: false
                    sourceComponent: KeysView {}
                    opacity: root.activePanelId === "keys" ? 1.0 : 0.0
                    visible: opacity > 0.01
                    onLoaded: {
                        root.viewCache["keys"] = item;
                        if (root.activePanelId === "keys") {
                            root.activeView = item;
                            root.restoreFocus();
                        }
                    }
                }


                Loader {
                    id: loaderClip
                    anchors.fill: parent
                    active: false
                    asynchronous: false
                    sourceComponent: ClipView {}
                    opacity: root.activePanelId === "clip" ? 1.0 : 0.0
                    visible: opacity > 0.01
                    onLoaded: {
                        root.viewCache["clip"] = item;
                        if (root.activePanelId === "clip") {
                            root.activeView = item;
                            root.restoreFocus();
                        }
                    }
                }

                Loader {
                    id: loaderTodo
                    anchors.fill: parent
                    active: false
                    asynchronous: false
                    sourceComponent: TodoView {}
                    opacity: root.activePanelId === "todo" ? 1.0 : 0.0
                    visible: opacity > 0.01
                    onLoaded: {
                        root.viewCache["todo"] = item;
                        if (root.activePanelId === "todo") {
                            root.activeView = item;
                            root.restoreFocus();
                        }
                    }
                }

                Loader {
                    id: loaderSensor
                    anchors.fill: parent
                    active: false
                    asynchronous: false
                    sourceComponent: SensorView {}
                    opacity: root.activePanelId === "sensor" ? 1.0 : 0.0
                    visible: opacity > 0.01
                    onLoaded: {
                        root.viewCache["sensor"] = item;
                        if (root.activePanelId === "sensor") {
                            root.activeView = item;
                            root.restoreFocus();
                        }
                    }
                }

                Loader {
                    id: loaderRadar
                    anchors.fill: parent
                    active: false
                    asynchronous: false
                    sourceComponent: RadarView {}
                    opacity: root.activePanelId === "radar" ? 1.0 : 0.0
                    visible: opacity > 0.01
                    onLoaded: {
                        root.viewCache["radar"] = item;
                        if (root.activePanelId === "radar") {
                            root.activeView = item;
                            root.restoreFocus();
                        }
                    }
                }

                Loader {
                    id: loaderDev
                    anchors.fill: parent
                    active: false
                    asynchronous: false
                    sourceComponent: DevView {}
                    opacity: root.activePanelId === "dev" ? 1.0 : 0.0
                    visible: opacity > 0.01
                    onLoaded: {
                        root.viewCache["dev"] = item;
                        if (root.activePanelId === "dev") {
                            root.activeView = item;
                            root.restoreFocus();
                        }
                    }
                }

                Loader {
                    id: loaderNodemap
                    anchors.fill: parent
                    active: false
                    asynchronous: false
                    sourceComponent: NodemapView {}
                    opacity: root.activePanelId === "nodemap" ? 1.0 : 0.0
                    visible: opacity > 0.01
                    onLoaded: {
                        root.viewCache["nodemap"] = item;
                        if (root.activePanelId === "nodemap") {
                            root.activeView = item;
                            root.restoreFocus();
                        }
                    }
                }

                Loader {
                    id: loaderExpose
                    anchors.fill: parent
                    active: false
                    asynchronous: false
                    sourceComponent: ExposeView {}
                    opacity: root.activePanelId === "expose" ? 1.0 : 0.0
                    visible: opacity > 0.01
                    onLoaded: {
                        root.viewCache["expose"] = item;
                        if (root.activePanelId === "expose") {
                            root.activeView = item;
                            root.restoreFocus();
                        }
                    }
                }

                Loader {
                    id: loaderPalette
                    anchors.fill: parent
                    active: false
                    asynchronous: false
                    sourceComponent: PaletteView {}
                    opacity: root.activePanelId === "palette" ? 1.0 : 0.0
                    visible: opacity > 0.01
                    onLoaded: {
                        root.viewCache["palette"] = item;
                        if (root.activePanelId === "palette") {
                            root.activeView = item;
                            root.restoreFocus();
                        }
                    }
                }


                Loader {
                    id: loaderLauncher
                    anchors.fill: parent
                    active: false
                    asynchronous: false
                    sourceComponent: LauncherView {}
                    opacity: root.activePanelId === "launcher" ? 1.0 : 0.0
                    visible: opacity > 0.01
                    onLoaded: {
                        root.viewCache["launcher"] = item;
                        if (root.activePanelId === "launcher") {
                            root.activeView = item;
                            root.restoreFocus();
                        }
                    }
                }

                Loader {
                    id: loaderNotify
                    anchors.fill: parent
                    active: false
                    asynchronous: false
                    sourceComponent: NotifyView {}
                    opacity: root.activePanelId === "notify" ? 1.0 : 0.0
                    visible: opacity > 0.01
                    onLoaded: {
                        root.viewCache["notify"] = item;
                        if (root.activePanelId === "notify") {
                            root.activeView = item;
                            root.restoreFocus();
                        }
                    }
                }

                Loader {
                    id: loaderSpectrum
                    anchors.fill: parent
                    active: false
                    asynchronous: false
                    sourceComponent: SpectrumView {}
                    opacity: root.activePanelId === "spectrum" ? 1.0 : 0.0
                    visible: opacity > 0.01
                    onLoaded: {
                        root.viewCache["spectrum"] = item;
                        if (root.activePanelId === "spectrum") {
                            root.activeView = item;
                            root.restoreFocus();
                        }
                    }
                }

                Loader {
                    id: loaderForge
                    anchors.fill: parent
                    active: false
                    asynchronous: false
                    sourceComponent: ForgeView {}
                    opacity: root.activePanelId === "forge" ? 1.0 : 0.0
                    visible: opacity > 0.01
                    onLoaded: {
                        root.viewCache["forge"] = item;
                        if (root.activePanelId === "forge") {
                            root.activeView = item;
                            root.restoreFocus();
                        }
                    }
                }

                Loader {
                    id: loaderBrief
                    anchors.fill: parent
                    active: false
                    asynchronous: false
                    sourceComponent: BriefView {}
                    opacity: root.activePanelId === "brief" ? 1.0 : 0.0
                    visible: opacity > 0.01
                    onLoaded: {
                        root.viewCache["brief"] = item;
                        if (root.activePanelId === "brief") {
                            root.activeView = item;
                            root.restoreFocus();
                        }
                    }
                }
            }
        }
    }

    // ---- Animations ------------------------------------------------------
    // Smooth Content Crossfade
    ParallelAnimation {
        id: crossfadeAnim

        NumberAnimation {
            target: chassis.bodyItem
            property: "opacity"
            from: 0.35
            to: 1.0
            duration: Theme.easeMs
            easing.type: Easing.OutQuad
        }
        NumberAnimation {
            target: headerSlot
            property: "opacity"
            from: 0.20
            to: 1.0
            duration: Theme.easeMs
            easing.type: Easing.OutQuad
        }
    }

    // Opening Spring Entrance
    ParallelAnimation {
        id: openAnim
        property real fromX: 0
        property real fromY: 0

        NumberAnimation {
            target: chassisSlide
            property: "x"
            from: openAnim.fromX
            to: 0
            duration: Theme.morphMs
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: chassisSlide
            property: "y"
            from: openAnim.fromY
            to: 0
            duration: Theme.morphMs
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: chassis
            property: "scale"
            from: 0.965
            to: 1.0
            duration: Theme.morphMs
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: chassis
            property: "opacity"
            from: 0.0
            to: 1.0
            duration: Theme.easeMs
            easing.type: Easing.OutQuad
        }
        NumberAnimation {
            target: scrimRect
            property: "opacity"
            from: 0.0
            to: root.targetScrim
            duration: Theme.easeMs
            easing.type: Easing.OutQuad
        }
    }

    // Hyprland fades a closing layer out (fadeLayersOut, ~450ms) on the last
    // frame it was given. Hiding in the same tick the fade reaches 0 left that
    // frame at ~30% -- a ghost of the panel lingering after it closed. So the
    // window unmaps a few frames later, once a fully transparent one is up.
    Timer {
        id: unmap
        interval: 50
        onTriggered: win.visible = false
    }

    // Dismissal Exit
    ParallelAnimation {
        id: closeAnim

        NumberAnimation {
            target: chassisSlide
            property: "y"
            to: (root.targetPlacement === "bottom" ? 44 : (root.targetPlacement === "top" ? -44 : 16))
            duration: Theme.easeMs
            easing.type: Easing.InQuad
        }
        NumberAnimation {
            target: chassisSlide
            property: "x"
            to: (root.targetPlacement === "right" ? 32 : (root.targetPlacement === "left" ? -32 : 0))
            duration: Theme.easeMs
            easing.type: Easing.InQuad
        }
        NumberAnimation {
            target: chassis
            property: "scale"
            to: 0.965
            duration: Theme.easeMs
            easing.type: Easing.InQuad
        }
        NumberAnimation {
            target: chassis
            property: "opacity"
            to: 0.0
            duration: Theme.easeMs
            easing.type: Easing.InQuad
        }
        NumberAnimation {
            target: scrimRect
            property: "opacity"
            to: 0.0
            duration: Theme.easeMs
            easing.type: Easing.InQuad
        }

        onFinished: {
            unmap.restart();
            root.isOpen = false;
            root.activePanelId = "";
            root.activeView = null;
            chassisSlide.x = 0;
            chassisSlide.y = 0;
        }
    }
}
