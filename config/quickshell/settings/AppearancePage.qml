// Wallpaper, and the palette it produces. The palette is read-only on
// purpose: every colour comes from the wallpaper (hypr/bin/tokyo-palette),
// so choosing a wallpaper *is* choosing the colours.
import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import "./common"

Item {
    id: page

    readonly property string home: Quickshell.env("HOME")
    property string current: ""
    property string applying: ""

    // set-wallpaper writes this first, so it names the wallpaper in force (or
    // on its way) whichever tool set it -- this page or the deck's PALETTE.
    FileView {
        path: page.home + "/.cache/hypr/wallpaper-source"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { page.current = text().trim(); page.showCurrent(); }
    }

    // Open on the wallpaper in force; Contain, so applying one never jumps.
    function showCurrent() {
        const i = walls.indexOf("file://" + page.current);
        if (i < 0) return;
        grid.currentIndex = i;
        grid.positionViewAtIndex(i, GridView.Contain);
    }

    function apply(path) {
        page.applying = path;
        Quickshell.execDetached([page.home + "/.config/hypr/bin/set-wallpaper", path]);
    }

    Section { id: wallHead; label: "WALLPAPER"; jp: "壁紙"; heading: true }

    SettingRow {
        id: folderRow
        anchors.top: wallHead.bottom
        anchors.topMargin: Theme.pad
        label: "FOLDER"; jp: "場所"
        note: "JPG, PNG AND WEBP IN IT.  THE DECK'S PALETTE READS IT TOO."
        TextSetting {
            key: "wallpaper.dir"
            fallback: "~/Pictures/wallpapers"
            status: walls.status === FolderListModel.Loading ? ""
                  : walls.status !== FolderListModel.Ready ? "NOT FOUND"
                  : walls.count === 0 ? "EMPTY" : walls.count + " IMAGES"
            bad: status === "NOT FOUND" || status === "EMPTY"
        }
    }

    GridView {
        id: grid
        anchors {
            top: folderRow.bottom; topMargin: Theme.pad
            left: parent.left; right: parent.right
            bottom: paletteHead.top; bottomMargin: Theme.gutter
        }
        clip: true
        activeFocusOnTab: true
        keyNavigationEnabled: true
        cellWidth: Math.floor(width / 4)
        cellHeight: Math.round(cellWidth * 9 / 16)
        Keys.onReturnPressed: if (grid.currentItem) page.apply(grid.currentItem.filePath)
        Keys.onSpacePressed: if (grid.currentItem) page.apply(grid.currentItem.filePath)

        model: FolderListModel {
            id: walls
            onCountChanged: page.showCurrent()
            folder: "file://" + Prefs.path(Prefs.get("wallpaper.dir", "~/Pictures/wallpapers"))
            nameFilters: ["*.jpg", "*.jpeg", "*.png", "*.webp"]
            caseSensitive: false
            showDirs: false
            sortField: FolderListModel.Name
        }

        delegate: Item {
            id: cell
            required property string filePath
            required property url fileUrl
            required property int index
            readonly property bool isCurrent: cell.filePath === page.current
            readonly property bool isApplying: cell.filePath === page.applying && !cell.isCurrent
            width: grid.cellWidth
            height: grid.cellHeight

            Image {
                id: thumb
                anchors.fill: parent
                anchors.margins: Theme.gap
                source: cell.fileUrl
                sourceSize.width: 320
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                opacity: status === Image.Ready ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Theme.easeMs } }
            }
            Rectangle {
                anchors.fill: thumb
                color: "transparent"
                border.width: 1
                border.color: cell.isCurrent ? Theme.accent
                            : (hover.containsMouse || (grid.activeFocus && grid.currentIndex === cell.index))
                              ? Theme.accentEdge : Theme.edge
                Behavior on border.color { ColorAnimation { duration: Theme.easeFastMs } }
            }
            Corners { anchors.fill: thumb; anchors.margins: -2; arm: 10; visible: cell.isCurrent }

            Rectangle {
                visible: cell.isApplying
                anchors { left: thumb.left; right: thumb.right; bottom: thumb.bottom }
                height: 18
                color: Theme.cardDark
                Row {
                    anchors.centerIn: parent
                    spacing: Theme.gap + 2
                    Pip { running: cell.isApplying; color: Theme.accent }
                    Text {
                        text: "APPLYING"
                        color: Theme.text
                        font.family: Theme.fontDisplay
                        font.pixelSize: Theme.szMicro
                        font.letterSpacing: Theme.trkLabel
                        font.capitalization: Theme.labelCase
                    }
                }
            }

            MouseArea {
                id: hover
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: { grid.currentIndex = cell.index; page.apply(cell.filePath); }
            }
        }
    }

    Section {
        id: paletteHead
        anchors.bottom: paletteNote.top
        anchors.bottomMargin: Theme.gap
        label: "PALETTE"
        jp: "配色"
    }
    Text {
        id: paletteNote
        anchors.bottom: swatches.top
        anchors.bottomMargin: Theme.pad
        text: "FROM THE WALLPAPER.  ALERT AND WARN ARE FIXED: COLOUR HERE ONLY EVER MEANS WRONG."
        color: Theme.faint
        font.family: Theme.fontDisplay
        font.pixelSize: Theme.szMicro
        font.letterSpacing: Theme.trkLabel
        font.capitalization: Theme.labelCase
    }

    Flow {
        id: swatches
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        spacing: Theme.pad
        Repeater {
            model: [["BG", "bg"], ["LAYER 1", "layer1"], ["LAYER 2", "layer2"], ["LAYER 3", "layer3"],
                    ["TEXT", "text"], ["DIM", "dim"], ["LINE", "line"], ["ACCENT", "accent"],
                    ["ACCENT 2", "accent2"], ["ACC DIM", "accentDim"], ["ALERT", "alert"], ["WARN", "warn"]]
            Column {
                required property var modelData
                spacing: 3
                Rectangle {
                    width: 54; height: 28
                    color: Theme[modelData[1]]
                    border.width: 1
                    border.color: Theme.edge
                    Behavior on color { ColorAnimation { duration: Theme.morphMs } }
                }
                Text {
                    text: modelData[0]
                    color: Theme.dim
                    font.family: Theme.fontDisplay
                    font.pixelSize: Theme.szMicro
                    font.letterSpacing: Theme.trkLabel
                    font.capitalization: Theme.labelCase
                }
                Text {
                    text: String(Theme[modelData[1]]).toUpperCase()
                    color: Theme.text
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.szMicro
                }
            }
        }
    }
}
