// Tactical 45-degree micro-chevron hazard tape for cyberdeck panels and alert states.
// Low-overhead Canvas rendered to an offscreen image cache.
import QtQuick
import "."

Item {
    id: root

    property color stripeColor: Theme.warn
    property color stripeBg: Qt.rgba(0.06, 0.06, 0.06, 0.85)
    property int stripeWidth: 4
    property int gap: 4
    property real angle: 45 // 45 degrees
    property bool pulsing: false

    implicitWidth: 100
    implicitHeight: 12

    clip: true

    // The tape only shows while something destructive waits for its second
    // order, so its appearing is the "armed" sound -- when you are looking.
    onVisibleChanged: if (root.visible && root.Window.active) Sfx.play("arm")

    Canvas {
        id: canvas
        anchors.fill: parent
        renderTarget: Canvas.Image
        antialiasing: true

        onPaint: {
            const ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);

            // Fill background
            ctx.fillStyle = root.stripeBg;
            ctx.fillRect(0, 0, width, height);

            // Draw diagonal stripes
            ctx.fillStyle = root.stripeColor;
            const w = root.stripeWidth;
            const g = root.gap;
            const pitch = w + g;
            if (pitch <= 0 || width <= 0 || height <= 0) return;

            const rad = root.angle * Math.PI / 180;
            const tanAngle = Math.tan(rad);

            // Calculate span to cover entire rectangle at angle
            const offset = height * Math.abs(tanAngle);
            const startX = -offset;
            const endX = width + offset;

            ctx.save();
            ctx.beginPath();
            ctx.rect(0, 0, width, height);
            ctx.clip();

            for (let x = startX; x < endX; x += pitch) {
                ctx.beginPath();
                ctx.moveTo(x, 0);
                ctx.lineTo(x + w, 0);
                ctx.lineTo(x + w + height * tanAngle, height);
                ctx.lineTo(x + height * tanAngle, height);
                ctx.closePath();
                ctx.fill();
            }

            ctx.restore();
        }

        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
    }

    Connections {
        target: root
        function onStripeColorChanged() { canvas.requestPaint(); }
        function onStripeBgChanged() { canvas.requestPaint(); }
        function onStripeWidthChanged() { canvas.requestPaint(); }
        function onGapChanged() { canvas.requestPaint(); }
        function onAngleChanged() { canvas.requestPaint(); }
    }

    // Top/bottom micro-rims for tactical depth
    Rectangle {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: 1
        color: "#FFFFFF"
        opacity: 0.15
    }

    Rectangle {
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        height: 1
        color: "#000000"
        opacity: 0.45
    }

    // Optional subtle breathing pulse when active warning
    SequentialAnimation on opacity {
        running: root.pulsing
        loops: Animation.Infinite
        NumberAnimation { to: 0.60; duration: 450; easing.type: Easing.InOutQuad }
        NumberAnimation { to: 1.00; duration: 450; easing.type: Easing.InOutQuad }
    }
}
