// The lens after a search: its songs. The wall beside it holds the rest of
// what the search found (artists, albums, playlists, stations).
import QtQuick
import "./common"

Item {
    id: lens

    readonly property var songs: win.searchRes ? win.searchRes.songs : []

    Tag { id: head; label: "SONGS · " + win.searchText.toUpperCase(); jp: "曲"; size: Theme.szBody }
    ListView {
        id: list
        anchors { top: head.bottom; topMargin: Theme.pad; left: parent.left; right: parent.right; bottom: parent.bottom }
        clip: true
        spacing: 2
        boundsBehavior: Flickable.StopAtBounds
        model: lens.songs
        delegate: TrackRow {
            required property var modelData
            width: list.width
            r: modelData
            current: win.item !== null && win.item.id === modelData.id
            onChosen: win.choose(modelData, lens.songs)
            onMenu: (x, y) => win.menuFor(modelData, x, y)
        }
        Text {
            anchors.centerIn: parent
            visible: list.count === 0
            text: win.searching ? "SEARCHING" : "NO SONGS"
            color: Theme.faint
            font.family: Theme.fontDisplay
            font.pixelSize: Theme.szBody
            font.letterSpacing: Theme.trkWide
            font.capitalization: Theme.labelCase
        }
    }
}
