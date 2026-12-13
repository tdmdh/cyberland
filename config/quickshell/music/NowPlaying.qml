// The record, large: the cover as a sleeve with the disc sliding out of it
// and turning while the track plays (the deck's music panel, scaled up), the
// track with what you can do to it, and what is next -- or its lyrics.
import QtQuick
import Quickshell
import Quickshell.Io
import "./common"

Item {
    id: page

    readonly property bool has: win.item !== null
    // The record scales with the lens; the queue takes the height under it.
    // A narrow lens stacks the track under the record instead of beside it.
    readonly property bool tall: page.width < 760
    readonly property int  sleeve: page.tall ? Math.round(Math.min(page.width / 1.55, page.height * 0.42, 360))
                                             : Math.round(Math.max(240, Math.min(page.width * 0.3, page.height * 0.55, 420)))
    readonly property int  disc: Math.round(page.sleeve * 0.93)

    // ---- the record -------------------------------------------------------
    Item {
        id: discItem
        width: page.disc; height: page.disc
        y: (page.sleeve - height) / 2
        x: win.playing ? page.sleeve - height / 2 + 8
         : (page.has ? page.sleeve - height * 0.78 : 10)
        Behavior on x { NumberAnimation { duration: 700; easing.type: Easing.OutCubic } }

        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: Qt.darker(Theme.layer1, 1.35)
            border.color: Theme.line2
        }
        Repeater {
            model: [0.92, 0.84, 0.76, 0.68, 0.60, 0.52, 0.44]
            Rectangle {
                required property real modelData
                anchors.centerIn: parent
                width: discItem.width * modelData; height: width
                radius: width / 2
                color: "transparent"
                border.color: Theme.edge
            }
        }
        Item {
            anchors.fill: parent
            RotationAnimation on rotation {
                from: 0; to: 360
                duration: 1800                  // 33⅓ rpm
                loops: Animation.Infinite
                running: page.visible && page.has
                paused: running && !win.playing
            }
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 10
                width: 2; height: parent.height / 2 - page.disc * 0.2
                color: "#FFFFFF"; opacity: 0.09
            }
            Rectangle {   // label: the cover, small, in a ring of the tint
                anchors.centerIn: parent
                width: page.disc * 0.36; height: width
                radius: width / 2
                color: page.has ? win.tint : Theme.layer3
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 6; width: 3; height: 12
                    color: Theme.bg; opacity: 0.7
                }
                Text {
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: parent.height * 0.24
                    text: "33⅓"
                    color: Theme.onAccent
                    opacity: 0.7
                    font.family: Theme.fontMono
                    font.pixelSize: 10
                }
                Rectangle {
                    anchors.centerIn: parent
                    width: 10; height: 10; radius: 5
                    color: Theme.bg
                }
            }
        }
    }

    ChamferBox {
        id: sleeveBox
        width: page.sleeve; height: page.sleeve
        cutTopRight: false
        cutBottomLeft: false
        strokeColor: win.playing ? win.tint : Theme.line
        fillColor: Theme.layer2
        reticles: true
        notch: true
        notchColor: win.playing ? win.tint : Theme.line
        // Modern Cyber: a rounded sleeve, its edge lit in the tint while playing.
        plain: Theme.modern

        Rectangle {
            id: sleeveGround
            visible: Theme.modern
            anchors.fill: parent
            radius: 12
            color: Theme.raised
            Glow { edge: true; radius: sleeveGround.radius; color: win.tint; on: win.playing; spread: 18 }
        }
        Art {
            visible: Theme.modern
            anchors.fill: parent
            radius: sleeveGround.radius
            source: Theme.modern ? win.meta.cover : ""
            sourceSize: Qt.size(800, 800)
        }

        // The sleeve is the way into full mode.
        MouseArea {
            anchors.fill: parent
            enabled: page.has
            cursorShape: Qt.PointingHandCursor
            onClicked: win.setFull(true)
        }
        Image {
            id: cover
            anchors.fill: parent
            anchors.margins: 1
            source: win.meta.cover
            visible: status === Image.Ready && !Theme.modern
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize: Qt.size(800, 800)
            Scanlines { opacity: 0.05 }
        }
        Column {
            anchors.centerIn: parent
            visible: cover.status !== Image.Ready
            spacing: 8
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "音"
                color: page.has ? win.tint : Theme.line
                font.family: Theme.fontJP
                font.pixelSize: 110
            }
            Tag { anchors.horizontalCenter: parent.horizontalCenter; label: page.has ? "LOADING COVER" : "NO SIGNAL" }
        }
        Rectangle {
            anchors { left: parent.left; bottom: parent.bottom; margins: 10 }
            width: st.implicitWidth + 14; height: 20
            radius: Theme.modern ? height / 2 : 0
            color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.85)
            border.width: Theme.modern ? 0 : 1   // only a colour draws a 1px border by default
            border.color: win.playing ? win.tint : Theme.line2
            Row {
                id: st
                anchors.centerIn: parent
                spacing: 6
                Pip { color: win.playing ? win.tint : Theme.dim; running: page.visible && win.playing }
                Text {
                    text: win.loading ? "BUFFERING" : (win.playing ? "ON AIR" : (page.has ? "PAUSED" : "IDLE"))
                    color: win.playing ? win.tint : Theme.dim
                    font.family: Theme.fontDisplay
                    font.pixelSize: Theme.szMicro
                    font.letterSpacing: Theme.trkLabel
                    font.capitalization: Theme.labelCase
                    font.weight: Font.Bold
                }
            }
        }
    }

    // ---- the track, the stage, what is next -------------------------------
    Item {
        id: info
        x: page.tall ? 0 : page.sleeve + page.disc / 2 + 36
        y: page.tall ? page.sleeve + Theme.gutter : 0
        width: page.width - x
        height: page.tall ? 200 : page.sleeve

        Text {
            id: kicker
            text: page.has ? (win.playing ? "NOW PLAYING" : "ON HOLD") + "  //  APPLE MUSIC" : "STANDBY"
            color: win.playing ? win.tint : Theme.dim
            font.family: Theme.fontDisplay
            font.pixelSize: Theme.szMicro
            font.letterSpacing: Theme.trkWide
            font.capitalization: Theme.labelCase
            font.weight: Font.Bold
        }
        GlitchText {
            id: title
            anchors.top: kicker.bottom
            anchors.topMargin: 10
            width: parent.width
            text: page.has ? win.item.title : "Nothing playing"
            color: page.has ? Theme.text : Theme.dim
            fontFamily: Theme.fontDisplay
            pixelSize: 34
            weight: Font.Bold
            lineHeight: 0.92
            wrapMode: Text.WordWrap
            maximumLineCount: 2
            elide: Text.ElideRight
        }
        Text {
            id: artist
            anchors.top: title.bottom
            anchors.topMargin: 6
            width: parent.width
            visible: page.has
            text: page.has ? win.item.artist + (win.item.album ? "  ·  " + win.item.album : "") : ""
            color: win.tint
            font.family: Theme.fontDisplay
            font.pixelSize: Theme.szValue + 1
            elide: Text.ElideRight
        }

        // What you can do to the playing track.
        Flow {
            anchors.bottom: parent.bottom
            width: parent.width
            spacing: Theme.gap
            visible: page.has
            Btn { text: win.rating === 1 ? "♥  LOVED" : "♡  LOVE"; active: win.rating === 1; tint: win.tint; enabled: win.cid !== ""; onClicked: win.exec("love") }
            Btn { text: "DISLIKE"; active: win.rating === -1; tint: win.tint; enabled: win.cid !== ""; onClicked: win.exec("dislike") }
            Btn { text: win.inLib ? "IN LIBRARY" : "+  LIBRARY"; enabled: win.cid !== "" && !win.inLib; tint: win.tint; onClicked: win.exec("add") }
            Btn {
                id: plBtn
                text: "+  PLAYLIST"; enabled: win.cid !== ""; tint: win.tint
                onClicked: { const p = plBtn.mapToItem(null, 0, plBtn.height + 4); win.pickPlaylist(win.nowRow, p.x, p.y); }
            }
            Btn { text: "STATION"; jp: "局"; enabled: win.cid !== ""; tint: win.tint; onClicked: win.exec("station") }
            Btn { text: "LYRICS"; jp: "歌詞"; active: win.showLyrics; tint: win.tint; onClicked: win.exec("lyrics") }
        }
    }

    Section {
        id: nextHead
        anchors.top: page.tall ? info.bottom : sleeveBox.bottom
        anchors.topMargin: page.tall ? Theme.pad : 30
        width: parent.width
        label: win.showLyrics ? "LYRICS" : "UP NEXT" + (win.autoplay ? "  ·  AUTOPLAY ∞" : "")
        jp: win.showLyrics ? "歌詞" : "次"
        visible: page.has
    }
    Btn {
        anchors { right: parent.right; bottom: nextHead.bottom; bottomMargin: 4 }
        visible: page.has && !win.showLyrics && upNext.count > 0
        text: "CLEAR"
        implicitHeight: 22
        onClicked: win.exec("clear")
    }

    // Lyrics: the sung line held a third of the way down; a line, clicked, seeks to it.
    ListView {
        id: words
        visible: win.showLyrics
        anchors { top: nextHead.bottom; topMargin: 8; bottom: parent.bottom; left: parent.left; right: parent.right }
        clip: true
        spacing: 6
        model: win.showLyrics ? win.lyrics : []
        currentIndex: win.lyricIndex
        highlightRangeMode: ListView.ApplyRange
        preferredHighlightBegin: height * 0.3
        preferredHighlightEnd: height * 0.3 + 40
        highlightMoveDuration: 400
        delegate: Text {
            required property var modelData
            required property int index
            width: words.width
            text: modelData[1] || "♪"
            color: index === win.lyricIndex ? Theme.text : Theme.dim
            opacity: index === win.lyricIndex ? 1 : index < win.lyricIndex ? 0.4 : 0.75
            font.family: Theme.fontDisplay
            font.pixelSize: index === win.lyricIndex ? 22 : 17
            font.weight: index === win.lyricIndex ? Font.DemiBold : Font.Normal
            wrapMode: Text.WordWrap
            Behavior on font.pixelSize { NumberAnimation { duration: Theme.easeMs } }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.call("seek", [modelData[0]]) }
        }
    }
    Tag {
        anchors.top: nextHead.bottom
        anchors.topMargin: 12
        visible: page.has && win.showLyrics && !win.hasLyrics
        label: "NO LYRICS FOR THIS ONE"
        jp: "無"
    }

    ListView {
        id: upNext
        visible: !win.showLyrics
        anchors { top: nextHead.bottom; topMargin: 8; bottom: parent.bottom; left: parent.left; right: parent.right }
        clip: true
        spacing: 1
        boundsBehavior: Flickable.StopAtBounds
        model: win.queueItems.slice(win.queuePos + 1)
        delegate: TrackRow {
            required property var modelData
            required property int index
            width: upNext.width
            r: ({ title: modelData.title, sub: modelData.artist, album: modelData.album,
                  art: modelData.art.replace("1000x1000", "80x80"), duration: modelData.duration,
                  explicit: modelData.explicit, id: modelData.id, cid: modelData.cid, kind: "songs", type: "songs" })
            onChosen: win.call("jump", [win.queuePos + 1 + index])
            onMenu: (x, y) => win.menuFor(r, x, y, win.queuePos + 1 + index)
        }
    }
    Tag {
        anchors.top: nextHead.bottom
        anchors.topMargin: 12
        visible: page.has && !win.showLyrics && upNext.count === 0
        label: win.autoplay ? "AUTOPLAY PICKS UP AFTER THIS TRACK" : "THE QUEUE ENDS WITH THIS TRACK"
        jp: "終"
    }
}
