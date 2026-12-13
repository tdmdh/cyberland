// The idle readout, worn by both idle stages.
//
// Lives in common/ because the two stages are two processes: a layer-shell
// surface and a WlSessionLock cannot coexist in one Wayland client. `idle`
// draws the ambient stage and `lock` the locked one, both from this file.
//
// `active` and `lockIn` are bound by idle (drive the autolock countdown),
// `attempts` by lock. The two stages now look different on purpose: STANDBY is a
// dormant HUD over the untouched art, LOCKED seals the art behind blur and
// puts one chamfered auth module in the middle. Nothing loops: at rest the
// compositor idles (a looping Animation holds it at 144 Hz, see the island
// render-cost note). The countdown is a 1 Hz Timer, the gauge moves every
// 15 s.
//
// Modern Cyber: no scanlines or brackets; a Geist Thin clock that decodes as
// the minute turns; gauges are lit lines; space where the rules were; the
// auth module is the deck's slab (20), its edge lit while you type and red when
// refused (the hazard tape stays), its keys rounded.
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import "."

Item {
    id: ro

    property string state1: "STANDBY"
    property string jp1: "待機"
    property bool   showWork: true
    property bool   auth: false

    // Ambient only: seconds from standby to lock, and whether standby is up.
    property bool   active: true
    property int    lockIn: 300
    property int    elapsed: 0
    onActiveChanged: if (active) elapsed = 0

    focus: ro.auth
    Keys.forwardTo: [field]

    property string entry: ""
    property string note: ""
    property bool   failed: false
    property int    attempts: 0
    signal submitted()
    signal typed(string text)

    readonly property var player: Mpris.players.values.find(p => p.isPlaying) ?? null

    // ---- wallpaper detection (unchanged) ---------------------------------
    property string wallpaper: ""
    FileView {
        path: Quickshell.env("HOME") + "/.cache/hypr/wallpaper-source"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { const t = text().trim(); if (t) ro.wallpaper = t; }
    }
    Process {
        id: swwwQuery
        command: ["swww", "query"]
        stdout: SplitParser {
            onRead: line => {
                const m = /currently displaying: image: (.*)$/.exec(line.trim());
                if (m && m[1]) ro.wallpaper = m[1];
            }
        }
    }
    function refreshWallpaper() { if (!swwwQuery.running) swwwQuery.running = true; }
    Component.onCompleted: refreshWallpaper()

    // ---- ground ----------------------------------------------------------
    // Standby keeps the art readable; lock blurs and drains it so the two
    // states can never be mistaken for each other across a room.
    Image {
        id: bgWall
        anchors.fill: parent
        source: ro.wallpaper !== "" ? "file://" + ro.wallpaper : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
        visible: ro.wallpaper !== "" && !ro.auth
    }
    MultiEffect {
        anchors.fill: parent
        source: bgWall
        visible: ro.auth && ro.wallpaper !== ""
        blurEnabled: true; blur: 1.0; blurMax: 64
        saturation: -0.7
    }
    Rectangle { anchors.fill: parent; color: Theme.bg; opacity: ro.auth ? 0.72 : 0.42 }
    // Vignette toward the readout, so the art stays clean where it lives.
    Rectangle {
        anchors.fill: parent
        visible: !ro.auth
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.35; color: "transparent" }
            GradientStop { position: 1.0;  color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.85) }
        }
    }
    Scanlines { visible: !Theme.modern; opacity: 0.05 }

    // ---- HUD frame -------------------------------------------------------
    Bracket { corner: "tl"; anchors { left: parent.left; top: parent.top; margins: 40 } arm: 34 }
    Bracket { corner: "tr"; anchors { right: parent.right; top: parent.top; margins: 40 } arm: 34 }
    Bracket { corner: "bl"; anchors { left: parent.left; bottom: parent.bottom; margins: 40 } arm: 34 }
    Bracket { corner: "br"; anchors { right: parent.right; bottom: parent.bottom; margins: 40 } arm: 34 }

    // Corner annotations: the frame's rail, read at a glance.
    Row {
        anchors { left: parent.left; top: parent.top; leftMargin: 88; topMargin: 50 }
        spacing: Theme.pad
        Rectangle { width: 6; height: 6; anchors.verticalCenter: parent.verticalCenter
                    radius: Theme.modern ? 3 : 0
                    color: ro.auth ? Theme.alert : Theme.accent
                    Glow { radius: 3; color: parent.color; spread: 10; grow: 1; strength: 0.9 } }
        Tag { label: ro.state1; jp: ro.jp1; size: Theme.szBody }
        Text { text: "//  " + (Theme.modern ? (Sys.host || "--") : (Sys.host || "--").toUpperCase()); color: Theme.faint
               font.family: Theme.fontMono; font.pixelSize: Theme.szMicro
               anchors.verticalCenter: parent.verticalCenter }
    }
    Text {
        anchors { right: parent.right; top: parent.top; rightMargin: 88; topMargin: 48 }
        text: Qt.formatDateTime(ro.now, "yyyy.MM.dd  ddd").toUpperCase()
        color: Theme.dim
        font.family: Theme.fontMono; font.pixelSize: Theme.szBody
        font.letterSpacing: Theme.trkTight
        font.capitalization: Theme.labelCase
    }

    MouseArea { anchors.fill: parent; onClicked: if (ro.auth) field.forceActiveFocus() }

    // ---- shared pieces ---------------------------------------------------
    component Clock: Row {
        id: clock
        property int size: Theme.szDisplay
        readonly property string hh: Qt.formatDateTime(ro.now, Prefs.get("ui.clock24", true) ? "HH" : "h")
        readonly property string mm: Qt.formatDateTime(ro.now, "mm")
        spacing: 0
        Text { visible: !Theme.modern; text: clock.hh; color: Theme.text
               font.family: Theme.fontDisplay; font.pixelSize: parent.size
               font.weight: Font.Medium; font.letterSpacing: Theme.trkDisplay }
        // Modern Cyber: thin, and the digits decode as they turn (a timer for
        // 180ms a minute; nothing loops).
        GlitchText { visible: Theme.modern; digits: true; text: clock.hh; color: Theme.text
                     fontFamily: Theme.fontDisplay; pixelSize: clock.size; weight: Font.Thin
                     letterSpacing: Theme.trkDisplay }
        Text { text: ":"; color: Theme.accent
               font.family: Theme.fontDisplay; font.pixelSize: parent.size
               font.weight: Theme.modern ? Font.Thin : Font.Medium }
        Text { visible: !Theme.modern; text: clock.mm; color: Theme.text
               font.family: Theme.fontDisplay; font.pixelSize: parent.size
               font.weight: Font.Medium; font.letterSpacing: Theme.trkDisplay }
        GlitchText { visible: Theme.modern; digits: true; text: clock.mm; color: Theme.text
                     fontFamily: Theme.fontDisplay; pixelSize: clock.size; weight: Font.Thin
                     letterSpacing: Theme.trkDisplay }
    }
    // Segmented gauge, stepped: the value is quantised to whole cells so it
    // only commits when a cell changes.
    component Gauge: Row {
        property string label; property string jp; property string value
        property int pct: 0; property int segs: 10; property color tint: Theme.level(pct)
        spacing: Theme.pad
        Tag { label: parent.label; jp: parent.jp; width: 92; anchors.verticalCenter: parent.verticalCenter }
        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            // Modern Cyber: one lit line the cells' length.
            Item {
                id: gline
                visible: Theme.modern
                readonly property var g: parent.parent
                anchors.verticalCenter: parent.verticalCenter
                width: gline.g.segs * 10 - 2
                height: 12
                Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 3; radius: 1.5; color: Theme.line2 }
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width * Math.round(gline.g.pct / 100 * gline.g.segs) / gline.g.segs
                    height: 3; radius: 1.5
                    color: gline.g.tint
                    Glow { on: parent.width > 0; radius: 1.5; color: gline.g.tint; spread: 10; grow: 1; strength: 0.9 }
                }
            }
            Repeater {
                model: Theme.modern ? 0 : segs
                Rectangle {
                    required property int index
                    width: 8; height: 12
                    color: index < Math.round(pct / 100 * segs) ? tint : Theme.socket
                    border.width: 1; border.color: Theme.edge
                }
            }
        }
        Text { text: parent.value; color: Theme.text; width: 64
               horizontalAlignment: Text.AlignRight
               font.family: Theme.fontMono; font.pixelSize: Theme.szValue; font.weight: Font.DemiBold
               anchors.verticalCenter: parent.verticalCenter }
    }

    // ---- STANDBY: dormant HUD, bottom-right --------------------------------
    Column {
        visible: !ro.auth
        anchors { right: parent.right; bottom: parent.bottom; rightMargin: 150; bottomMargin: 130 }
        spacing: Theme.gutter

        Row {
            anchors.right: parent.right
            spacing: Theme.gutter
            // Vertical JP, the one big glyph on the screen.
            Column {
                anchors.verticalCenter: parent.verticalCenter
                Repeater {
                    model: ro.jp1.split("")
                    Text { visible: Theme.showJP; required property string modelData; text: modelData
                           color: Theme.accent; opacity: Theme.opacityJP
                           font.family: Theme.fontJP; font.pixelSize: 44; font.weight: Font.Light }
                }
            }
            Rectangle { width: 1; height: 150; color: Theme.line; anchors.verticalCenter: parent.verticalCenter
                        opacity: Theme.modern ? 0 : 1 }
            Clock {}
        }

        Rectangle { anchors.right: parent.right; width: 520; height: 1; color: Theme.line; opacity: Theme.modern ? 0 : 1 }

        Gauge { anchors.right: parent.right; label: "CPU"; jp: "演算"; pct: Math.max(0, Sys.cpu)
                value: Sys.cpu < 0 ? "--" : Sys.cpu + "%" }
        Gauge { anchors.right: parent.right; label: "MEM"; jp: "記憶"; pct: Math.max(0, Sys.mem)
                value: Sys.mem < 0 ? "--" : Sys.mem + "%" }
        Gauge { anchors.right: parent.right; label: "TEMP"; jp: "温度"; pct: Math.max(0, Sys.temp)
                value: Sys.temp < 0 ? "--" : Sys.temp + "°" }

        Rectangle { anchors.right: parent.right; width: 520; height: 1; color: Theme.line2; opacity: Theme.modern ? 0 : 1 }

        // What happens next, and when. Counts down to the lock stage.
        Gauge {
            anchors.right: parent.right
            label: "AUTOLOCK"; jp: "施錠"; segs: 20; tint: Theme.accent2
            readonly property int remain: Math.max(0, ro.lockIn - ro.elapsed)
            pct: Math.floor(ro.elapsed / ro.lockIn * 20) * 5
            value: Math.floor(remain / 60) + ":" + String(remain % 60).padStart(2, "0")
        }

        Row {
            anchors.right: parent.right
            visible: ro.showWork && ro.player !== null
            spacing: Theme.pad
            Tag { label: "PLAYING"; jp: "再生" }
            Text { text: ro.player ? (ro.player.trackTitle + "  —  " + ro.player.trackArtist) : ""
                   color: Theme.text; elide: Text.ElideRight; width: 400
                   horizontalAlignment: Text.AlignRight
                   font.family: Theme.fontDisplay; font.pixelSize: Theme.szBody
                   font.letterSpacing: Theme.trkLabel }
        }
    }
    Timer { interval: 1000; repeat: true; running: ro.active && !ro.auth
            onTriggered: ro.elapsed++ }

    // ---- LOCKED: sealed auth module, centre --------------------------------
    Column {
        visible: ro.auth
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -40
        spacing: Theme.bay

        Column {
            anchors.horizontalCenter: parent.horizontalCenter
            Clock { anchors.horizontalCenter: parent.horizontalCenter }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatDateTime(ro.now, "dddd  ·  dd MMMM").toUpperCase()
                color: Theme.dim
                font.family: Theme.fontDisplay; font.pixelSize: Theme.szValue
                font.letterSpacing: Theme.trkWide
                font.capitalization: Theme.labelCase
            }
        }

        ChamferBox {
            id: box
            anchors.horizontalCenter: parent.horizontalCenter
            width: 600; height: 172
            cut: 16
            plain: Theme.modern
            fillColor: Theme.card

            Rectangle {
                id: slab
                visible: Theme.modern
                anchors.fill: parent
                radius: Theme.radius
                color: Theme.slab
                Glow { edge: true; radius: slab.radius; spread: 16
                       color: ro.failed ? Theme.alert : Theme.accent
                       on: ro.failed || field.activeFocus }
            }
            strokeColor: ro.failed ? Theme.alert : (field.activeFocus ? Theme.accentEdge : Theme.line)
            notch: true
            notchColor: ro.failed ? Theme.alert : Theme.accent
            hazard: ro.failed
            hazardColor: Theme.alert
            reticles: true

            Column {
                anchors.fill: parent
                anchors.margins: 28
                spacing: Theme.gutter

                Item {
                    width: parent.width; height: 26
                    GlitchText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: ro.failed ? "ACCESS DENIED" : "SESSION LOCKED"
                        jp: ro.failed ? "拒否" : ro.jp1
                        color: ro.failed ? Theme.alert : Theme.text
                        jpColor: ro.failed ? Theme.alert : Theme.accent
                        fontFamily: Theme.fontTitle
                        letterSpacing: Theme.modern ? Theme.trkTitle : Theme.trkWide
                    }
                    Text {
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        text: (Quickshell.env("USER") || "user") + "@" + (Sys.host || "--")
                        color: Theme.dim
                        font.family: Theme.fontMono; font.pixelSize: Theme.szBody
                    }
                }

                // Keypad cells: one lights per character, the count is the only
                // feedback a lock should give.
                Row {
                    spacing: 5
                    Repeater {
                        model: 20
                        Rectangle {
                            required property int index
                            width: 22; height: 28
                            radius: Theme.modern ? 6 : 0
                            readonly property bool lit: index < ro.entry.length
                            color: lit ? (Theme.modern && ro.failed ? Theme.alert : Theme.accent)
                                 : Theme.modern ? Theme.raised : Theme.socket
                            border.width: Theme.modern ? 0 : 1
                            border.color: ro.failed ? Theme.alert : Theme.edge
                            Glow { on: parent.lit; radius: 6; color: parent.color; spread: 10; strength: 0.4 }
                        }
                    }
                    Text {
                        visible: ro.entry.length > 20
                        anchors.verticalCenter: parent.verticalCenter
                        text: "+" + (ro.entry.length - 20)
                        color: Theme.accent
                        font.family: Theme.fontMono; font.pixelSize: Theme.szBody
                    }
                }

                Item {
                    width: parent.width; height: 14
                    Tag { label: "PASSWORD"; jp: "合言葉"; anchors.verticalCenter: parent.verticalCenter }
                    Text {
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        text: ro.attempts > 0 ? "ATTEMPT " + String(ro.attempts).padStart(2, "0") + "   ↵ SUBMIT"
                                              : "↵ SUBMIT"
                        color: ro.attempts > 0 ? Theme.warn : Theme.faint
                        font.family: Theme.fontMono; font.pixelSize: Theme.szMicro
                        font.capitalization: Theme.labelCase
                    }
                }
            }

            TextInput {
                id: field
                anchors.fill: parent
                opacity: 0
                focus: ro.auth
                echoMode: TextInput.Password
                text: ro.entry
                onTextChanged: ro.typed(text)
                onAccepted: ro.submitted()
                Component.onCompleted: if (ro.auth) forceActiveFocus()
                onVisibleChanged: if (visible && ro.auth) forceActiveFocus()
            }
        }
    }
    Text {
        visible: ro.auth && ro.note !== ""
        anchors { horizontalCenter: parent.horizontalCenter; top: parent.verticalCenter; topMargin: 190 }
        text: ro.note
        color: ro.failed ? Theme.alert : Theme.dim
        font.family: Theme.fontDisplay; font.pixelSize: Theme.szValue
        font.letterSpacing: Theme.trkWide
        font.capitalization: Theme.labelCase
    }

    property date now: clk.date
    SystemClock { id: clk; precision: SystemClock.Minutes }
}
