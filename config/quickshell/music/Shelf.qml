// A labelled row of tiles that scrolls sideways.
import QtQuick
import "./common"

Column {
    id: shelf
    property string label
    property string jp
    property var    items: []
    property int    size: 168

    visible: items.length > 0
    spacing: 10

    Section { width: shelf.width; label: shelf.label; jp: shelf.jp }
    ListView {
        width: shelf.width
        height: shelf.size + 46
        orientation: ListView.Horizontal
        spacing: 18
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: shelf.items
        delegate: Tile {
            required property var modelData
            r: modelData
            size: shelf.size
            onChosen: win.choose(modelData, shelf.items)
            onMenu: (x, y) => win.menuFor(modelData, x, y)
        }
    }
}
