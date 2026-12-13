// Hover preview for the approval card: what the pending tool call would do.
// An Edit reads as a diff (- red, + accent), anything else as plain lines.
// The text is built by hypr/bin/qs-approve and already capped at 24 lines.
// Look only: answering stays on SUPER+CTRL+Y / N, never a click (Approve.qml).
import QtQuick
import "./common"

Column {
    id: card

    property var request: null      // Approve.qml's queue head
    readonly property var lines: card.request && card.request.detail
                                 ? card.request.detail.split("\n") : []

    spacing: 3

    Row {
        spacing: 6
        Text {
            text: "PREVIEW"
            font.family: Theme.fontDisplay
            font.pixelSize: Theme.szMicro
            font.weight: Font.Bold
            font.letterSpacing: Theme.trkLabel
            font.capitalization: Theme.labelCase
            color: Theme.warn
        }
        Text {
            text: card.request ? card.request.tool.toUpperCase() : ""
            font.family: Theme.fontMono
            font.pixelSize: Theme.szMicro
            font.weight: Font.DemiBold
            color: Theme.accent
        }
    }

    Rectangle { visible: !Theme.modern; width: card.width; height: 1; color: Theme.line2 }

    Repeater {
        model: card.lines
        Text {
            required property string modelData
            width: card.width
            text: modelData === "" ? " " : modelData
            elide: Text.ElideRight
            font.family: Theme.fontMono
            font.pixelSize: Theme.szMicro
            color: modelData.startsWith("- ") ? Theme.alert
                 : modelData.startsWith("+ ") ? Theme.accent
                 : (modelData.startsWith("⋯") || modelData.startsWith("# ")) ? Theme.dim
                 : Theme.text
        }
    }
}
