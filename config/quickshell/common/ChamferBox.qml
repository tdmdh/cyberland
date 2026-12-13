// 45-degree tactical cut-corner chamfered frame for military cyberdecks.
import QtQuick
import QtQuick.Shapes
import "."

Item {
    id: root

    property int cut: 12
    property bool cutTopLeft: false
    property bool cutTopRight: true
    property bool cutBottomLeft: true
    property bool cutBottomRight: false

    property color strokeColor: Theme.line
    property int strokeWidth: 1
    property color fillColor: "transparent"

    // Optional tactical cyberdeck accents
    property bool reticles: false
    property color reticleColor: root.strokeColor
    property bool notch: false
    property color notchColor: Theme.accent
    property bool hazard: false
    property color hazardColor: Theme.warn
    property color hazardBg: Qt.rgba(0.08, 0.08, 0.08, 0.90)
    property int hazardWidth: 6

    // Draw none of its own: no stroke, lasers, notch or reticles, only the
    // content. Modern Cyber's host draws its own rounded ground instead.
    property bool plain: false

    default property alias content: contentSlot.data

    Shape {
        id: shape
        visible: !root.plain
        anchors.fill: parent
        layer.enabled: true
        layer.samples: 4

        // Primary chamfered chassis outline
        ShapePath {
            strokeColor: root.strokeColor
            strokeWidth: root.strokeWidth
            fillColor: root.fillColor
            joinStyle: ShapePath.MiterJoin

            startX: root.cutTopLeft ? root.cut : 0
            startY: 0

            PathLine { x: root.cutTopRight ? root.width - root.cut : root.width; y: 0 }
            PathLine { x: root.width; y: root.cutTopRight ? root.cut : 0 }

            PathLine { x: root.width; y: root.cutBottomRight ? root.height - root.cut : root.height }
            PathLine { x: root.cutBottomRight ? root.width - root.cut : root.width; y: root.height }

            PathLine { x: root.cutBottomLeft ? root.cut : 0; y: root.height }
            PathLine { x: 0; y: root.cutBottomLeft ? root.height - root.cut : root.height }

            PathLine { x: 0; y: root.cutTopLeft ? root.cut : 0 }
            PathLine { x: root.cutTopLeft ? root.cut : 0; y: 0 }
        }

        // Anamorphic Laser Horizon & Prismatic Edge Diffraction (coherent light rim)
        ShapePath {
            strokeColor: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.55)
            strokeWidth: 1
            fillColor: "transparent"

            startX: root.cutTopLeft ? root.cut : 0
            startY: 0

            PathLine { x: root.cutTopRight ? root.width - root.cut : root.width; y: 0 }
        }

        // Concentrated specular white laser core (focal glint)
        ShapePath {
            strokeColor: Qt.rgba(1.0, 1.0, 1.0, 0.40)
            strokeWidth: 1
            fillColor: "transparent"

            startX: (root.cutTopLeft ? root.cut : 0) + 14
            startY: 0

            PathLine { x: Math.max((root.cutTopLeft ? root.cut : 0) + 14, (root.cutTopRight ? root.width - root.cut : root.width) - 14); y: 0 }
        }

        // Prismatic chromatic dispersion along top chamfers
        ShapePath {
            strokeColor: root.cutTopRight ? Qt.rgba(Theme.accent2.r, Theme.accent2.g, Theme.accent2.b, 0.40) : "transparent"
            strokeWidth: 1
            fillColor: "transparent"

            startX: root.width - root.cut
            startY: 0
            PathLine { x: root.width; y: root.cut }
        }

        ShapePath {
            strokeColor: root.cutTopLeft ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.40) : "transparent"
            strokeWidth: 1
            fillColor: "transparent"

            startX: 0
            startY: root.cut
            PathLine { x: root.cut; y: 0 }
        }
    }

    // Tactical Status Notch
    Rectangle {
        visible: root.notch && !root.hazard && !root.plain
        width: 3
        height: Math.min(20, Math.max(12, root.height * 0.35))
        color: root.notchColor
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter

        // Status notch micro-glint
        Rectangle {
            anchors { top: parent.top; left: parent.left; right: parent.right }
            height: 1
            color: "#ffffff"
            opacity: 0.5
        }
    }

    // Tactical Micro-Hazard Chevron Hatching (tactical caution seam)
    HazardTape {
        visible: root.hazard
        width: root.hazardWidth
        height: Math.min(36, Math.max(18, root.height * 0.45))
        stripeColor: root.hazardColor
        stripeBg: root.hazardBg
        stripeWidth: 3
        gap: 3
        angle: 45
        pulsing: true
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
    }

    // Tactical corner avionics ticks (uncut corners)
    // Top-Left
    Item {
        visible: root.reticles && !root.cutTopLeft && !root.plain
        anchors.left: parent.left; anchors.top: parent.top
        anchors.margins: 3
        width: 6; height: 6
        Rectangle { width: 5; height: 1; color: root.reticleColor; opacity: 0.75 }
        Rectangle { width: 1; height: 5; color: root.reticleColor; opacity: 0.75 }
    }
    // Top-Right
    Item {
        visible: root.reticles && !root.cutTopRight && !root.plain
        anchors.right: parent.right; anchors.top: parent.top
        anchors.margins: 3
        width: 6; height: 6
        Rectangle { anchors.right: parent.right; width: 5; height: 1; color: root.reticleColor; opacity: 0.75 }
        Rectangle { anchors.right: parent.right; width: 1; height: 5; color: root.reticleColor; opacity: 0.75 }
    }
    // Bottom-Left
    Item {
        visible: root.reticles && !root.cutBottomLeft && !root.plain
        anchors.left: parent.left; anchors.bottom: parent.bottom
        anchors.margins: 3
        width: 6; height: 6
        Rectangle { anchors.bottom: parent.bottom; width: 5; height: 1; color: root.reticleColor; opacity: 0.75 }
        Rectangle { anchors.bottom: parent.bottom; width: 1; height: 5; color: root.reticleColor; opacity: 0.75 }
    }
    // Bottom-Right
    Item {
        visible: root.reticles && !root.cutBottomRight && !root.plain
        anchors.right: parent.right; anchors.bottom: parent.bottom
        anchors.margins: 3
        width: 6; height: 6
        Rectangle { anchors.right: parent.right; anchors.bottom: parent.bottom; width: 5; height: 1; color: root.reticleColor; opacity: 0.75 }
        Rectangle { anchors.right: parent.right; anchors.bottom: parent.bottom; width: 1; height: 5; color: root.reticleColor; opacity: 0.75 }
    }

    Item {
        id: contentSlot
        anchors.fill: parent
    }
}
