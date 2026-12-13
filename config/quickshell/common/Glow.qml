// Modern Cyber's light: a soft bloom in `color` around its parent's shape,
// drawn beneath the parent (z -1). Only what is live gets one -- an active
// button, the rail, a live meter, a focused well -- so the glow itself says
// "lit" and everything else stays matte. `edge` blooms the outline instead
// of the fill, for wells, whose inside has to stay dark. Off in Cyber 26.
//
//   Btn { Glow { radius: parent.radius; color: btn.tint; on: btn.active } }
import QtQuick
import QtQuick.Effects
import "."

Item {
    id: g
    property bool  on: true
    property color color: Theme.accent
    property real  radius: 0
    property bool  edge: false
    property int   spread: 20          // how far the light reaches past the shape, px
    // A 2px line blurred spreads too little light to see: `grow` fattens the
    // shape before the blur, and `strength` is how bright the bloom is.
    property real  grow: 0
    property real  strength: g.edge ? 0.9 : 0.5

    anchors.fill: parent
    z: -1
    opacity: g.on && Theme.modern ? 1 : 0
    visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: Theme.easeMs; easing.type: Easing.OutCubic } }

    Rectangle {
        id: shape
        anchors.fill: parent
        anchors.margins: -g.grow
        radius: g.radius + g.grow
        color: g.edge ? "transparent" : g.color
        border.width: g.edge ? 2 : 0
        border.color: g.color
        visible: false
        layer.enabled: g.visible
    }
    MultiEffect {
        anchors.fill: shape
        source: shape
        blurEnabled: true
        blur: 1.0
        blurMax: g.spread
        opacity: g.strength
    }
}
