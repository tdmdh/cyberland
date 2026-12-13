// An album, playlist or artist: its head, then its tracks. Artists get their
// top songs and a shelf of albums.
import QtQuick
import "./common"

Item {
    id: page

    readonly property var  target: win.detail
    property var    info: null
    property string error: ""
    readonly property bool isArtist: page.target !== null && page.target.type.endsWith("artists")
    readonly property var  tracks: page.info ? page.info.tracks : []

    function load() {
        if (!page.target) return;
        const want = page.target;
        page.info = null;
        page.error = "";
        win.call("detail", [want.type, want.id], (d, err) => {
            if (!page || want !== page.target) return;
            page.info = d;
            page.error = err;
        });
    }
    onTargetChanged: load()
    Component.onCompleted: load()

    function isCurrent(r) {
        return win.item !== null && (win.item.id === r.id || (win.item.title === r.title && win.item.artist === r.sub));
    }
    function playFrom(i) {
        if (page.info.container) win.call("play", [page.target.type, page.target.id, i]);
        else win.call("playSongs", [page.tracks.map(x => x.id), i]);
    }
    readonly property int totalMinutes: Math.round(page.tracks.reduce((a, x) => a + x.duration, 0) / 60)

    // ---- head ---------------------------------------------------------------
    Item {
        id: head
        width: parent.width
        height: cover.height

        Rectangle {
            id: cover
            width: page.width < 700 ? 150 : 220; height: width
            radius: Theme.ctlRadius
            color: Theme.layer2
            border.width: Theme.modern ? 0 : 1   // only a colour draws a 1px border by default
            border.color: Theme.line2
            Art {
                anchors.fill: parent
                radius: cover.radius
                source: page.info ? page.info.head.art.replace("400x400", "600x600") : ""
            }
        }
        Column {
            anchors.left: cover.right
            anchors.leftMargin: 26
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            spacing: 8

            Tag {
                label: page.target ? page.target.type.replace("library-", "LIBRARY ").replace(/s$/, "").toUpperCase() : ""
            }
            GlitchText {
                width: parent.width
                text: page.info ? page.info.head.title : (page.error !== "" ? "Could not open this" : "")
                color: Theme.text
                fontFamily: Theme.fontDisplay
                pixelSize: 32
                weight: Font.Bold
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                elide: Text.ElideRight
                letterSpacing: 0
            }
            Text {
                width: parent.width
                visible: text !== ""
                text: page.info ? page.info.head.sub : page.error
                color: win.tint
                font.family: Theme.fontDisplay
                font.pixelSize: Theme.szValue + 1
                elide: Text.ElideRight
            }
            Text {
                text: page.info && page.tracks.length > 0
                      ? page.tracks.length + (page.isArtist ? " TOP SONGS" : " TRACKS") + "  ·  " + page.totalMinutes + " MIN" : ""
                color: Theme.dim
                font.family: Theme.fontMono
                font.pixelSize: Theme.szMicro + 1
                font.letterSpacing: Theme.trkLabel
                font.capitalization: Theme.labelCase
            }
            Row {
                spacing: 8
                topPadding: 6
                Btn {
                    text: "▶  PLAY"
                    active: true
                    tint: win.tint
                    enabled: page.tracks.length > 0
                    onClicked: page.playFrom(0)
                }
                Btn {
                    text: "SHUFFLE"
                    jp: "乱順"
                    enabled: page.tracks.length > 0
                    tint: win.tint
                    onClicked: {
                        if (win.shuffle === 0) win.call("shuffle");
                        page.playFrom(Math.floor(Math.random() * page.tracks.length));
                    }
                }
                Btn {   // artists: a station of them and their like
                    visible: page.isArtist
                    text: "STATION"
                    jp: "局"
                    tint: win.tint
                    onClicked: win.station("artists", page.target.id)
                }
                Btn {   // a catalog album or playlist, into the library
                    visible: page.info !== null && !page.isArtist && !page.target.type.startsWith("library-")
                    text: "+  LIBRARY"
                    tint: win.tint
                    onClicked: win.addToLibrary(page.info.head)
                }
                Btn {
                    text: "◀  BACK"
                    onClicked: win.back()
                }
            }
        }
    }

    Tag {
        anchors.top: head.bottom
        anchors.topMargin: 24
        visible: (!page.info && page.error === "") || (page.info !== null && page.tracks.length === 0)
        label: page.info ? "THIS " + (page.isArtist ? "ARTIST HAS NO SONGS HERE" : "LIST IS EMPTY") : "LOADING"
        jp: page.info ? "空" : "読込中"
    }

    // ---- tracks (and an artist's albums) ------------------------------------
    Shelf {
        id: albums
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        size: 130
        label: "ALBUMS"; jp: "アルバム"
        items: page.info ? page.info.albums : []
    }

    ListView {
        id: list
        anchors {
            left: parent.left; right: parent.right
            top: head.bottom; topMargin: 22
            bottom: albums.visible ? albums.top : parent.bottom
            bottomMargin: albums.visible ? 18 : 0
        }
        clip: true
        spacing: 1
        boundsBehavior: Flickable.StopAtBounds
        model: page.tracks
        delegate: TrackRow {
            required property var modelData
            required property int index
            width: list.width
            r: modelData
            // Albums number their tracks; playlists and top songs show covers.
            number: page.target && page.target.type.endsWith("albums") ? (modelData.track || index + 1) : 0
            current: page.isCurrent(modelData)
            onChosen: page.playFrom(index)
            onMenu: (x, y) => win.menuFor(modelData, x, y)
        }
    }
}
