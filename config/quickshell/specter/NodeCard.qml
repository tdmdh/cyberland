import QtQuick
import "./common"

Rectangle {
    id: card

    property var node: null
    property bool selected: false
    property bool lit: true

    signal clicked()

    implicitWidth: 340
    implicitHeight: 96

    // Modern Cyber: a raised card, brighter when hovered or selected; selected lights its edge.
    radius: Theme.ctlRadius
    color: Theme.modern ? (selected || mouseArea.containsMouse ? Theme.raisedHi : Theme.raised)
         : selected ? Theme.cardActive : (mouseArea.containsMouse ? Theme.cardHover : Theme.card)
    border.width: Theme.modern ? 0 : 1
    Glow { edge: true; radius: card.radius; on: card.selected; spread: 12 }
    border.color: selected ? Theme.accent : (mouseArea.containsMouse ? Theme.accentEdge : Theme.edge)
    opacity: lit ? 1.0 : 0.28

    Behavior on color { ColorAnimation { duration: Theme.easeFastMs } }
    Behavior on border.color { ColorAnimation { duration: Theme.easeFastMs } }
    Behavior on opacity { NumberAnimation { duration: Theme.easeFastMs } }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: card.clicked()
    }

    // Top status strip
    Row {
        id: topRow
        anchors { left: parent.left; top: parent.top; margins: Theme.pad - 2 }
        spacing: Theme.gap + 2

        Badge {
            text: {
                if (!card.node) return "NODE";
                const c = card.node.media_class || "";
                if (c.indexOf("Sink") >= 0) return "SINK";
                if (c.indexOf("Source") >= 0) return "SOURCE";
                if (c.indexOf("Stream") >= 0 || card.node.app) return "STREAM";
                return "FILTER";
            }
            tint: {
                if (!card.node) return Theme.dim;
                const c = card.node.media_class || "";
                if (c.indexOf("Sink") >= 0) return Theme.accent;
                if (c.indexOf("Source") >= 0) return Theme.accent2;
                if (c.indexOf("Stream") >= 0) return Theme.warn;
                return Theme.dim;
            }
        }

        Badge {
            visible: card.node && card.node.is_default
            text: "DEFAULT"
            tint: Theme.accent
        }

        Badge {
            visible: card.node && card.node.muted
            text: "MUTED"
            tint: Theme.alert
        }
    }

    // State indicator (top-right)
    Row {
        anchors { right: parent.right; top: parent.top; margins: Theme.pad - 2 }
        spacing: Theme.gap + 2

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 7; height: 7; radius: Theme.modern ? 3.5 : 0
            color: {
                if (!card.node) return Theme.dim;
                if (card.node.state === "running") return Theme.accent;
                if (card.node.state === "idle") return Theme.dim;
                return Theme.socket;
            }
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: card.node ? card.node.state.toUpperCase() : ""
            color: Theme.dim
            font.family: Theme.fontDisplay
            font.pixelSize: Theme.szMicro
        }
    }

    // Node Title & Subtitle
    Column {
        id: infoCol
        anchors {
            left: parent.left; leftMargin: Theme.pad
            right: parent.right; rightMargin: Theme.pad
            top: topRow.bottom; topMargin: Theme.gap
        }
        spacing: 1

        Text {
            width: parent.width
            text: card.node ? (card.node.nick || card.node.desc || card.node.name) : ""
            color: Theme.text
            font.family: Theme.fontDisplay
            font.pixelSize: Theme.szValue
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }

        Text {
            width: parent.width
            text: card.node ? (card.node.app ? card.node.app + "  [" + (card.node.pid || "—") + "]" : card.node.name) : ""
            color: Theme.dim
            font.family: Theme.fontMono
            font.pixelSize: Theme.szMicro
            elide: Text.ElideRight
        }
    }

    // Bottom Level & Port status
    Row {
        id: bottomRow
        anchors {
            left: parent.left; leftMargin: Theme.pad
            bottom: parent.bottom; bottomMargin: Theme.pad - 2
        }
        spacing: Theme.pad

        Meter {
            anchors.verticalCenter: parent.verticalCenter
            pct: card.node ? Math.round(card.node.volume * 100) : 0
            segs: 12
            barColor: (card.node && card.node.muted) ? Theme.dim : (card.node && card.node.volume > 1.0 ? Theme.warn : Theme.accent)
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: card.node ? Math.round(card.node.volume * 100) + "%" : "0%"
            color: (card.node && card.node.muted) ? Theme.alert : Theme.text
            font.family: Theme.fontMono
            font.pixelSize: Theme.szMicro
        }
    }

    Text {
        anchors {
            right: parent.right; rightMargin: Theme.pad
            verticalCenter: bottomRow.verticalCenter
        }
        text: {
            if (!card.node || !card.node.ports) return "";
            const inCount = card.node.ports.filter(p => p.direction === "in").length;
            const outCount = card.node.ports.filter(p => p.direction === "out").length;
            return (inCount > 0 ? inCount + " IN " : "") + (outCount > 0 ? outCount + " OUT" : "");
        }
        color: Theme.faint
        font.family: Theme.fontMono
        font.pixelSize: Theme.szMicro
    }
}
