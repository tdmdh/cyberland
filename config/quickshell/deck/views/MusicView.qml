// Music deck: a record sleeve on the left (the cover, with the disc sliding
// out of it and turning while the track plays), the track and a live stage on
// the right, and one transport strip across the whole width underneath.
//
// Everything shown is real: the stage is cava (deck/cava.conf), the lyrics
// and the cover tint come from trackmeta through common/TrackMeta. The panel
// wears the cover's tint as its accent, as the island does.
//
// Cava and the turning disc run only while the deck shows this view and the
// track plays: either holds the compositor at full frame rate.
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import "./common"

Item {
    id: view
    anchors.fill: parent
    implicitHeight: 278

    readonly property string panelTitle: "MUSIC DECK"
    readonly property string panelJp: "音響"
    readonly property string panelHint: "SPACE PLAY/PAUSE  •  ←/→ SKIP  •  ↑/↓ VOL  •  M MUTE  •  S SHUFFLE  •  L LOOP  •  ESC CLOSE"
    readonly property int panelWidth: Theme.panelS
    readonly property int panelHeight: -1
    readonly property string placement: "center"

    signal closeRequested()

    // ---- Player ------------------------------------------------------------
    readonly property var players: Mpris.players.values
    property var selectedPlayer: null

    readonly property var player: {
        if (selectedPlayer && players.indexOf(selectedPlayer) !== -1) return selectedPlayer;
        return players.find(p => p.isPlaying) ?? (players[0] ?? null);
    }

    readonly property bool hasPlayer: player !== null
    readonly property bool isPlaying: hasPlayer && player.isPlaying
    readonly property string trackTitle: hasPlayer ? (player.trackTitle || "") : ""
    readonly property string trackArtist: hasPlayer ? (player.trackArtist || "") : ""
    readonly property string trackAlbum: hasPlayer ? (player.trackAlbum || "") : ""
    readonly property real trackLength: hasPlayer && player.lengthSupported && player.length > 0 ? player.length : 0
    readonly property real volume: hasPlayer ? player.volume : 0
    readonly property bool muted: hasPlayer && player.volume < 0.01

    // On screen: the deck window is up and this is the view in it.
    readonly property bool live: visible && Window.window !== null && Window.window.visible
    readonly property bool spinning: live && isPlaying

    property color tint: meta.tint !== "" ? meta.tint : Theme.accent
    Behavior on tint { ColorAnimation { duration: Theme.easeMs * 2 } }

    TrackMeta {
        id: meta
        title: view.trackTitle
        artist: view.trackArtist
        artUrl: view.hasPlayer ? (view.player.trackArtUrl || "") : ""
        album: view.trackAlbum
        length: view.trackLength
        position: view.currentPos
    }

    // ---- Position ----------------------------------------------------------
    // MPRIS does not push position; poll it while it is shown. Faster while
    // lyrics follow it.
    property real currentPos: 0
    property bool isScrubbing: false
    property real lastVolume: 0.85

    Timer {
        interval: meta.hasLyrics ? 250 : 1000
        repeat: true
        triggeredOnStart: true
        running: view.live && view.hasPlayer
        onTriggered: {
            view.player.positionChanged();
            if (!view.isScrubbing) view.currentPos = view.player.position;
        }
    }
    onTrackTitleChanged: if (!isScrubbing && player) currentPos = player.position || 0

    // ---- Spectrum ----------------------------------------------------------
    readonly property int bands: 36
    property var levels: []

    Process {
        running: view.spinning
        command: ["cava", "-p", Quickshell.shellDir + "/cava.conf"]
        stdout: SplitParser {
            onRead: line => {
                const parts = line.split(";");
                if (parts.length < view.bands) return;
                const b = [];
                for (let i = 0; i < view.bands; i++) {
                    const v = parseInt(parts[i]);
                    b.push(isNaN(v) ? 0 : Math.max(0, Math.min(100, v)));
                }
                view.levels = b;
            }
        }
        onRunningChanged: if (!running) view.levels = []
    }

    // ---- Actions -----------------------------------------------------------
    function formatTime(secs: real): string {
        if (isNaN(secs) || secs < 0) secs = 0;
        const s = Math.floor(secs);
        const rem = s % 60;
        return Math.floor(s / 60) + ":" + (rem < 10 ? "0" : "") + rem;
    }

    function cycleLoop(): void {
        if (!player) return;
        if (player.loopState === MprisLoopState.None) player.loopState = MprisLoopState.Track;
        else if (player.loopState === MprisLoopState.Track) player.loopState = MprisLoopState.Playlist;
        else player.loopState = MprisLoopState.None;
    }

    function toggleMute(): void {
        if (!player) return;
        if (player.volume > 0.01) {
            lastVolume = player.volume;
            player.volume = 0;
        } else {
            player.volume = lastVolume > 0.05 ? lastVolume : 0.85;
        }
    }

    function handleKey(event): void {
        const p = view.player;
        const k = event.key;
        if (k === Qt.Key_Space) { if (p) p.togglePlaying(); }
        else if (k === Qt.Key_Left) { if (p) p.previous(); }
        else if (k === Qt.Key_Right) { if (p) p.next(); }
        else if (k === Qt.Key_Up) { if (p) p.volume = Math.min(1.0, p.volume + 0.05); }
        else if (k === Qt.Key_Down) { if (p) p.volume = Math.max(0.0, p.volume - 0.05); }
        else if (k === Qt.Key_S) { if (p) p.shuffle = !p.shuffle; }
        else if (k === Qt.Key_L) view.cycleLoop();
        else if (k === Qt.Key_M) view.toggleMute();
        else return;
        event.accepted = true;
    }

    // =========================================================================
    // Record: the disc behind the sleeve
    // =========================================================================
    readonly property int sleeveSize: 200
    readonly property int discSize: 186

    Item {
        id: disc
        width: view.discSize
        height: view.discSize
        y: (view.sleeveSize - height) / 2
        // Tucked in the sleeve when idle, half out when paused, out when playing.
        x: view.isPlaying ? view.sleeveSize - height / 2 + 6
         : (view.hasPlayer ? view.sleeveSize - height * 0.78 : 8)
        Behavior on x { NumberAnimation { duration: 620; easing.type: Easing.OutCubic } }

        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: Qt.darker(Theme.layer1, 1.35)
            border.width: 1
            border.color: Theme.line2
        }

        // Grooves
        Repeater {
            model: [0.90, 0.80, 0.71, 0.62, 0.53]
            Rectangle {
                required property real modelData
                anchors.centerIn: parent
                width: disc.width * modelData
                height: width
                radius: width / 2
                color: "transparent"
                border.width: 1
                border.color: Theme.edge
            }
        }

        // The turning part: label and a light catch, so the spin reads.
        Item {
            anchors.fill: parent
            RotationAnimation on rotation {
                from: 0; to: 360
                duration: 1800          // 33⅓ rpm
                loops: Animation.Infinite
                running: view.live && view.hasPlayer
                paused: running && !view.isPlaying
            }

            Rectangle {   // light catch across the grooves
                anchors.horizontalCenter: parent.horizontalCenter
                y: 6
                width: 2
                height: parent.height / 2 - 40
                color: "#FFFFFF"
                opacity: 0.10
            }

            Rectangle {   // label in the cover's tint
                anchors.centerIn: parent
                width: 64; height: 64; radius: 32
                color: view.hasPlayer ? view.tint : Theme.layer3
                Rectangle {   // index mark
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 5
                    width: 3; height: 10
                    color: Theme.bg
                    opacity: 0.7
                }
                Text {
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: 14
                    text: "33⅓"
                    color: Theme.onAccent
                    opacity: 0.7
                    font.family: Theme.fontMono
                    font.pixelSize: 8
                }
                Rectangle {   // spindle
                    anchors.centerIn: parent
                    width: 8; height: 8; radius: 4
                    color: Theme.bg
                }
            }
        }
    }

    // =========================================================================
    // Record: the sleeve (cover)
    // =========================================================================
    ChamferBox {
        id: sleeve
        width: view.sleeveSize
        height: view.sleeveSize
        // Square, as a sleeve is: a cut corner would sit under the cover.
        cutTopRight: false
        cutBottomLeft: false
        strokeColor: view.isPlaying ? view.tint : Theme.line
        fillColor: Theme.layer2
        reticles: true
        notch: true
        notchColor: view.isPlaying ? view.tint : Theme.line
        // Modern Cyber: no chamfer, lasers or reticles; a rounded sleeve whose
        // edge is lit in the track's tint while it plays.
        plain: Theme.modern

        Rectangle {
            id: sleeveGround
            visible: Theme.modern
            anchors.fill: parent
            radius: Theme.ctlRadius
            color: Theme.raised
            Glow { edge: true; radius: sleeveGround.radius; color: view.tint; on: view.isPlaying; spread: 16 }
        }

        Image {
            id: cover
            anchors.fill: parent
            anchors.margins: Theme.modern ? 0 : 1
            source: meta.cover
            visible: status === Image.Ready && !Theme.modern
            layer.enabled: Theme.modern   // the mask samples the cropped image, as Palette's preview
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            smooth: true
            mipmap: true
            sourceSize: Qt.size(400, 400)
            Scanlines { opacity: 0.05 }
        }
        // Modern Cyber: the cover with the sleeve's rounded corners.
        Item {
            id: coverMask
            anchors.fill: parent
            visible: false
            layer.enabled: Theme.modern
            Rectangle { anchors.fill: parent; radius: sleeveGround.radius }
        }
        MultiEffect {
            anchors.fill: parent
            visible: Theme.modern && cover.status === Image.Ready
            source: cover
            maskEnabled: true
            maskSource: coverMask
        }

        // No cover: the sleeve's own print.
        Column {
            anchors.centerIn: parent
            visible: cover.status !== Image.Ready
            spacing: 6
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "音"
                color: view.hasPlayer ? view.tint : Theme.line
                font.family: Theme.fontJP
                font.pixelSize: 64
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: view.hasPlayer ? "NO COVER" : "NO SIGNAL"
                color: Theme.dim
                font.family: Theme.fontDisplay
                font.pixelSize: Theme.szMicro
                font.letterSpacing: Theme.trkWide
                font.capitalization: Theme.labelCase
                font.weight: Font.Bold
            }
        }

        Rectangle {   // state tag
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            anchors.margins: 8
            width: stateRow.implicitWidth + 12
            height: 18
            radius: Theme.modern ? height / 2 : 0
            color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.85)
            border.width: Theme.modern ? 0 : 1   // only a colour draws a 1px border by default
            border.color: view.isPlaying ? view.tint : Theme.line2
            Row {
                id: stateRow
                anchors.centerIn: parent
                spacing: 5
                Pip {
                    anchors.verticalCenter: parent.verticalCenter
                    color: view.isPlaying ? view.tint : Theme.dim
                    running: view.spinning
                }
                Text {
                    text: view.isPlaying ? "ON AIR" : (view.hasPlayer ? "PAUSED" : "IDLE")
                    color: view.isPlaying ? view.tint : Theme.dim
                    font.family: Theme.fontDisplay
                    font.pixelSize: Theme.szMicro
                    font.letterSpacing: Theme.trkLabel
                    font.capitalization: Theme.labelCase
                    font.weight: Font.Bold
                }
            }
        }
    }

    // =========================================================================
    // Track and stage
    // =========================================================================
    Item {
        id: info
        x: view.sleeveSize + view.discSize / 2 + 28
        width: view.width - x
        height: view.sleeveSize

        // Source line, and the players to pick from when there are several.
        Item {
            id: sourceLine
            width: parent.width
            height: 20
            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: view.hasPlayer
                      ? (view.isPlaying ? "NOW PLAYING" : "ON HOLD") + "  //  " + (view.player.identity || "MPRIS").toUpperCase()
                      : "STANDBY  //  NO PLAYER"
                color: view.isPlaying ? view.tint : Theme.dim
                font.family: Theme.fontDisplay
                font.pixelSize: Theme.szMicro
                font.letterSpacing: Theme.trkWide
                font.capitalization: Theme.labelCase
                font.weight: Font.Bold
            }
            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                Repeater {
                    model: view.players.length > 1 ? view.players : []
                    Btn {
                        required property var modelData
                        text: (modelData.identity || "PLAYER").toUpperCase()
                        active: view.player === modelData
                        tint: view.tint
                        implicitHeight: 20
                        onClicked: view.selectedPlayer = modelData
                    }
                }
            }
        }

        Text {
            id: titleText
            anchors.top: sourceLine.bottom
            anchors.topMargin: 8
            width: parent.width
            text: view.trackTitle !== "" ? view.trackTitle : (view.hasPlayer ? "Untitled stream" : "Nothing playing")
            color: view.hasPlayer ? Theme.text : Theme.dim
            font.family: Theme.fontDisplay
            font.pixelSize: 26
            font.weight: Font.Bold
            wrapMode: Text.WordWrap
            maximumLineCount: 2
            elide: Text.ElideRight
            lineHeight: 0.92

            // A new track arrives with a short slide.
            onTextChanged: arrive.restart()
            transform: Translate { id: shift }
            SequentialAnimation {
                id: arrive
                PropertyAction { target: titleText; property: "opacity"; value: 0 }
                PropertyAction { target: shift; property: "x"; value: 14 }
                ParallelAnimation {
                    NumberAnimation { target: titleText; property: "opacity"; to: 1; duration: Theme.easeMs * 2; easing.type: Easing.OutCubic }
                    NumberAnimation { target: shift; property: "x"; to: 0; duration: Theme.easeMs * 2; easing.type: Easing.OutCubic }
                }
            }
        }

        Text {
            id: byline
            anchors.top: titleText.bottom
            anchors.topMargin: 4
            width: parent.width
            textFormat: Text.StyledText
            text: !view.hasPlayer ? "Start a player and it lands here."
                : "<font color='" + view.tint + "'>" + view.esc(view.trackArtist || "Unknown artist") + "</font>"
                  + (view.trackAlbum !== "" ? "<font color='" + Theme.dim + "'>  ·  " + view.esc(view.trackAlbum) + "</font>" : "")
            color: Theme.dim
            font.family: Theme.fontDisplay
            font.pixelSize: Theme.szValue
            font.weight: Font.Medium
            elide: Text.ElideRight
            maximumLineCount: 1
        }

        // Stage: cava mirrored on a centre line, the synced lyric over it.
        Item {
            id: stage
            anchors.top: byline.bottom
            anchors.topMargin: 12
            anchors.bottom: parent.bottom
            width: parent.width
            clip: true

            Rectangle {   // centre line: a flat line at rest
                visible: !meta.hasLyrics
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                height: 1
                color: view.isPlaying ? Qt.rgba(view.tint.r, view.tint.g, view.tint.b, 0.35) : Theme.line2
            }

            Row {
                anchors.fill: parent
                spacing: 3
                opacity: meta.hasLyrics ? 0.22 : 0.9
                Behavior on opacity { NumberAnimation { duration: Theme.easeMs } }
                Repeater {
                    model: view.bands
                    Rectangle {
                        required property int index
                        readonly property real lvl: (view.levels[index] || 0) / 100
                        anchors.verticalCenter: parent.verticalCenter
                        width: (stage.width - (view.bands - 1) * 3) / view.bands
                        height: Math.max(1, lvl * stage.height)
                        color: view.tint
                        opacity: 0.45 + lvl * 0.55
                        Behavior on height { NumberAnimation { duration: 40; easing.type: Easing.OutQuad } }
                    }
                }
            }

            Column {
                visible: meta.hasLyrics
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                spacing: 4
                Text {
                    width: parent.width
                    text: meta.line(meta.lyricIndex) || "♪"
                    color: Theme.text
                    font.family: Theme.fontDisplay
                    font.pixelSize: Theme.szLead
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    style: Text.Outline
                    styleColor: Theme.bg
                }
                Text {
                    width: parent.width
                    text: meta.line(meta.lyricIndex + 1)
                    color: Theme.dim
                    font.family: Theme.fontDisplay
                    font.pixelSize: Theme.szBody
                    elide: Text.ElideRight
                    style: Text.Outline
                    styleColor: Theme.bg
                }
            }
        }
    }

    function esc(s: string): string {
        return s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
    }

    // =========================================================================
    // Transport: progress across the full width, then modes / play / volume
    // =========================================================================
    Item {
        id: progress
        y: view.sleeveSize + 20
        width: view.width
        height: 18

        Text {
            id: elapsed
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: 44
            text: view.hasPlayer ? view.formatTime(view.currentPos) : "--:--"
            color: view.hasPlayer ? view.tint : Theme.dim
            font.family: Theme.fontMono
            font.pixelSize: Theme.szBody
            font.weight: Font.Bold
        }

        Item {
            id: bar
            anchors.left: elapsed.right
            anchors.right: total.left
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            height: 18
            readonly property real ratio: view.trackLength > 0 ? Math.max(0, Math.min(1, view.currentPos / view.trackLength)) : 0
            readonly property bool hot: scrub.containsMouse || view.isScrubbing

            Rectangle {   // track
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                height: bar.hot ? 5 : 3
                radius: Theme.modern ? height / 2 : 0
                color: Theme.modern ? Theme.line2 : Theme.socket
                Behavior on height { NumberAnimation { duration: Theme.easeFastMs } }
                Rectangle {
                    width: parent.width * bar.ratio
                    height: parent.height
                    radius: parent.radius
                    color: view.tint
                    Glow { on: view.isPlaying; radius: parent.radius; color: view.tint; spread: 12; grow: 2; strength: 0.9 }
                }
            }
            Repeater {   // quarter ticks
                model: 3
                Rectangle {
                    required property int index
                    x: bar.width * (index + 1) / 4
                    anchors.verticalCenter: parent.verticalCenter
                    width: 1; height: 9
                    color: Theme.line2
                    visible: !Theme.modern
                }
            }
            Rectangle {   // playhead
                visible: view.trackLength > 0
                x: bar.width * bar.ratio - width / 2
                anchors.verticalCenter: parent.verticalCenter
                width: Theme.modern ? 10 : 3
                height: Theme.modern ? 10 : (bar.hot ? 16 : 12)
                radius: Theme.modern ? 2 : 0
                color: Theme.text
            }
            MouseArea {
                id: scrub
                anchors.fill: parent
                hoverEnabled: true
                enabled: view.hasPlayer && view.trackLength > 0 && view.player.canSeek
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                function seekTo(mx) {
                    view.currentPos = Math.max(0, Math.min(1, mx / width)) * view.trackLength;
                }
                onPressed: mouse => { view.isScrubbing = true; seekTo(mouse.x); }
                onPositionChanged: mouse => { if (view.isScrubbing) seekTo(mouse.x); }
                onReleased: {
                    view.player.position = view.currentPos;
                    view.isScrubbing = false;
                }
            }
        }

        Text {
            id: total
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: view.trackLength > 0 ? view.formatTime(view.trackLength) : "--:--"
            color: Theme.dim
            font.family: Theme.fontMono
            font.pixelSize: Theme.szBody
        }
    }

    Item {
        id: transport
        anchors.top: progress.bottom
        anchors.topMargin: 12
        width: view.width
        height: 32

        Row {   // modes
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8
            Btn {
                text: "SHUFFLE"
                jp: "乱順"
                active: view.hasPlayer && view.player.shuffle
                enabled: view.hasPlayer && view.player.shuffleSupported
                tint: view.tint
                onClicked: view.player.shuffle = !view.player.shuffle
            }
            Btn {
                text: !view.hasPlayer || view.player.loopState === MprisLoopState.None ? "LOOP OFF"
                    : (view.player.loopState === MprisLoopState.Track ? "LOOP ONE" : "LOOP ALL")
                jp: "反復"
                active: view.hasPlayer && view.player.loopState !== MprisLoopState.None
                enabled: view.hasPlayer && view.player.loopSupported
                tint: view.tint
                onClicked: view.cycleLoop()
            }
        }

        Row {   // transport, centred on the panel
            anchors.centerIn: parent
            spacing: 8
            Btn {
                text: "◀◀"
                implicitWidth: 44
                implicitHeight: 32
                enabled: view.hasPlayer && view.player.canGoPrevious
                tint: view.tint
                onClicked: view.player.previous()
            }
            Btn {
                text: view.isPlaying ? "❚❚  PAUSE" : "▶  PLAY"
                implicitWidth: 112
                implicitHeight: 32
                active: view.hasPlayer
                enabled: view.hasPlayer && view.player.canTogglePlaying
                tint: view.tint
                onClicked: view.player.togglePlaying()
            }
            Btn {
                text: "▶▶"
                implicitWidth: 44
                implicitHeight: 32
                enabled: view.hasPlayer && view.player.canGoNext
                tint: view.tint
                onClicked: view.player.next()
            }
        }

        Row {   // volume
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8
            Btn {
                text: view.muted ? "MUTED" : "VOL"
                jp: "音量"
                active: view.muted
                enabled: view.hasPlayer && view.player.volumeSupported
                tint: view.muted ? Theme.alert : view.tint
                onClicked: view.toggleMute()
            }
            Item {
                anchors.verticalCenter: parent.verticalCenter
                width: volMeter.implicitWidth
                height: volMeter.implicitHeight
                Meter {
                    id: volMeter
                    segs: 14
                    pct: Math.round(view.volume * 100)
                    barColor: view.muted ? Theme.dim : view.tint
                }
                MouseArea {   // click or drag along the meter to set volume
                    anchors.fill: parent
                    anchors.margins: -6
                    enabled: view.hasPlayer && view.player.volumeSupported
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    function setAt(mx) { view.player.volume = Math.max(0, Math.min(1, (mx - 6) / (width - 12))); }
                    onPressed: mouse => setAt(mouse.x)
                    onPositionChanged: mouse => { if (pressed) setAt(mouse.x); }
                }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: 36
                horizontalAlignment: Text.AlignRight
                text: view.hasPlayer ? Math.round(view.volume * 100) + "%" : "--"
                color: Theme.text
                font.family: Theme.fontMono
                font.pixelSize: Theme.szBody
            }
        }
    }
}
