// Full mode: minimal, centered record experience with deep backdrop shadow.
// Keys: Space play/pause, ← → previous/next, ↑ ↓ volume, Esc or F11 leave.
import QtQuick
import QtQuick.Effects
import "./common"

Rectangle {
    id: full
    readonly property color roomBg: (win.coverBg !== undefined && win.coverBg !== "")
                                  ? win.coverBg
                                  : Qt.darker(win.tint, 3.5)
    color: full.roomBg
    Behavior on color { ColorAnimation { duration: Theme.easeMs * 2 } }
    focus: visible
    onVisibleChanged: if (visible) full.forceActiveFocus()

    readonly property bool has: win.item !== null
    readonly property real u: Math.max(6, full.height / 100)       // one hundredth of the height
    readonly property int  margin: Math.round(Math.max(24, full.width * 0.05))
    readonly property int  coverSize: Math.round(Math.max(220, Math.min(full.height * 0.44, full.width * 0.38, 420)))
    readonly property int  coverRadius: Theme.modern ? 18 : 4

    Keys.onEscapePressed: win.setFull(false)
    Keys.onSpacePressed: win.call("toggle")
    Keys.onReturnPressed: win.call("toggle")
    Keys.onLeftPressed: win.call("previous")
    Keys.onRightPressed: win.call("next")
    Keys.onUpPressed: win.call("volume", [Math.min(1, win.volume + 0.05)])
    Keys.onDownPressed: win.call("volume", [Math.max(0, win.volume - 0.05)])

    // ---- atmospheric room: cover color wash and depth gradient --------------
    Rectangle {
        anchors.fill: parent
        color: win.tint
        opacity: 0.28
        Behavior on color { ColorAnimation { duration: Theme.easeMs * 2 } }
    }
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(win.tint.r, win.tint.g, win.tint.b, 0.22) }
            GradientStop { position: 0.45; color: "transparent" }
            GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.65) }
        }
    }

    // ---- top bar: minimal playback status & leave ----------------------------
    Item {
        id: topBar
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
            topMargin: Math.round(full.u * 3)
            leftMargin: full.margin
            rightMargin: full.margin
        }
        height: 36

        Row {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.pad

            Pip {
                size: 6
                color: win.playing ? win.tint : Theme.dim
                running: full.visible && win.playing
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: (win.loading ? "BUFFERING" : win.playing ? "ON AIR" : full.has ? "PAUSED" : "STANDBY") + "  //  APPLE MUSIC"
                color: win.playing ? win.tint : Theme.dim
                font.family: Theme.fontDisplay
                font.pixelSize: Theme.szMicro
                font.letterSpacing: Theme.trkLabel
                font.capitalization: Theme.labelCase
                font.weight: Font.DemiBold
            }
        }

        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.pad

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "ESC / F11  LEAVE    SPACE  PLAY    ← →  SKIP"
                color: Theme.faint
                font.family: Theme.fontDisplay
                font.pixelSize: Theme.szMicro
                font.letterSpacing: Theme.trkLabel
                font.capitalization: Theme.labelCase
                visible: full.width > 720
            }

            Btn {
                text: "✕  EXIT"
                implicitHeight: 30
                implicitWidth: 80
                radius: Theme.ctlRadius
                onClicked: win.setFull(false)
            }
        }
    }

    // ---- center stage: centered cover with backdrop shadow & metadata --------
    Item {
        id: stage
        anchors {
            top: topBar.bottom
            bottom: dock.top
            left: parent.left
            right: parent.right
            topMargin: Math.round(full.u * 1.5)
            bottomMargin: Math.round(full.u * 1.5)
        }

        Column {
            id: centerColumn
            anchors.centerIn: parent
            width: Math.min(parent.width - full.margin * 2, Math.max(full.coverSize, 600))
            spacing: Math.round(full.u * 2.2)

            // Centered Cover Container with Dual-Layer Backdrop Shadow
            Item {
                id: coverWrapper
                anchors.horizontalCenter: parent.horizontalCenter
                width: full.coverSize
                height: full.coverSize

                // 1. Ambient colored aura / bloom
                Rectangle {
                    id: aura
                    anchors.centerIn: parent
                    width: parent.width * 0.94
                    height: parent.height * 0.94
                    radius: full.coverRadius + 8
                    color: win.tint
                    visible: false
                    layer.enabled: true
                }
                MultiEffect {
                    anchors.fill: aura
                    source: aura
                    blurEnabled: true
                    blur: 1.0
                    blurMax: 56
                    opacity: win.playing ? 0.44 : 0.20
                    y: Math.round(full.u * 1.8)
                    Behavior on opacity { NumberAnimation { duration: Theme.easeMs * 2 } }
                }

                // 2. Physical grounding drop shadow
                Rectangle {
                    id: dropShadow
                    anchors.centerIn: parent
                    width: parent.width * 0.96
                    height: parent.height * 0.96
                    radius: full.coverRadius
                    color: "#000000"
                    visible: false
                    layer.enabled: true
                }
                MultiEffect {
                    anchors.fill: dropShadow
                    source: dropShadow
                    blurEnabled: true
                    blur: 1.0
                    blurMax: 44
                    opacity: 0.88
                    y: Math.round(full.u * 2.2)
                }

                // 3. Album Cover Chassis
                Rectangle {
                    id: bigSleeve
                    anchors.fill: parent
                    radius: full.coverRadius
                    color: Theme.layer2
                    clip: true
                    border.width: 1
                    border.color: Theme.edge

                    Art {
                        id: coverArt
                        anchors.fill: parent
                        radius: bigSleeve.radius
                        source: (win.meta && win.meta.cover !== "") ? win.meta.cover
                              : (win.item && win.item.art ? win.item.art.replace("1000x1000", "1200x1200") : "")
                        sourceSize: Qt.size(1200, 1200)
                    }

                    // Fallback placeholder when no artwork is ready
                    Column {
                        anchors.centerIn: parent
                        visible: coverArt.status !== Image.Ready
                        spacing: 8
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "♪"
                            color: Theme.dim
                            font.pixelSize: Math.round(full.coverSize * 0.22)
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: full.has ? "NO ARTWORK" : "STANDBY"
                            color: Theme.faint
                            font.family: Theme.fontDisplay
                            font.pixelSize: Theme.szMicro
                            font.letterSpacing: Theme.trkLabel
                        }
                    }

                    // Top specular catch
                    Rectangle {
                        anchors { top: parent.top; left: parent.left; right: parent.right }
                        height: 1
                        color: Qt.rgba(1, 1, 1, 0.12)
                    }

                    // Click cover to toggle play/pause
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: win.call("toggle")
                    }
                }
            }

            // Song & Artist Metadata (Centered)
            Column {
                id: metaColumn
                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width
                spacing: 6

                Text {
                    id: titleText
                    width: parent.width
                    text: full.has ? win.item.title : "Nothing playing"
                    color: Theme.text
                    font.family: Theme.fontDisplay
                    font.pixelSize: Math.max(22, Math.min(34, Math.round(full.u * 3.6)))
                    font.weight: Font.Bold
                    font.letterSpacing: -0.2
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                }

                Text {
                    id: artistText
                    width: parent.width
                    text: full.has ? win.item.artist + (win.item.album ? "  ·  " + win.item.album : "") : ""
                    color: win.tint
                    font.family: Theme.fontDisplay
                    font.pixelSize: Math.max(13, Math.min(17, Math.round(full.u * 1.9)))
                    font.weight: Font.Medium
                    font.letterSpacing: 0.2
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                }
            }

            // Current Lyric (Clean Single-Line Presentation)
            Item {
                id: lyricBox
                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width
                height: Math.round(full.u * 3.0)
                visible: win.hasLyrics && win.line(win.lyricIndex) !== ""

                Text {
                    id: activeLyric
                    anchors.centerIn: parent
                    width: parent.width * 0.92
                    text: win.hasLyrics ? win.line(win.lyricIndex) : ""
                    color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.82)
                    font.family: Theme.fontDisplay
                    font.pixelSize: Math.max(14, Math.min(18, Math.round(full.u * 2.0)))
                    font.weight: Font.DemiBold
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    maximumLineCount: 2
                    elide: Text.ElideRight

                    onTextChanged: lyricArrive.restart()
                    transform: Translate { id: lyricShift }
                    SequentialAnimation {
                        id: lyricArrive
                        PropertyAction { target: activeLyric; property: "opacity"; value: 0 }
                        PropertyAction { target: lyricShift; property: "y"; value: 8 }
                        ParallelAnimation {
                            NumberAnimation { target: activeLyric; property: "opacity"; to: 1; duration: Theme.easeMs * 1.5; easing.type: Easing.OutCubic }
                            NumberAnimation { target: lyricShift; property: "y"; to: 0; duration: Theme.easeMs * 1.5; easing.type: Easing.OutCubic }
                        }
                    }
                }
            }
        }
    }

    // ---- bottom dock: scrub line & centered controls -------------------------
    Item {
        id: dock
        anchors {
            bottom: parent.bottom
            horizontalCenter: parent.horizontalCenter
            bottomMargin: Math.round(full.u * 3.5)
        }
        width: Math.min(full.width - full.margin * 2, 580)
        height: Math.round(full.u * 12)

        function fmt(s) {
            s = Math.max(0, Math.floor(s || 0));
            const m = Math.floor(s / 60);
            const r = s % 60;
            return m + ":" + (r < 10 ? "0" : "") + r;
        }

        Column {
            anchors.fill: parent
            spacing: Math.round(full.u * 1.6)

            // Scrubber line
            Item {
                id: scrubArea
                width: parent.width
                height: 22

                property real scrubAt: -1
                readonly property real shownT: scrubAt >= 0 ? scrubAt : win.t
                readonly property real ratio: win.d > 0 ? Math.max(0, Math.min(1, shownT / win.d)) : 0
                readonly property bool hot: seekArea.containsMouse || scrubAt >= 0

                // Track groove
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: scrubArea.hot ? 4 : 2
                    radius: height / 2
                    color: Theme.modern ? Theme.sunken : Theme.line2
                    Behavior on height { NumberAnimation { duration: Theme.snapMs } }

                    Rectangle {
                        width: parent.width * scrubArea.ratio
                        height: parent.height
                        radius: parent.radius
                        color: win.tint

                        Glow {
                            on: win.playing
                            radius: parent.radius
                            color: win.tint
                            spread: 8
                            grow: 1
                            strength: 0.8
                        }
                    }
                }

                // Thumb handle on hover / scrub
                Rectangle {
                    visible: scrubArea.hot && win.d > 0
                    x: Math.max(0, Math.min(scrubArea.width - width, scrubArea.width * scrubArea.ratio - width / 2))
                    anchors.verticalCenter: parent.verticalCenter
                    width: 10
                    height: 10
                    radius: 5
                    color: Theme.text
                }

                // Time labels
                Text {
                    anchors.left: parent.left
                    anchors.top: parent.bottom
                    anchors.topMargin: 4
                    text: dock.fmt(scrubArea.shownT)
                    color: full.has ? win.tint : Theme.dim
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.szMicro
                }

                Text {
                    anchors.right: parent.right
                    anchors.top: parent.bottom
                    anchors.topMargin: 4
                    text: win.d > 0 ? ("-" + dock.fmt(win.d - scrubArea.shownT)) : "--:--"
                    color: Theme.dim
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.szMicro
                }

                MouseArea {
                    id: seekArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: win.d > 0 ? Qt.PointingHandCursor : Qt.ArrowCursor

                    function at(x) { return Math.max(0, Math.min(1, x / width)) * win.d; }
                    onPressed: m => { if (win.d > 0) scrubArea.scrubAt = at(m.x); }
                    onPositionChanged: m => { if (pressed && scrubArea.scrubAt >= 0) scrubArea.scrubAt = at(m.x); }
                    onReleased: {
                        if (scrubArea.scrubAt < 0) return;
                        win.call("seek", [scrubArea.scrubAt]);
                        win.t = scrubArea.scrubAt;
                        scrubArea.scrubAt = -1;
                    }
                    onWheel: w => win.call("volume", [Math.max(0, Math.min(1, win.volume + (w.angleDelta.y > 0 ? 0.05 : -0.05)))])
                }
            }

            // Controls row (Centered)
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Theme.gutter

                Btn {
                    text: "SHUF"
                    active: win.shuffle !== 0
                    tint: win.tint
                    implicitHeight: 36
                    implicitWidth: 54
                    radius: Theme.ctlRadius
                    onClicked: win.call("shuffle")
                }

                Btn {
                    text: "◀◀"
                    implicitWidth: 54
                    implicitHeight: 36
                    tint: win.tint
                    enabled: full.has
                    radius: Theme.ctlRadius
                    onClicked: win.call("previous")
                }

                Btn {
                    text: win.loading ? "· · ·" : win.playing ? "❚❚" : "▶"
                    implicitWidth: 76
                    implicitHeight: 40
                    radius: 20
                    active: full.has
                    enabled: full.has
                    tint: win.tint
                    onClicked: win.call("toggle")
                }

                Btn {
                    text: "▶▶"
                    implicitWidth: 54
                    implicitHeight: 36
                    tint: win.tint
                    enabled: full.has
                    radius: Theme.ctlRadius
                    onClicked: win.call("next")
                }

                Btn {
                    text: win.repeat === 1 ? "REP 1" : "REP"
                    active: win.repeat !== 0
                    tint: win.tint
                    implicitHeight: 36
                    implicitWidth: 54
                    radius: Theme.ctlRadius
                    onClicked: win.call("repeat")
                }

                Btn {
                    text: win.rating === 1 ? "♥" : "♡"
                    active: win.rating === 1
                    tint: win.tint
                    implicitHeight: 36
                    implicitWidth: 44
                    radius: Theme.ctlRadius
                    enabled: win.cid !== ""
                    onClicked: win.exec("love")
                }
            }
        }
    }
}
