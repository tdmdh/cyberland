// A cover: the image cropped to fill. Cyber 26 draws it square, 1px in from
// its frame; Modern Cyber masks it to `radius` (the frame's, so the corners
// match). One for every cover in the apps, so the mask is written once.
//
//   Rectangle { radius: Theme.modern ? 8 : 0; Art { anchors.fill: parent; radius: parent.radius; source: ... } }
import QtQuick
import QtQuick.Effects
import "."

Item {
    id: art
    property alias source: img.source
    property alias sourceSize: img.sourceSize
    readonly property alias status: img.status
    property real radius: 0
    property real imageOpacity: 1

    Image {
        id: img
        anchors.fill: parent
        anchors.margins: Theme.modern ? 0 : 1
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        opacity: Theme.modern ? 0 : art.imageOpacity
        // The mask samples this layer: the image as cropped, not its raw texture.
        layer.enabled: Theme.modern
    }
    Item {
        id: mask
        anchors.fill: parent
        visible: false
        layer.enabled: Theme.modern
        Rectangle { anchors.fill: parent; radius: art.radius }
    }
    MultiEffect {
        anchors.fill: parent
        visible: Theme.modern && img.status === Image.Ready
        opacity: art.imageOpacity
        source: img
        maskEnabled: true
        maskSource: mask
    }
}
