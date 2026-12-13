// Apple x Cyberpunk tactile button: instant pointer-down press, optical squircle glass, and specular laser catch.
// Modern Cyber drops the glass: a flat rounded fill one step lighter than
// what it sits on, no edge, no catch; active, the fill and the word take the tint.
import QtQuick
import "."

Rectangle {
    id: btn

    property string text
    property string jp: ""
    property bool   active: false
    property color  tint: Theme.accent

    signal clicked()

    // Hold to fire: with holdMs set a click does nothing; holding fills the
    // button with its tint and `held` fires once it is full, letting go early
    // drains it. For orders that cannot be taken back (log out, power off).
    // Not scaled by the motion pref: the hold is the safety, not decoration.
    property int  holdMs: 0
    signal held()
    readonly property bool hovered: mouseArea.containsMouse
    property real charge: 0

    function hold() {
        if (btn.holdMs <= 0) return;
        drain.stop();
        fill.duration = btn.holdMs * (1 - btn.charge);
        fill.restart();
        Sfx.play("arm");
    }
    function letGo() { if (fill.running) { fill.stop(); drain.restart(); } }
    NumberAnimation {
        id: fill
        target: btn; property: "charge"; to: 1
        onFinished: if (btn.charge >= 1) { btn.held(); drain.restart(); }
    }
    NumberAnimation { id: drain; target: btn; property: "charge"; to: 0; duration: Theme.easeMs; easing.type: Easing.OutCubic }

    implicitWidth: label.implicitWidth + (jpLabel.visible ? jpLabel.implicitWidth + 7 : 0) + (Theme.modern ? 24 : 30)
    implicitHeight: 28
    radius: Theme.ctlRadius

    // Tactile Scale: Compresses on pointer-down instantly (45ms), springs back with inertia
    scale: !btn.enabled ? 1.0 : (mouseArea.pressed ? 0.962 : (mouseArea.containsMouse && !Theme.modern ? 1.015 : 1.0))
    Behavior on scale {
        NumberAnimation {
            duration: mouseArea.pressed ? Theme.tapSnapMs : Theme.easeMs
            easing.type: mouseArea.pressed ? Easing.OutQuad : Easing.OutCubic
        }
    }

    // Smoked sapphire glass chassis
    color: Theme.modern ? (btn.active ? Qt.rgba(btn.tint.r, btn.tint.g, btn.tint.b, 0.20)
                         : btn.enabled && (mouseArea.pressed || mouseArea.containsMouse) ? Theme.raisedHi : Theme.raised)
         : !btn.enabled ? Qt.rgba(Theme.layer1.r, Theme.layer1.g, Theme.layer1.b, 0.35)
         : (btn.active ? btn.tint
         : (mouseArea.pressed ? Theme.cardPressed
         : (mouseArea.containsMouse ? Theme.cardHover : Theme.card)))

    border.width: Theme.modern ? 0 : 1
    border.color: !btn.enabled ? Theme.line2
                : (btn.active ? btn.tint
                : (mouseArea.containsMouse ? Theme.accentEdge : Theme.edge))
    opacity: btn.enabled ? 1.0 : 0.45

    Behavior on color { ColorAnimation { duration: Theme.easeFastMs } }
    Behavior on border.color { ColorAnimation { duration: Theme.easeFastMs } }

    // Top specular light catch (Apple glass optical reflection)
    Rectangle {
        visible: !Theme.modern
        anchors { top: parent.top; left: parent.left; right: parent.right }
        anchors.margins: 1
        height: 1
        radius: 0
        color: "#FFFFFF"
        opacity: btn.active ? 0.40 : (mouseArea.containsMouse ? 0.28 : 0.08)
    }

    // Dynamic tactical status notch / pip (smoothly elongates on hover / active)
    Rectangle {
        id: notch
        visible: !Theme.modern
        width: 3
        height: btn.active ? (parent.height - 8) : (mouseArea.containsMouse ? 12 : 5)
        radius: 0
        anchors.left: parent.left
        anchors.leftMargin: 4
        anchors.verticalCenter: parent.verticalCenter
        color: btn.active ? Theme.onAccent : btn.tint
        opacity: btn.active ? 1.0 : (mouseArea.containsMouse ? 0.95 : 0.50)
        Behavior on height { NumberAnimation { duration: Theme.snapMs; easing.type: Easing.OutCubic } }
    }

    // Top-right micro-reticle tick
    Rectangle {
        visible: !Theme.modern
        width: 4; height: 1
        color: btn.active ? Theme.onAccent : btn.tint
        anchors.right: parent.right; anchors.rightMargin: 3
        anchors.top: parent.top; anchors.topMargin: 3
        opacity: btn.active ? 0.9 : (mouseArea.containsMouse ? 0.75 : 0.35)
    }
    Rectangle {
        visible: !Theme.modern
        width: 1; height: 4
        color: btn.active ? Theme.onAccent : btn.tint
        anchors.right: parent.right; anchors.rightMargin: 3
        anchors.top: parent.top; anchors.topMargin: 3
        opacity: btn.active ? 0.9 : (mouseArea.containsMouse ? 0.75 : 0.35)
    }

    // Lit while active, and while a hold charges it.
    Glow { radius: btn.radius; color: btn.tint; strength: 0.35; on: btn.enabled && (btn.active || btn.charge > 0) }

    Rectangle {
        visible: btn.charge > 0
        width: btn.width * btn.charge
        height: btn.height
        radius: btn.radius
        color: Qt.rgba(btn.tint.r, btn.tint.g, btn.tint.b, 0.45)
    }

    Row {
        anchors.centerIn: parent
        spacing: 7

        Text {
            id: label
            anchors.verticalCenter: parent.verticalCenter
            text: btn.text
            color: !Theme.modern ? (btn.active ? Theme.onAccent : Theme.text)
                 : !btn.enabled ? Theme.faint : Theme.text
            font.family: Theme.fontDisplay
            font.pixelSize: Theme.szBody
            font.letterSpacing: Theme.trkLabel
            font.weight: btn.active ? Font.DemiBold : Font.Medium
            font.capitalization: Theme.labelCase
            Behavior on color { enabled: Theme.modern; ColorAnimation { duration: Theme.easeFastMs } }
        }

        Text {
            id: jpLabel
            anchors.verticalCenter: parent.verticalCenter
            visible: btn.jp !== "" && Theme.showJP
            text: btn.jp
            color: btn.active && !Theme.modern ? Theme.onAccent : btn.tint
            opacity: btn.active ? 0.90 : Theme.opacityJP
            font.family: Theme.fontJP
            font.pixelSize: Theme.szMicro
            font.weight: Theme.weightJP
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        enabled: btn.enabled
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPressed: btn.hold()
        onReleased: btn.letGo()
        onCanceled: btn.letGo()
        onClicked: if (btn.holdMs <= 0) btn.clicked()
    }
}
