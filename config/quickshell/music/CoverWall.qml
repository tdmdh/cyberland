// The field: a wall of covers. Apple's home, charts or radio shelves, your
// library (playlists, recently added, recently played) or a search's results
// (artists, albums, playlists, stations), in bands, every tile dimmed until you point at it. What is
// playing, and what is open in the lens, stay lit and take the tint.
import QtQuick
import "./common"

Flickable {
    id: f
    contentHeight: col.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    readonly property var jp: ({ home: "おすすめ", browse: "チャート", radio: "ラジオ" })
    readonly property var bands: win.shelves[win.wall] !== undefined
        ? win.shelves[win.wall].map(b => [b.label.toUpperCase(), f.jp[win.wall], b.items])
        : win.wall === "search"
        ? (win.searchRes ? [["ARTISTS", "アーティスト", win.searchRes.artists], ["ALBUMS", "アルバム", win.searchRes.albums],
                            ["PLAYLISTS", "プレイリスト", win.searchRes.playlists], ["STATIONS", "ラジオ", win.searchRes.stations]] : [])
        : (win.lib ? [["PLAYLISTS", "プレイリスト", win.lib.playlists], ["RECENTLY ADDED", "追加", win.lib.added],
                      ["RECENTLY PLAYED", "履歴", win.lib.played]] : [])
    // As many columns as fit at about 104px a tile, then the tiles fill the width.
    readonly property int cols: Math.max(2, Math.floor((f.width + Theme.gap) / 104))
    readonly property real tile: (f.width - (f.cols - 1) * Theme.gap) / f.cols

    function lit(r) {
        return (win.detail !== null && win.detail.id === r.id)
            || (win.item !== null && (r.title === win.item.album || r.title === win.item.artist));
    }

    Column {
        id: col
        width: f.width
        spacing: Theme.gutter

        Tag {
            visible: f.bands.length === 0
            label: win.shelfErrors[win.wall] ? "COULD NOT READ " + win.wall.toUpperCase() + ": " + win.shelfErrors[win.wall].toUpperCase()
                 : win.shelves[win.wall] !== undefined ? "NOTHING HERE YET"
                 : f.jp[win.wall] ? "READING " + win.wall.toUpperCase()
                 : win.wall === "search" ? (win.searching ? "SEARCHING" : "NOTHING FOR “" + win.searchText.toUpperCase() + "”")
                 : win.libError !== "" ? "COULD NOT READ THE LIBRARY: " + win.libError.toUpperCase() : "READING YOUR LIBRARY"
            jp: "読込中"
        }

        Repeater {
            model: f.bands
            Column {
                id: band
                required property var modelData
                width: col.width
                spacing: Theme.pad
                visible: modelData[2].length > 0
                Tag { label: band.modelData[0] + "  " + band.modelData[2].length; jp: band.modelData[1] }
                Flow {
                    width: col.width
                    spacing: Theme.gap
                    Repeater {
                        model: band.modelData[2]
                        Rectangle {
                            id: t
                            required property var modelData
                            readonly property bool on: f.lit(modelData)
                            width: f.tile
                            height: f.tile
                            // Modern Cyber: rounded, no edge; the lens's tiles glow in the tint.
                            radius: Theme.modern ? 6 : 0
                            color: Theme.layer2
                            border.width: Theme.modern ? 0 : t.on ? 2 : 1
                            border.color: t.on ? win.tint : tm.containsMouse ? Theme.accentEdge : Theme.line2
                            Glow { edge: true; radius: t.radius; color: win.tint; on: t.on; spread: 10 }
                            Image {
                                visible: !Theme.modern
                                anchors.fill: parent
                                anchors.margins: t.border.width
                                source: t.modelData.art || ""
                                sourceSize: Qt.size(Math.round(f.tile * 1.5), Math.round(f.tile * 1.5))
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                opacity: t.on || tm.containsMouse ? 1 : 0.42
                                Behavior on opacity { NumberAnimation { duration: Theme.easeFastMs } }
                            }
                            Art {
                                visible: Theme.modern
                                anchors.fill: parent
                                radius: t.radius
                                source: Theme.modern ? (t.modelData.art || "") : ""
                                sourceSize: Qt.size(Math.round(f.tile * 1.5), Math.round(f.tile * 1.5))
                                imageOpacity: t.on || tm.containsMouse ? 1 : 0.42
                                Behavior on imageOpacity { NumberAnimation { duration: Theme.easeFastMs } }
                            }
                            MouseArea {
                                id: tm
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onEntered: win.hover = t.modelData.title + (t.modelData.sub ? "  —  " + t.modelData.sub : "")
                                           + "   " + t.modelData.kind.replace(/s$/, "").toUpperCase()
                                onExited: win.hover = ""
                                onClicked: mouse => {
                                    if (mouse.button === Qt.RightButton) {
                                        const p = mapToItem(null, mouse.x, mouse.y);
                                        win.menuFor(t.modelData, p.x, p.y);
                                    } else win.choose(t.modelData, band.modelData[2]);
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
