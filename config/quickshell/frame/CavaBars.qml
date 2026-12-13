// The island's little spectrum: `count` bars following cava's 0-100 levels.
// Live bars keep the desktop compositing at full rate while they show (see
// the cava Process in shell.qml); they show only while music plays.
import QtQuick
import "./common"

Row {
    id: bars

    property int  count: 6
    property var  levels: []        // 0-100 per bar, from cava
    property real barW: 3
    property real maxH: 14
    property real minH: 2.5

    spacing: Math.round(barW * 0.8)
    anchors.verticalCenter: parent ? parent.verticalCenter : undefined

    Repeater {
        model: bars.count
        Rectangle {
            required property int index
            width: bars.barW
            height: Math.max(bars.minH, Math.min(bars.maxH, (bars.levels[index] || 0) / 100 * bars.maxH))
            radius: 0
            color: Theme.accent
            anchors.verticalCenter: parent.verticalCenter
            Behavior on height { NumberAnimation { duration: 35; easing.type: Easing.OutQuad } }
        }
    }
}
