import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Services.Pipewire
import Quickshell.Services.Mpris
import Quickshell.Bluetooth
import "./common"

Item {
    id: view
    anchors.fill: parent

    readonly property string panelTitle: "CONTROL"
    readonly property string panelJp: "制御"
    readonly property string panelHint: "← →  VOLUME       M  MUTE       ESC  CLOSE"
    readonly property int panelWidth: Theme.panelL
    readonly property int panelHeight: -1          // fit content; see deck targetH
    implicitHeight: contentCol.implicitHeight
    readonly property string placement: "center"

    signal closeRequested()

    // ---- Audio Service ---------------------------------------------------
    PwObjectTracker { objects: [Pipewire.defaultAudioSink, Pipewire.defaultAudioSource] }
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var sinkAudio: sink ? sink.audio : null
    readonly property real volume: sinkAudio ? sinkAudio.volume : 0
    readonly property bool muted: sinkAudio ? sinkAudio.muted : false

    function setVolume(v: real): void {
        if (view.sinkAudio) view.sinkAudio.volume = Math.max(0, Math.min(1, v));
    }

    readonly property var source: Pipewire.defaultAudioSource
    readonly property var srcAudio: source ? source.audio : null
    readonly property real micVolume: srcAudio ? srcAudio.volume : 0
    readonly property bool micMuted: srcAudio ? srcAudio.muted : false

    // ---- Media -----------------------------------------------------------
    readonly property var players: Mpris.players.values
    readonly property var player: players.find(p => p.isPlaying) ?? (players[0] ?? null)

    // ---- Network ---------------------------------------------------------
    readonly property var netDevices: Networking.devices.values
    readonly property var wifiDevice: netDevices.find(d => d.type === DeviceType.Wifi) ?? null

    readonly property var wifiNetworks: {
        if (!view.wifiDevice || !view.wifiDevice.networks) return [];
        const list = view.wifiDevice.networks.values.slice();
        list.sort((a, b) => (b.signalStrength ?? 0) - (a.signalStrength ?? 0));
        return list.slice(0, 6);
    }

    Binding {
        target: view.wifiDevice
        property: "scannerEnabled"
        value: view.visible
        when: view.wifiDevice !== null
    }

    property var pendingNet: null
    property string psk: ""

    function joinPending(): void {
        if (!view.pendingNet || view.psk === "") return;
        view.pendingNet.connectWithPsk(view.psk);
        view.pendingNet = null;
        view.psk = "";
    }

    // ---- Bluetooth -------------------------------------------------------
    readonly property var btAdapter: Bluetooth.defaultAdapter
    readonly property var btDevices: {
        const list = Bluetooth.devices.values.slice();
        list.sort((a, b) => (b.connected - a.connected) || (b.paired - a.paired));
        return list.slice(0, 6);
    }

    function btLabel(d): string {
        if (d.connected) return d.batteryAvailable
            ? "CONNECTED  " + Math.round(d.battery * 100) + "%" : "CONNECTED";
        if (d.pairing) return "PAIRING";
        return d.paired ? "PAIRED" : "NEW";
    }

    // ---- Notifications ---------------------------------------------------
    property var notif: ({ dnd: false, count: 0, recent: [] })

    Process {
        id: notifQuery
        command: ["qs", "-c", "notify", "ipc", "call", "notify", "state"]
        stdout: SplitParser {
            onRead: line => {
                try { view.notif = JSON.parse(line); } catch (e) { }
            }
        }
    }

    Process {
        id: notifCmd
        onExited: notifQuery.running = true
    }

    function notifCall(fn: string): void {
        notifCmd.command = ["qs", "-c", "notify", "ipc", "call", "notify", fn];
        notifCmd.running = true;
    }

    // ---- Session Actions -------------------------------------------------
    property string armed: ""

    // Cyber 26 arms on the first press and fires on the second; Modern Cyber
    // fires a held button (Btn.holdMs) straight through run().
    function session(key: string, cmd: var): void {
        if (view.armed !== key) { view.armed = key; return; }
        view.run(cmd);
    }
    function run(cmd: var): void {
        Quickshell.execDetached(cmd);
        view.closeRequested();
    }

    // ---- Lifecycle Activation --------------------------------------------
    function onActivated(): void {
        notifQuery.running = true;
        view.armed = "";
        view.pendingNet = null;
        view.psk = "";
    }

    function handleKey(event): void {
        if (pskIn.activeFocus) return;
        if (event.key === Qt.Key_Left)  { view.setVolume(view.volume - 0.05); event.accepted = true; }
        if (event.key === Qt.Key_Right) { view.setVolume(view.volume + 0.05); event.accepted = true; }
        if (event.key === Qt.Key_M && view.sinkAudio) {
            view.sinkAudio.muted = !view.sinkAudio.muted; event.accepted = true;
        }
        if (event.key !== Qt.Key_Escape) view.armed = "";
    }

    // No header pills: VOL / NET / BT / NOTIF repeated the sections below.
    property Component headerComponent: null

    // Modern Cyber's level, read like an instrument: a zero-padded mono
    // numeral (`061`, the padding ghosted) that decodes when it changes and
    // counts up on entry, its name, the device it is, and the meter's line.
    component Hero: Column {
        id: lvl
        property real   level: 0
        property bool   off: false
        property string name
        property string source: ""
        spacing: Theme.gap

        // What the numeral shows: the level, scaled by `p` while it counts up.
        // A fraction, not a from/to: a view made this instant gets its level
        // a moment after the count starts, and still counts up to it.
        property real p: 1
        readonly property real shown: lvl.level * lvl.p
        function count() { counter.restart(); }
        NumberAnimation {
            id: counter
            target: lvl; property: "p"; from: 0; to: 1
            duration: Theme.countMs; easing.type: Easing.OutCubic
        }

        Row {
            id: numeral
            readonly property string digits: String(Math.max(0, Math.round(lvl.shown * 100))).padStart(3, "0")
            readonly property int lead: digits.length - String(Math.max(0, Math.round(lvl.shown * 100))).length
            Text {
                text: numeral.digits.slice(0, numeral.lead)
                color: Theme.text
                opacity: 0.16
                font.family: Theme.fontMono
                font.pixelSize: Theme.szHero
                font.weight: Font.Thin
            }
            GlitchText {
                digits: true
                decode: !counter.running
                text: numeral.digits.slice(numeral.lead)
                color: lvl.off ? Theme.dim : Theme.text
                fontFamily: Theme.fontMono
                pixelSize: Theme.szHero
                letterSpacing: 0
                weight: Font.Thin
            }
        }
        Text {
            text: lvl.off ? lvl.name + " · muted" : lvl.name
            color: lvl.off ? Theme.warn : Theme.dim
            font.family: Theme.fontDisplay
            font.pixelSize: Theme.szBody
            font.letterSpacing: Theme.trkLabel
        }
        Text {
            width: 200
            elide: Text.ElideRight
            text: "% · " + lvl.source
            color: Theme.faint
            font.family: Theme.fontMono
            font.pixelSize: Theme.szMicro
        }
        Item { width: 1; height: Theme.gap }
        Meter {
            segs: 24
            lineWidth: 200
            pct: Math.round(lvl.level * 100)
            barColor: lvl.off ? Theme.dim : Theme.accent
            glow: !lvl.off
        }
    }

    // Once per arrival (the deck's entered()): the numerals count up and the
    // list rows come in one after another. Modern Cyber, with motion on.
    property int entry: 0
    function onEntered(): void {
        if (!Theme.modern || !Theme.motion) return;
        view.entry++;
        outHero.count();
        micHero.count();
    }
    function nodeName(n): string {
        return n ? (n.nickname || n.description || n.name || "") : "";
    }

    // ---- Scrollable Content Body -----------------------------------------
    Flickable {
        id: scroll
        anchors.fill: parent
        contentWidth: width
        contentHeight: contentCol.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: contentCol
            width: scroll.width
            spacing: Theme.modern ? Theme.pad : 16

            // ================= AUDIO =================
            Section { label: "AUDIO"; jp: "音響" }

            // Monolith: output and mic as hero numerals, the keys at the right.
            Item {
                visible: Theme.modern
                width: parent.width
                height: heroes.height

                Row {
                    id: heroes
                    spacing: Theme.bay
                    Hero { id: outHero; level: view.volume; off: view.muted; name: "output"; source: view.nodeName(view.sink) }
                    Hero { id: micHero; visible: view.source !== null; level: view.micVolume; off: view.micMuted; name: "mic"; source: view.nodeName(view.source) }
                }
                Row {
                    anchors { right: parent.right; bottom: parent.bottom; bottomMargin: 10 }
                    spacing: Theme.pad
                    Btn {
                        text: "MUTE"; jp: "消音"
                        active: view.muted
                        tint: Theme.warn
                        onClicked: if (view.sinkAudio) view.sinkAudio.muted = !view.sinkAudio.muted
                    }
                    Btn { text: "−"; onClicked: view.setVolume(view.volume - 0.05) }
                    Btn { text: "+"; onClicked: view.setVolume(view.volume + 0.05) }
                    Btn {
                        visible: view.source !== null
                        text: "MIC"; jp: "録音"
                        active: view.micMuted
                        tint: Theme.warn
                        onClicked: if (view.srcAudio) view.srcAudio.muted = !view.srcAudio.muted
                    }
                }
            }

            Row {
                visible: !Theme.modern
                width: parent.width
                spacing: 16

                Meter {
                    anchors.verticalCenter: parent.verticalCenter
                    segs: 24
                    pct: Math.round(view.volume * 100)
                    barColor: view.muted ? Theme.dim : Theme.accent
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 60
                    text: view.muted ? "MUTED" : Math.round(view.volume * 100) + "%"
                    color: view.muted ? Theme.warn : Theme.text
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.szValue
                }
                Btn {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "MUTE"; jp: "消音"
                    active: view.muted
                    tint: Theme.warn
                    onClicked: if (view.sinkAudio) view.sinkAudio.muted = !view.sinkAudio.muted
                }
                Btn {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "−"
                    onClicked: view.setVolume(view.volume - 0.05)
                }
                Btn {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "+"
                    onClicked: view.setVolume(view.volume + 0.05)
                }
            }

            // Microphone Source Row
            Row {
                width: parent.width
                spacing: 16
                visible: view.source !== null && !Theme.modern

                Meter {
                    anchors.verticalCenter: parent.verticalCenter
                    segs: 24
                    pct: Math.round(view.micVolume * 100)
                    barColor: view.micMuted ? Theme.dim : Theme.accent
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 60
                    text: view.micMuted ? "MUTED" : Math.round(view.micVolume * 100) + "%"
                    color: view.micMuted ? Theme.warn : Theme.text
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.szValue
                }
                Btn {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "MIC"; jp: "録音"
                    active: view.micMuted
                    tint: Theme.warn
                    onClicked: if (view.srcAudio) view.srcAudio.muted = !view.srcAudio.muted
                }
            }

            // ================= MEDIA =================
            Section { label: "MEDIA"; jp: "再生"; visible: view.player !== null }

            Column {
                width: parent.width
                spacing: 8
                visible: view.player !== null

                Text {
                    width: parent.width
                    text: view.player ? (view.player.trackTitle || view.player.identity) : ""
                    color: Theme.text
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.szValue
                    elide: Text.ElideRight
                }
                Row {
                    spacing: 10
                    Btn { text: "◀◀"; onClicked: if (view.player) view.player.previous() }
                    Btn {
                        text: view.player && view.player.isPlaying ? "❚❚" : "▶"
                        jp: view.player && view.player.isPlaying ? "停止" : "再生"
                        active: !!view.player && view.player.isPlaying
                        onClicked: if (view.player) view.player.togglePlaying()
                    }
                    Btn { text: "▶▶"; onClicked: if (view.player) view.player.next() }
                }
            }

            // ============== NOTIFICATIONS ==============
            Row {
                width: parent.width
                Section {
                    label: "NOTIFICATIONS"; jp: "通知"
                    width: parent.width - notifBtns.width
                }
                Row {
                    id: notifBtns
                    anchors.bottom: parent.bottom
                    spacing: 8
                    Btn {
                        text: "DND"; jp: "静音"
                        active: view.notif.dnd
                        tint: Theme.warn
                        onClicked: view.notifCall("dnd")
                    }
                    Btn {
                        text: "CLEAR"; jp: "消去"
                        tint: Theme.alert
                        enabled: view.notif.count > 0
                        onClicked: view.notifCall("clear")
                    }
                    Btn {
                        text: "HISTORY"; jp: "履歴"
                        onClicked: {
                            view.closeRequested();
                            view.notifCall("open");
                        }
                    }
                }
            }

            Column {
                width: parent.width
                spacing: 6

                Text {
                    visible: view.notif.count === 0
                    text: view.notif.dnd ? "DO NOT DISTURB" : "NOTHING HELD"
                    color: view.notif.dnd ? Theme.warn : Theme.dim
                    font.family: Theme.fontDisplay
                    font.pixelSize: Theme.szBody
                    font.letterSpacing: Theme.trkLabel
                    font.capitalization: Theme.labelCase
                }

                Repeater {
                    model: view.notif.recent

                    Row {
                        required property var modelData
                        width: parent.width
                        spacing: 12
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 130
                            text: (modelData.app || "?").toUpperCase()
                            color: Theme.dim
                            font.family: Theme.fontDisplay
                            font.pixelSize: Theme.szMicro
                            font.letterSpacing: Theme.trkLabel
                            font.capitalization: Theme.labelCase
                            elide: Text.ElideRight
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 144
                            text: modelData.summary
                            color: modelData.crit ? Theme.alert : Theme.text
                            font.family: Theme.fontDisplay
                            font.pixelSize: Theme.szBody
                            elide: Text.ElideRight
                        }
                    }
                }
            }

            // ================= NETWORK =================
            Row {
                width: parent.width
                Section { label: "NETWORK"; jp: "通信"; width: parent.width - wifiBtn.width }
                Btn {
                    id: wifiBtn
                    anchors.bottom: parent.bottom
                    text: Networking.wifiEnabled ? "WIFI ON" : "WIFI OFF"
                    jp: "無線"
                    active: Networking.wifiEnabled
                    onClicked: Networking.wifiEnabled = !Networking.wifiEnabled
                }
            }

            // Monolith: the rail rests on the connected network and follows the
            // pointer; Cyber 26 lights the connected row instead.
            Item {
                id: netList
                width: parent.width
                height: netCol.height
                visible: Networking.wifiEnabled
                property int hot: -1
                readonly property int lit: view.wifiNetworks.findIndex(n => n.connected)

                Rail {
                    visible: Theme.modern
                    index: netList.hot >= 0 ? netList.hot : netList.lit
                    pitch: 29
                    span: 26
                }

                Column {
                    id: netCol
                    width: parent.width
                    spacing: 3

                    Repeater {
                        model: view.wifiNetworks
                        Rectangle {
                            id: netRow
                            required property var modelData
                            required property int index
                            width: parent.width
                            height: 26
                            color: modelData.connected && !Theme.modern ? Theme.layer2 : "transparent"

                            Arrive { target: netRow; index: netRow.index; entry: view.entry }

                            Rectangle {
                                visible: !Theme.modern
                                width: 2; height: parent.height
                                color: modelData.connected ? Theme.accent : "transparent"
                            }
                            Text {
                                x: 14
                                anchors.verticalCenter: parent.verticalCenter
                                text: modelData.name || "(hidden network)"
                                color: modelData.connected ? Theme.accent
                                     : modelData.known ? Theme.text : Theme.dim
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.szBody
                            }
                            Row {
                                anchors.right: parent.right
                                anchors.rightMargin: 12
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 12
                                Meter {
                                    anchors.verticalCenter: parent.verticalCenter
                                    segs: 5
                                    pct: Math.round((modelData.signalStrength || 0) * 100)
                                    barColor: modelData.connected ? Theme.accent : Theme.dim
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 92
                                    horizontalAlignment: Text.AlignRight
                                    text: modelData.connected ? "CONNECTED"
                                        : modelData.known ? "KNOWN"
                                        : view.pendingNet === modelData ? "ENTER KEY"
                                        : "NEEDS KEY"
                                    color: modelData.connected ? Theme.accent : Theme.dim
                                    font.family: Theme.fontDisplay
                                    font.pixelSize: Theme.szMicro
                                    font.letterSpacing: Theme.trkLabel
                                    font.capitalization: Theme.labelCase
                                }
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                hoverEnabled: true
                                onContainsMouseChanged: netList.hot = containsMouse ? index : netList.hot === index ? -1 : netList.hot
                                onClicked: {
                                    if (modelData.connected) modelData.disconnect();
                                    else if (modelData.known) modelData.connect();
                                    else {
                                        view.pendingNet = modelData;
                                        view.psk = "";
                                        pskIn.forceActiveFocus();
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Wi-Fi Password Input Box
            Item {
                width: parent.width
                height: 36
                visible: view.pendingNet !== null

                Corners { visible: !Theme.modern; anchors.fill: parent; arm: 8 }
                // Modern Cyber: you type here, so it is a sunken well; the
                // buttons beside it stay raised.
                Rectangle {
                    visible: Theme.modern
                    width: pskRow.x + joinBtn.x - Theme.pad
                    height: parent.height
                    radius: Theme.ctlRadius
                    color: Theme.sunken
                    border.width: pskIn.activeFocus ? 1 : 0
                    border.color: Theme.accentEdge
                    Glow { edge: true; radius: parent.radius; on: pskIn.activeFocus; spread: 12 }
                }

                Row {
                    id: pskRow
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 10
                    spacing: 12

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: view.pendingNet ? (view.pendingNet.name || "(hidden)") : ""
                        color: Theme.accent
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.szBody
                    }
                    Item {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 310
                        height: 20

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: view.psk.length === 0
                            text: Theme.modern ? "PASSWORD" : "PASSWORD  合言葉"
                            color: Theme.dim
                            font.family: Theme.fontDisplay
                            font.pixelSize: Theme.szBody
                            font.letterSpacing: Theme.trkLabel
                            font.capitalization: Theme.labelCase
                        }
                        Row {
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 6
                            visible: view.psk.length > 0
                            Repeater {
                                model: Math.min(view.psk.length, 40)
                                Rectangle { width: 4; height: 4; color: Theme.accent }
                            }
                        }
                        TextInput {
                            id: pskIn
                            anchors.fill: parent
                            opacity: 0
                            echoMode: TextInput.Password
                            text: view.psk
                            onTextChanged: view.psk = text
                            onAccepted: view.joinPending()
                            Keys.onEscapePressed: { view.pendingNet = null; view.psk = ""; }
                        }
                    }
                    Btn {
                        id: joinBtn
                        anchors.verticalCenter: parent.verticalCenter
                        text: "JOIN"; jp: "接続"
                        enabled: view.psk.length > 0
                        onClicked: view.joinPending()
                    }
                    Btn {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "CANCEL"; jp: "取消"
                        tint: Theme.alert
                        onClicked: { view.pendingNet = null; view.psk = ""; }
                    }
                }
            }

            // ================= BLUETOOTH =================
            Row {
                width: parent.width
                Section { label: "BLUETOOTH"; jp: "青歯"; width: parent.width - btRow.width }
                Row {
                    id: btRow
                    anchors.bottom: parent.bottom
                    spacing: 8
                    Btn {
                        text: "SCAN"; jp: "探索"
                        enabled: !!view.btAdapter && view.btAdapter.enabled
                        active: !!view.btAdapter && view.btAdapter.discovering
                        onClicked: {
                            const a = view.btAdapter;
                            if (a && a.enabled) a.discovering = !a.discovering;
                        }
                    }
                    Btn {
                        text: view.btAdapter && view.btAdapter.enabled ? "BT ON" : "BT OFF"
                        jp: "電源"
                        active: !!view.btAdapter && view.btAdapter.enabled
                        onClicked: if (view.btAdapter) view.btAdapter.enabled = !view.btAdapter.enabled
                    }
                }
            }

            Item {
                id: btList
                width: parent.width
                height: btCol.height
                visible: !!view.btAdapter && view.btAdapter.enabled
                property int hot: -1
                readonly property int lit: view.btDevices.findIndex(d => d.connected)

                Rail {
                    visible: Theme.modern
                    index: btList.hot >= 0 ? btList.hot : btList.lit
                    pitch: 29
                    span: 26
                }

                Column {
                    id: btCol
                    width: parent.width
                    spacing: 3

                    Repeater {
                        model: view.btDevices
                        Rectangle {
                            id: btItem
                            required property var modelData
                            required property int index
                            width: parent.width
                            height: 26
                            color: modelData.connected && !Theme.modern ? Theme.layer2 : "transparent"

                            Arrive { target: btItem; index: btItem.index; entry: view.entry }

                            Rectangle {
                                visible: !Theme.modern
                                width: 2; height: parent.height
                                color: modelData.connected ? Theme.accent : "transparent"
                            }
                            Text {
                                x: 14
                                anchors.verticalCenter: parent.verticalCenter
                                text: modelData.name || modelData.address || "Peripheral"
                                color: modelData.connected ? Theme.accent
                                     : modelData.paired ? Theme.text : Theme.dim
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.szBody
                            }
                            Text {
                                anchors.right: parent.right
                                anchors.rightMargin: 12
                                anchors.verticalCenter: parent.verticalCenter
                                text: view.btLabel(modelData)
                                color: modelData.connected ? Theme.accent : Theme.dim
                                font.family: Theme.fontDisplay
                                font.pixelSize: Theme.szMicro
                                font.letterSpacing: Theme.trkLabel
                                font.capitalization: Theme.labelCase
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: modelData.paired ? Qt.PointingHandCursor : Qt.ArrowCursor
                                hoverEnabled: true
                                onContainsMouseChanged: btList.hot = containsMouse ? index : btList.hot === index ? -1 : btList.hot
                                onClicked: if (modelData.paired) modelData.connected = !modelData.connected
                            }
                        }
                    }
                }
            }

            // ================= SESSION =================
            Section { label: "SESSION"; jp: "終了" }

            Row {
                width: parent.width
                spacing: 10

                Btn {
                    text: "LOCK"; jp: "施錠"
                    onClicked: {
                        Quickshell.execDetached(["qs", "-c", "lock", "ipc", "call", "lock", "engage"]);
                        view.closeRequested();
                    }
                }
                Btn {
                    id: logoutBtn
                    text: view.armed === "logout" ? "CONFIRM" : "LOG OUT"
                    jp: "退出"
                    active: view.armed === "logout"
                    tint: Theme.warn
                    holdMs: Theme.modern ? 600 : 0
                    onClicked: view.session("logout", ["uwsm", "stop"])
                    onHeld: view.run(["uwsm", "stop"])
                }
                Btn {
                    id: suspendBtn
                    text: view.armed === "suspend" ? "CONFIRM" : "SUSPEND"
                    jp: "休止"
                    active: view.armed === "suspend"
                    holdMs: Theme.modern ? 600 : 0
                    onClicked: view.session("suspend", ["systemctl", "suspend"])
                    onHeld: view.run(["systemctl", "suspend"])
                }
                Btn {
                    id: rebootBtn
                    text: view.armed === "reboot" ? "CONFIRM" : "REBOOT"
                    jp: "再起動"
                    active: view.armed === "reboot"
                    tint: Theme.warn
                    holdMs: Theme.modern ? 600 : 0
                    onClicked: view.session("reboot", ["systemctl", "reboot"])
                    onHeld: view.run(["systemctl", "reboot"])
                }
                Btn {
                    id: offBtn
                    text: view.armed === "poweroff" ? "CONFIRM" : "POWER OFF"
                    jp: "電源断"
                    active: view.armed === "poweroff"
                    tint: Theme.alert
                    holdMs: Theme.modern ? 600 : 0
                    onClicked: view.session("poweroff", ["systemctl", "poweroff"])
                    onHeld: view.run(["systemctl", "poweroff"])
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: Theme.modern ? logoutBtn.hovered || suspendBtn.hovered || rebootBtn.hovered || offBtn.hovered
                                          : view.armed !== ""
                    text: Theme.modern ? "HOLD TO CONFIRM" : "PRESS AGAIN TO CONFIRM"
                    color: Theme.warn
                    font.family: Theme.fontDisplay
                    font.pixelSize: Theme.szMicro
                    font.letterSpacing: Theme.trkLabel
                    font.capitalization: Theme.labelCase
                }
            }

            // Bottom Spacing Margin
            Item { width: parent.width; height: 10 }
        }
    }
}
