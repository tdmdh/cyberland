// The island's expanded Cortex card: clean model response.
// Status and the dismiss button are in the top island header.
import QtQuick
import QtQuick.Controls
import "./common"

Item {
    id: card

    property string prompt: ""
    property string response: ""
    property string tool: ""
    property string toolResult: ""
    property string status: "IDLE"  // "IDLE" | "THINKING" | "TOOL" | "STREAMING" | "DONE" | "ERROR"
    property bool active: false

    signal dismiss()

    implicitHeight: Math.min(260, Math.max(32, responseText.implicitHeight))

    Flickable {
        id: flick
        anchors.fill: parent
        clip: true
        contentWidth: width
        contentHeight: responseText.implicitHeight

        ScrollBar.vertical: ScrollBar {
            policy: ScrollBar.AsNeeded
        }

        Text {
            id: responseText
            width: flick.width - 4
            text: {
                if (card.response !== "") {
                    let cursor = (card.status === "STREAMING" || card.status === "THINKING" ? " ▋" : "");
                    // Inject minimalist styling for code blocks
                    let style = "<style>code, pre { font-family: '" + Theme.fontMono + "'; background-color: rgba(255, 255, 255, 0.05); padding: 2px 4px; border-radius: 4px; }</style>";
                    return style + card.response + cursor;
                }
                if (card.status === "LISTENING") return "Listening for voice input…";
                if (card.status === "SPEAKING") return "Speaking…";
                if (card.status === "THINKING" || card.status === "TOOL") {
                    let action = card.status === "TOOL" ? ("Running tool (" + (card.tool || "system") + ")…") : "Thinking…";
                    if (card.prompt && card.prompt !== "Listening…" && card.prompt !== "Listening for voice input…") {
                        return "\"" + card.prompt + "\"\n\n" + action;
                    }
                    return action;
                }
                return "";
            }
            font.family: Theme.fontDisplay
            font.pixelSize: Theme.szBody
            font.weight: Font.Normal
            color: card.status === "ERROR" ? Theme.alert : Theme.text
            wrapMode: Text.Wrap
            lineHeight: 1.35
            textFormat: Text.MarkdownText
            onLinkActivated: (link) => Qt.openUrlExternally(link)

            onTextChanged: {
                Qt.callLater(() => {
                    if (flick.contentHeight > flick.height) {
                        flick.contentY = flick.contentHeight - flick.height;
                    }
                });
            }
        }
    }
}
