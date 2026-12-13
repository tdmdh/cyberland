// The island's expanded media card: art, title, artist, previous / play / next,
// a progress line, and -- when the track has synced lyrics -- three lines of
// them, in one compact block.
//
// The controls are plain click-only MouseAreas and never Btn. Btn turns hover
// on, and a hover-enabled item stacked above the island's hover area takes
// hover away from it (checked under QtTest, 2026-09-19), which would collapse
// the island the moment the pointer reached a button. `pressed` needs no hover.
import QtQuick
import QtQuick.Effects
import "./common"

Item {
    id: card

    property var player: null
    // True while the island is open. Only then does anything here tick.
    property bool active: false
    // From shell.qml: the cover's tint, and the lyrics with the index of the
    // line being sung (-1 before the first). [] hides the lyric block.
    property color tint: Theme.accent
    property var   lyrics: []
    property int   lyricIndex: -1

    readonly property string title: player && player.trackTitle ? player.trackTitle : ""
    readonly property string artist: player && (player.trackArtist || player.trackArtists)
                                     ? String(player.trackArtist || player.trackArtists) : ""
    readonly property string art: player && player.trackArtUrl ? player.trackArtUrl : ""
    readonly property real length: player && player.lengthSupported && player.length > 0 ? player.length : 0
    readonly property real pos: player && player.positionSupported ? player.position : 0

    implicitHeight: lyricBlock.visible ? lyricBlock.y + lyricBlock.implicitHeight : 68

    function fmt(secs: real): string {
        if (isNaN(secs) || secs < 0) secs = 0;
        const s = Math.floor(secs);
        return Math.floor(s / 60) + ":" + (s % 60 < 10 ? "0" : "") + (s % 60);
    }

    // Position is not pushed by MPRIS and Quickshell does not poll it, so the
    // card asks once a second, and only while it is open and something plays.
    // (A FrameAnimation would do it every frame, and hold the desktop at full
    // composite rate for as long as the island stayed open.)
    Timer {
        interval: 1000; repeat: true
        running: card.active && card.player !== null && card.player.isPlaying
        onTriggered: card.player.positionChanged()
    }
    onActiveChanged: if (active && player) player.positionChanged()

    component Ctl: Rectangle {
        id: ctl
        property string glyph
        property bool lit: false
        property bool usable: true
        signal tapped()

        width: 30; height: 28
        opacity: ctl.usable ? 1.0 : 0.4
        // Modern Cyber: a flat raised key; lit, the accent. (Plain conditionals:
        // frame/test runs this against a stub Theme with no `modern`.)
        radius: Theme.modern ? Theme.ctlRadius : 0
        color: Theme.modern ? (press.pressed ? Theme.raisedHi : ctl.lit ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.20) : Theme.raised)
             : press.pressed ? Theme.cardPressed : Theme.card
        border.width: Theme.modern ? 0 : 1
        border.color: ctl.lit ? Theme.accentEdge : Theme.edge

        Text {
            anchors.centerIn: parent
            text: ctl.glyph
            color: ctl.lit ? Theme.accent : Theme.text
            font.family: Theme.fontMono
            font.pixelSize: Theme.szBody
        }
        MouseArea {
            id: press
            anchors.fill: parent
            onClicked: if (ctl.usable) ctl.tapped()
        }
    }

    Row {
        id: header
        width: parent.width
        height: 42
        spacing: 10

        Rectangle {
            id: artBox
            width: 42; height: 42
            radius: Theme.modern ? Theme.ctlRadius : 0
            color: Theme.modern ? Theme.raised : Theme.card
            border.width: Theme.modern ? 0 : 1
            border.color: Theme.edge

            Image {
                id: artImg
                anchors.fill: parent
                anchors.margins: Theme.modern ? 0 : 1
                opacity: Theme.modern ? 0 : 1
                layer.enabled: !!Theme.modern
                source: card.art
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                sourceSize.width: 84
                sourceSize.height: 84
                visible: status === Image.Ready
            }
            // Modern Cyber: the art with the box's rounded corners.
            Item {
                id: artMask
                anchors.fill: parent
                visible: false
                layer.enabled: !!Theme.modern
                Rectangle { anchors.fill: parent; radius: artBox.radius }
            }
            MultiEffect {
                anchors.fill: parent
                visible: !!Theme.modern && artImg.status === Image.Ready
                source: artImg
                maskEnabled: true
                maskSource: artMask
            }
            Text {
                anchors.centerIn: parent
                visible: artImg.status !== Image.Ready
                text: "♪"
                color: Theme.dim
                font.pixelSize: Theme.szLead
            }
        }

        Column {
            width: parent.width - artBox.width - controls.width - 2 * header.spacing
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            Text {
                width: parent.width
                text: card.title !== "" ? card.title : "—"
                elide: Text.ElideRight
                color: Theme.text
                font.family: Theme.fontDisplay
                font.pixelSize: Theme.szValue
                font.weight: Font.DemiBold
            }
            Text {
                width: parent.width
                visible: card.artist !== ""
                text: card.artist
                elide: Text.ElideRight
                color: Theme.dim
                font.family: Theme.fontDisplay
                font.pixelSize: Theme.szBody
                font.letterSpacing: Theme.trkTight
            }
        }

        Row {
            id: controls
            spacing: 4
            anchors.verticalCenter: parent.verticalCenter

            Ctl {
                glyph: "◀◀"
                usable: card.player !== null && card.player.canGoPrevious
                onTapped: card.player.previous()
            }
            Ctl {
                glyph: card.player && card.player.isPlaying ? "❚❚" : "▶"
                lit: card.player !== null && card.player.isPlaying
                usable: card.player !== null && card.player.canTogglePlaying
                onTapped: card.player.togglePlaying()
            }
            Ctl {
                glyph: "▶▶"
                usable: card.player !== null && card.player.canGoNext
                onTapped: card.player.next()
            }
        }
    }

    function seekTo(secs: real): void {
        if (isNaN(secs) || secs < 0) secs = 0;
        if (card.length > 0) secs = Math.min(secs, card.length);
        Quickshell.execDetached(["playerctl", "position", secs.toFixed(1)]);
        if (card.player) card.player.positionChanged();
    }

    // Progress: elapsed, interactive hairline scrub, total.
    Row {
        y: header.height + 6
        width: parent.width
        height: 14
        spacing: 8

        Text {
            width: 38
            horizontalAlignment: Text.AlignRight
            anchors.verticalCenter: parent.verticalCenter
            text: card.fmt(card.pos)
            color: Theme.dim
            font.family: Theme.fontMono
            font.pixelSize: Theme.szBody
        }
        Item {
            id: progressContainer
            width: parent.width - 2 * 38 - 2 * parent.spacing
            height: 14
            anchors.verticalCenter: parent.verticalCenter

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                height: 5
                radius: Theme.modern ? 2.5 : 0
                color: Theme.line2

                Rectangle {
                    height: parent.height
                    width: card.length > 0 ? parent.width * Math.max(0, Math.min(1, card.pos / card.length)) : 0
                    radius: parent.radius
                    color: card.tint
                }
            }

            MouseArea {
                anchors.fill: parent
                hoverEnabled: false
                cursorShape: Qt.PointingHandCursor
                onClicked: mouse => {
                    if (card.length > 0) {
                        const ratio = Math.max(0, Math.min(1.0, mouse.x / width));
                        card.seekTo(ratio * card.length);
                    }
                }
            }
        }
        Text {
            width: 38
            anchors.verticalCenter: parent.verticalCenter
            text: card.length > 0 ? card.fmt(card.length) : "--:--"
            color: Theme.dim
            font.family: Theme.fontMono
            font.pixelSize: Theme.szBody
        }
    }

    // Lyrics: the line before, the one being sung, the one after. Always three
    // rows, so neither the card nor the island around it changes height mid
    // song; the middle line rises in on each change, then sits still.
    Column {
        id: lyricBlock
        visible: card.lyrics.length > 0
        y: header.height + 6 + 14 + 12
        width: parent.width
        spacing: 3

        function line(i: int): string {
            return i >= 0 && i < card.lyrics.length ? card.lyrics[i][1] : "";
        }

        component Side: Text {
            width: lyricBlock.width
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            color: Theme.dim
            opacity: 0.6
            font.family: Theme.fontDisplay
            font.pixelSize: Theme.szBody
        }

        Side { text: lyricBlock.line(card.lyricIndex - 1) || " " }

        Text {
            width: lyricBlock.width
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            text: card.lyricIndex < 0 ? "♪" : lyricBlock.line(card.lyricIndex)
            color: card.tint
            font.family: Theme.fontDisplay
            font.pixelSize: Theme.szValue
            font.weight: Font.DemiBold
            onTextChanged: lineIn.restart()
            NumberAnimation on opacity {
                id: lineIn
                from: 0.25; to: 1.0
                duration: Theme.easeMs; easing.type: Easing.OutCubic
            }
        }

        Side { text: lyricBlock.line(card.lyricIndex + 1) || " " }
    }
}
