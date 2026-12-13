// The island's expanded agent card: who is running, doing what, for how long.
//
// `sessions` is Agents.qml's live list, most recent first. Up to three get a row;
// the footer counts belong to the most recent one. Rows are a fixed three slots
// reading from the list rather than a Repeater over it, so an event arriving
// (which replaces the list) updates text in place instead of rebuilding rows.
import QtQuick
import "./common"

Item {
    id: card

    property var sessions: []
    // True while the island is open. Only then does the age counter tick.
    property bool active: false
    property double now: Date.now()

    // Not `top`: Item already has a final property of that name.
    readonly property var lead: sessions.length > 0 ? sessions[0] : null

    implicitHeight: col.implicitHeight

    Timer {
        interval: 1000; repeat: true; triggeredOnStart: true
        running: card.active
        onTriggered: card.now = Date.now()
    }

    function age(ms: real): string {
        const s = Math.max(0, Math.floor(ms / 1000));
        if (s < 60) return s + "s";
        const m = Math.floor(s / 60);
        if (m < 60) return m + "m" + (s % 60 < 10 ? "0" : "") + (s % 60);
        return Math.floor(m / 60) + "h" + (m % 60 < 10 ? "0" : "") + (m % 60);
    }

    function tokens(n: real): string {
        if (!n || n <= 0) return "--";
        return n >= 1000 ? (n / 1000).toFixed(n < 10000 ? 1 : 0) + "K" : String(n);
    }

    Column {
        id: col
        width: parent.width
        spacing: 5

        Row {
            spacing: 8
            Tag { label: "AGENTS"; jp: "代理" }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: card.sessions.length + " LIVE"
                color: Theme.dim
                font.family: Theme.fontMono
                font.pixelSize: Theme.szMicro
            }
        }

        Repeater {
            model: 3

            Row {
                id: row
                required property int index
                readonly property var s: card.sessions[index]

                visible: s !== undefined
                height: 14
                spacing: 8

                // Accent is running, dim is thinking, amber is waiting on you:
                // colour still only reports what needs attention.
                Rectangle {
                    width: 5; height: 5
                    anchors.verticalCenter: parent.verticalCenter
                    color: !row.s ? "transparent"
                         : row.s.state === "RUN" ? Theme.accent
                         : row.s.state === "WAITING" ? Theme.warn : Theme.dim
                }
                Text {
                    width: 76
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.s ? (row.s.proj || row.s.sess) : ""
                    elide: Text.ElideRight
                    color: Theme.dim
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.szMicro
                }
                Text {
                    width: 64
                    anchors.verticalCenter: parent.verticalCenter
                    text: !row.s ? "" : row.s.state === "RUN" ? row.s.tool.toUpperCase() : row.s.state
                    elide: Text.ElideRight
                    color: row.s && row.s.state === "WAITING" ? Theme.warn : Theme.accent
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.szMicro
                    font.weight: Font.DemiBold
                }
                Text {
                    width: Math.max(0, card.width - 5 - 76 - 64 - 34 - 4 * row.spacing)
                    anchors.verticalCenter: parent.verticalCenter
                    text: !row.s ? "" : row.s.state === "WAITING" ? row.s.msg : row.s.arg
                    elide: Text.ElideMiddle
                    color: Theme.text
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.szMicro
                }
                Text {
                    width: 34
                    horizontalAlignment: Text.AlignRight
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.s ? card.age(card.now - row.s.since) : ""
                    color: Theme.dim
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.szMicro
                }
            }
        }

        Row {
            visible: card.lead !== null
            spacing: 12
            Readout { label: "CALLS"; value: card.lead ? String(card.lead.calls) : "" }
            Readout {
                label: "ERR"
                value: card.lead ? String(card.lead.errs) : ""
                valueColor: card.lead && card.lead.errs > 0 ? Theme.alert : Theme.text
            }
            Readout { label: "CTX"; value: card.lead ? card.tokens(card.lead.ctx) : "" }
        }
    }
}
