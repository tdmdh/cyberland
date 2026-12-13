// Album art in a small bordered square, a ♪ until (or unless) it loads.
import QtQuick
import QtQuick.Effects
import "./common"

Rectangle {
    id: art

    property int size: 20
    property string source: ""

    width: size; height: size
    // Modern Cyber: rounded, no edge; the art masked to the same corners.
    radius: Theme.modern ? 6 : 0
    color: Theme.modern ? Theme.raised : Theme.card
    border.width: Theme.modern ? 0 : 1
    border.color: Theme.accentEdge
    anchors.verticalCenter: parent ? parent.verticalCenter : undefined
    clip: true

    Image {
        id: img
        anchors.fill: parent
        anchors.margins: Theme.modern ? 0 : 1
        opacity: Theme.modern ? 0 : 1
        layer.enabled: Theme.modern
        source: art.source
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        sourceSize.width: art.size * 2
        sourceSize.height: art.size * 2
        visible: status === Image.Ready && art.source !== ""
    }
    Item {
        id: artMask
        anchors.fill: parent
        visible: false
        layer.enabled: Theme.modern
        Rectangle { anchors.fill: parent; radius: art.radius }
    }
    MultiEffect {
        anchors.fill: parent
        visible: Theme.modern && img.visible
        source: img
        maskEnabled: true
        maskSource: artMask
    }
    Text {
        anchors.centerIn: parent
        visible: !img.visible
        text: "♪"
        color: Theme.accent
        font.pixelSize: Theme.szBody
    }
}
