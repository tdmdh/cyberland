// Links: which networks are connected, and the way to connect one.
//
// Everything here is the bridge bot's own conversation, driven by the network
// list in Main.qml: a status command whose reply says linked or not, one
// button per login flow, and the bot's answers drawn properly -- a pairing
// code large, a QR code as an image that follows its refreshes -- with an
// input for whatever the bot asks next. A future bridge needs no new UI.
import QtQuick
import "./common"

Flickable {
    id: page

    property var client
    property var networks: []

    contentHeight: cards.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    Column {
        id: cards
        width: page.width
        spacing: Theme.bay
        Repeater {
            model: page.networks
            Card { required property var modelData; net: modelData; width: cards.width }
        }
    }

    component Card: Column {
        id: card
        property var net

        spacing: Theme.pad

        property string roomId: page.client.botRoom(card.net.bot)
        property double statusAt: 0
        property double cmdAt: 0
        property string awaiting: ""          // what the bot will ask for after a flow starts
        property double now: Date.now()
        Timer { interval: 1000; running: card.statusAt > 0 && card.statusReply === null; repeat: true; onTriggered: card.now = Date.now() }

        // A copy: the client appends to the room's array in place, and a var
        // given the same array again does not count as changed.
        readonly property var items: { page.client.rev; const r = page.client.rooms[card.roomId]; return r ? r.items.slice() : []; }
        readonly property var statusReply: card.items.find(i => i.sender === card.net.bot && i.ts >= card.statusAt - 500) || null
        readonly property bool linked: card.statusReply !== null && card.net.linked.test(card.statusReply.body)
        readonly property string status: card.statusAt === 0 ? "" : card.statusReply ? (card.linked ? "LINKED" : "NOT LINKED")
                                       : card.now - card.statusAt > 10000 ? "BRIDGE NOT ANSWERING" : "CHECKING"
        // The conversation since the last thing asked of the bot.
        readonly property var log: card.items.filter(i => i.ts >= card.cmdAt - 500).slice(-8)
        readonly property var qr: card.log.slice().reverse().find(i => i.kind === "image" && i.url) || null
        readonly property string code: { const m = card.log.map(i => i.body.match(/\b[A-Z0-9]{4}-[A-Z0-9]{4}\b/)).filter(x => x).pop(); return m ? m[0] : ""; }

        // The bot reads only what arrives after it joins; a new room gets a
        // moment before the first command.
        function ensureRoom(then) {
            if (card.roomId) { then(); return; }
            page.client.openBotRoom(card.net.bot, id => { card.roomId = id; Qt.callLater(() => wait.start()); });
            wait.then = then;
        }
        Timer { id: wait; interval: 2500; property var then: null; onTriggered: if (then) then() }

        function command(text) {
            card.ensureRoom(() => { card.cmdAt = Date.now(); page.client.send(card.roomId, text); });
        }
        function check() {
            card.ensureRoom(() => { card.statusAt = Date.now(); card.now = Date.now(); page.client.send(card.roomId, card.net.status); });
        }
        function startFlow(f) {
            card.awaiting = f.input || "";
            card.command(f.cmd);
            if (f.input) input.focusInput();
        }
        Component.onCompleted: card.check()

        // A finished login re-checks by itself.
        Connections {
            target: page.client
            function onAppended(rid, items) {
                if (rid !== card.roomId) return;
                if (items.some(i => i.sender === card.net.bot && /successfully logged in|logged in as/i.test(i.body)
                                    && i.ts > card.cmdAt)) { card.awaiting = ""; card.check(); }
            }
        }

        // ---- head -------------------------------------------------------
        Row {
            spacing: Theme.gutter
            Tag { anchors.verticalCenter: parent.verticalCenter; label: card.net.label; jp: card.net.jp; size: Theme.szValue }
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: Theme.gap + 2
                Pip { running: card.status === "CHECKING"; size: 6; color: card.linked ? Theme.accent : card.status === "CHECKING" ? Theme.dim : Theme.warn }
                Text {
                    text: card.status
                    color: card.linked ? Theme.text : card.status === "BRIDGE NOT ANSWERING" ? Theme.alert : Theme.dim
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.szBody
                    font.weight: Font.Bold
                }
            }
        }
        Text {
            width: card.width
            wrapMode: Text.WordWrap
            text: card.status === "BRIDGE NOT ANSWERING"
                  ? "NO REPLY FROM " + card.net.bot + ".  IS IT RUNNING?  systemctl --user status qs-chat-" + card.net.id
                  : card.net.note.toUpperCase()
            color: Theme.faint
            font.family: Theme.fontDisplay
            font.pixelSize: Theme.szMicro
            font.letterSpacing: Theme.trkLabel
            font.capitalization: Theme.labelCase
        }
        Row {
            spacing: Theme.gap
            Repeater {
                model: card.net.flows
                Btn {
                    required property var modelData
                    text: (card.linked ? "RELINK · " : "LINK · ") + modelData.label
                    onClicked: card.startFlow(modelData)
                }
            }
            Btn { text: "CHECK"; onClicked: card.check() }
            Btn { text: "CANCEL"; visible: card.cmdAt > 0; onClicked: { card.awaiting = ""; card.command("cancel"); } }
        }

        // ---- the bot conversation ---------------------------------------
        Row {
            visible: card.cmdAt > 0
            spacing: Theme.gutter

            Column {
                width: card.width - (qrBox.visible ? qrBox.width + Theme.gutter : 0)
                spacing: Theme.gap + 2

                // A pairing code, large: it is read off this screen and typed on a phone.
                Rectangle {
                    visible: card.code !== ""
                    width: codeText.implicitWidth + 2 * Theme.gutter
                    height: codeText.implicitHeight + Theme.gutter
                    radius: Theme.ctlRadius
                    color: Theme.modern ? Theme.raised : Theme.socket
                    border.width: Theme.modern ? 0 : 1
                    border.color: Theme.accentEdge
                    Glow { edge: true; radius: parent.radius; spread: 12 }   // live: it expires
                    Text {
                        id: codeText
                        anchors.centerIn: parent
                        text: card.code
                        color: Theme.accent
                        font.family: Theme.fontMono
                        font.pixelSize: 34
                        font.letterSpacing: 4
                        font.weight: Font.Bold
                    }
                }
                Repeater {
                    model: card.log.filter(i => i.kind !== "image")
                    Text {
                        required property var modelData
                        width: parent.width
                        wrapMode: Text.Wrap
                        textFormat: Text.PlainText
                        text: (modelData.sender === page.client.userId ? "›  " : "") + modelData.body.replace(/\*\*|`/g, "")
                        color: modelData.sender === page.client.userId ? Theme.dim : Theme.text
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.szMicro
                    }
                }
                Field {
                    id: input
                    width: Math.min(parent.width, 460)
                    placeholder: card.awaiting || "A COMMAND FOR THE BRIDGE BOT  (help)"
                    onAccepted: {
                        if (input.text.trim() === "") return;
                        page.client.send(card.roomId, input.text.trim());
                        input.text = "";
                        card.awaiting = "";
                    }
                }
            }

            // A QR code, on white: phones read dark-on-light.
            Rectangle {
                id: qrBox
                visible: card.qr !== null
                width: 232; height: 232
                color: "white"
                Image {
                    anchors.fill: parent
                    anchors.margins: 8
                    source: card.qr ? page.client.media(card.qr.url, 0) : ""
                    fillMode: Image.PreserveAspectFit
                    smooth: false
                    cache: false
                }
            }
        }

        Rectangle { visible: !Theme.modern; width: card.width; height: 1; color: Theme.edge }
    }
}
