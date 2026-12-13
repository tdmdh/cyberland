// Apple x Cyberpunk Dynamic Island Telemetry Capsule:
// Compact status pill that expands fluidly with Apple spring physics into detailed instrumentation.
// Modern Cyber: a flat raised capsule, a round bead that glows on warn/alert,
// a lowercase label; no edge, no catch.
import QtQuick
import "."

Item {
    id: root

    property string label: "SYS"
    property string jp: ""
    property string value: ""
    property string subValue: ""
    property bool   alert: false
    property bool   warn: false
    property color  tint: root.alert ? Theme.alert : (root.warn ? Theme.warn : Theme.accent)
    property bool   expandable: true
    property bool   expanded: false

    default property alias expandedContent: extraSlot.data

    readonly property bool isHovered: mouseArea.containsMouse
    readonly property bool isExpanded: root.expanded || (root.expandable && isHovered)

    implicitWidth: capsule.width
    implicitHeight: 28

    // Tactile Scale on Press (Apple fluid touch response)
    scale: mouseArea.pressed ? 0.965 : (isHovered && !Theme.modern ? 1.015 : 1.0)
    Behavior on scale {
        NumberAnimation {
            duration: mouseArea.pressed ? Theme.tapSnapMs : Theme.easeMs
            easing.type: mouseArea.pressed ? Easing.OutQuad : Easing.OutCubic
        }
    }

    Rectangle {
        id: capsule
        anchors.verticalCenter: parent.verticalCenter
        height: 28
        width: root.isExpanded
               ? Math.max(160, baseRow.implicitWidth + extraSlot.implicitWidth + 32)
               : (baseRow.implicitWidth + 20)
        radius: Theme.modern ? height / 2 : 0 // Sharp precision rectangular telemetry chip

        color: root.alert
               ? Qt.rgba(Theme.alert.r, Theme.alert.g, Theme.alert.b, 0.22)
               : Theme.modern ? (root.isHovered ? Theme.raisedHi : Theme.raised)
               : (root.isHovered ? Theme.cardHover : Theme.card)
        border.width: Theme.modern ? 0 : 1
        border.color: root.alert ? Theme.alert : (root.isHovered ? Theme.accentEdge : Theme.edge)

        // Apple Fluid Spring Behavior (Damping: 1.0, Response: 0.32s)
        Behavior on width {
            NumberAnimation { duration: Theme.morphMs; easing.type: Easing.OutCubic }
        }
        Behavior on color {
            ColorAnimation { duration: Theme.easeFastMs }
        }
        Behavior on border.color {
            ColorAnimation { duration: Theme.easeFastMs }
        }

        // Top edge specular photon refraction catch
        Rectangle {
            visible: !Theme.modern
            anchors { top: parent.top; left: parent.left; right: parent.right }
            anchors.margins: 1
            height: 1
            radius: 0
            color: "#FFFFFF"
            opacity: root.isHovered ? 0.30 : 0.10
        }

        Row {
            id: contentContainer
            anchors.centerIn: parent
            spacing: 8

            Row {
                id: baseRow
                anchors.verticalCenter: parent.verticalCenter
                spacing: 7

                // Glowing optical status bead (sharp micro-pip)
                Rectangle {
                    width: 6; height: 6; radius: Theme.modern ? 3 : 0
                    color: root.tint
                    anchors.verticalCenter: parent.verticalCenter
                    Glow { on: root.alert || root.warn; radius: 3; color: root.tint; spread: 10; grow: 1; strength: 0.9 }

                    // Subtle breathing pulse on alert/warn
                    SequentialAnimation on opacity {
                        running: root.alert || root.warn
                        loops: Animation.Infinite
                        NumberAnimation { to: 0.3; duration: 450 }
                        NumberAnimation { to: 1.0; duration: 450 }
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.label
                    color: Theme.dim
                    font.family: Theme.fontDisplay
                    font.pixelSize: Theme.szMicro
                    font.weight: Font.Bold
                    font.letterSpacing: Theme.trkLabel
                    font.capitalization: Theme.labelCase
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.jp !== "" && !root.isExpanded && Theme.showJP
                    text: root.jp
                    color: Theme.accent
                    opacity: Theme.opacityJP
                    font.family: Theme.fontJP
                    font.pixelSize: Theme.szMicro
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.value
                    color: Theme.text
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.szValue
                    font.weight: Font.DemiBold
                }
            }

            // Expanded telemetry slot that fades in fluidly
            Row {
                id: extraSlot
                anchors.verticalCenter: parent.verticalCenter
                visible: root.isExpanded && (root.subValue !== "" || children.length > 0)
                opacity: root.isExpanded ? 1.0 : 0.0
                spacing: 6

                Behavior on opacity {
                    NumberAnimation { duration: Theme.easeMs }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.subValue !== ""
                    text: "•"
                    color: Theme.faint
                    font.pixelSize: Theme.szMicro
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.subValue !== ""
                    text: root.subValue
                    color: Theme.dim
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.szMicro
                }
            }
        }

        MouseArea {
            id: mouseArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
        }
    }
}
