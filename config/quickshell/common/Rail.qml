// Modern Cyber's accent rail: the one mark of focus. It slides to the row it
// marks and leaves a short trail of light along the way it came.
//
//   index: the marked row, -1 for none     pitch: row height + spacing
//   span:  the row's height
//
// One property for both "which" and "whether", set imperatively: a separate
// visible flag and y would race, and the trail would start from a stale spot.
import QtQuick
import "."

Item {
    id: rl
    property int   index: -1
    property real  pitch: 0
    property real  span: 0
    property color color: Theme.accent

    width: 2
    property int prev: -1

    function place() {
        if (rl.index < 0) { rl.prev = -1; return; }
        const y = rl.index * rl.pitch;
        if (rl.prev >= 0 && Theme.motion && y !== head.y) {
            trail.down = y > head.y;
            trail.y = Math.min(head.y, y);
            trail.height = Math.abs(y - head.y) + rl.span;
            fade.restart();
            slide.to = y;
            slide.restart();
        } else {
            slide.stop();
            head.y = y;
        }
        rl.prev = rl.index;
    }
    onIndexChanged: rl.place()
    Component.onCompleted: rl.place()

    Rectangle {
        id: trail
        property bool down: true
        width: parent.width
        opacity: 0
        gradient: Gradient {
            GradientStop { position: 0; color: trail.down ? Qt.rgba(rl.color.r, rl.color.g, rl.color.b, 0) : rl.color }
            GradientStop { position: 1; color: trail.down ? rl.color : Qt.rgba(rl.color.r, rl.color.g, rl.color.b, 0) }
        }
        NumberAnimation on opacity { id: fade; running: false; from: 0.6; to: 0; duration: 420; easing.type: Easing.OutQuad }
    }
    Rectangle {
        id: head
        width: parent.width
        height: rl.span
        color: rl.color
        opacity: rl.index >= 0 ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.easeFastMs } }
        Glow { radius: 1; color: rl.color; spread: 14; grow: 2; strength: 0.9 }
        NumberAnimation on y { id: slide; running: false; duration: Theme.easeMs; easing.type: Easing.OutCubic }
    }
}
