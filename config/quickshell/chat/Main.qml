// qs-chat: every bridged network in one inbox. The server, the bridges and
// the logins live in ~/.local/share/qs-chat; this is only the client (see
// Matrix.qml), plus the Links page that connects networks to it.
import QtQuick
import QtQuick.Window
import Quickshell
import "./common"

Window {
    id: win
    width: 1300
    height: 860
    visible: true
    title: "Comms"
    color: "transparent"

    readonly property bool selftest: Qt.application.arguments.indexOf("--selftest") >= 0

    // Every network qs-chat can link. A new bridge is one more entry here (and
    // its bridge running): the filter, the tags and the Links page follow.
    //   status:   bot command whose reply says whether a login exists
    //   linked:   matches that reply when one does
    //   flows:    ways to log in; `input` names what the bot will ask for next
    readonly property var networks: [
        { id: "whatsapp", label: "WHATSAPP", tag: "WA", jp: "携帯", bot: "@whatsappbot:localhost",
          status: "list-logins", linked: /^\* `/m,
          flows: [{ label: "PHONE CODE", cmd: "login phone", input: "PHONE NUMBER, WITH COUNTRY CODE" },
                  { label: "QR CODE", cmd: "login qr" }],
          note: "Links as a companion device, like WhatsApp Web. Your phone stays the primary." },
        { id: "discord", label: "DISCORD", tag: "DC", jp: "集会", bot: "@discordbot:localhost",
          status: "ping", linked: /logged in as/i,
          flows: [{ label: "QR CODE", cmd: "login-qr" }],
          note: "Logs in as your own account, which Discord's terms forbid for clients like this. Bans are rare, not impossible." }
    ]
    function network(id) { return win.networks.find(n => n.id === id) || { label: id.toUpperCase(), tag: id.slice(0, 2).toUpperCase() }; }

    property string filterNet: ""
    property string current: ""          // open room id
    property bool   links: false         // the Links page instead of a chat

    Matrix { id: mx }

    // A new message in a chat you are not looking at, here and now.
    Notifier {
        id: notifier
        client: mx
        onOpen: id => {
            win.open(id);
            Quickshell.execDetached(["hyprctl", "dispatch", 'hl.dsp.focus({ window = "class:^qs-chat$" })']);
        }
    }
    Connections {
        target: mx
        function onAlert(id, items, unread) {
            if (!(win.active && !win.links && win.current === id)) notifier.show(id, items, unread);
        }
    }

    // Orders from anywhere: hypr/bin/qs-do comms <order>
    Remote { app: "chat"; ready: mx.synced; onCommand: line => { win.exec(line); raise(); } }

    Shortcut { sequence: "Ctrl+K"; onActivated: conduit.focusInput() }
    Shortcut { sequence: "Ctrl+L"; onActivated: win.links = !win.links }

    // ---- drawing ----------------------------------------------------------
    // On the Signal Field direction (see depot/Main.qml): the field is a
    // switchboard -- every chat a lane, its last week of messages as ticks,
    // unread lanes lit instead of badged (Switchboard) -- and the lens is the
    // open chat, or Links. The conduit finds and filters; the composer stays
    // with the chat, so nothing typed into the conduit can ever be sent.
    // Modern Cyber: the slab; Hyprland rounds the window to Theme.radius (rules.lua).
    Rectangle { anchors.fill: parent; radius: Theme.radius; color: Theme.modern ? Theme.slab : Theme.card }

    readonly property var lanes: {
        const f = win.find.trim().toLowerCase();
        return mx.chats(win.filterNet).filter(r => (!win.unreadOnly || r.unread > 0)
                                                   && (f === "" || mx.title(r).toLowerCase().indexOf(f) >= 0));
    }
    readonly property int unreadChats: mx.chats("").filter(r => r.unread > 0).length
    property bool   unreadOnly: false
    readonly property string find: conduit.text.startsWith("/") ? "" : conduit.text

    // ---- the conduit's language --------------------------------------------
    //   text            filters the lanes as you type; Enter opens the first
    //   /all /unread /links /<network>      a filter, or the Links lens
    function exec(line) {
        const s = line.trim().toLowerCase();
        win.note = "";
        if (s === "") return;
        const v = s.replace(/^\//, "");
        if (v === "all") { win.filterNet = ""; win.unreadOnly = false; return; }
        if (v === "unread") { win.unreadOnly = !win.unreadOnly; return; }
        if (v === "links") { win.links = !win.links; return; }
        const net = win.networks.find(n => n.id === v || n.tag.toLowerCase() === v);
        if (net) { win.filterNet = win.filterNet === net.id ? "" : net.id; return; }
        // The first lane the same text filtered to, then any chat at all.
        const named = r => mx.title(r).toLowerCase().indexOf(s) >= 0;
        const hit = mx.chats(win.filterNet).find(r => (!win.unreadOnly || r.unread > 0) && named(r)) || mx.chats("").find(named);
        if (hit) win.open(hit.id); else win.note = "NO CHAT CALLED " + s.toUpperCase();
    }
    property string note: ""

    EdgeRuler {
        id: ruler
        width: parent.width
        cells: [
            ["CHATS", "" + mx.chats("").length],
            ["UNREAD", "" + win.unreadChats],
            ["LINE", win.filterNet ? win.network(win.filterNet).label : "ALL"],
            ["WINDOW", "7D"]
        ]
        readout: (mx.online ? "ONLINE" : (mx.error || "CONNECTING"))
                 + (win.current && mx.rooms[win.current] ? "   ·   " + mx.title(mx.rooms[win.current]) : "")
    }

    Item {
        id: body
        anchors { top: ruler.bottom; bottom: conduit.top; left: parent.left; right: parent.right }
        readonly property bool wide: win.width >= 1000
        readonly property int fieldW: Math.min(520, Math.round(body.width * 0.42))

        Switchboard {
            id: board
            x: Theme.gutter
            y: Theme.gutter
            width: body.wide ? body.fieldW : body.width - 2 * Theme.gutter
            height: body.wide ? body.height - 2 * Theme.gutter : Math.round(body.height * 0.36) - Theme.gutter
        }

        // ---- the lens: the open chat, or Links ---------------------------------
        Item {
            x: body.wide ? board.x + board.width + Theme.gutter : 0
            y: body.wide ? 0 : board.y + board.height + Theme.gutter
            width: body.width - x
            height: body.height - y

            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Theme.accentWash }
                    GradientStop { position: 0.4; color: "transparent" }
                }
            }
            Rectangle { width: body.wide ? 1 : parent.width; height: body.wide ? parent.height : 1; color: Theme.line2 }

            Item {
                anchors { fill: parent; margins: Theme.gutter }
                Timeline {
                    id: timeline
                    anchors.fill: parent
                    visible: !win.links && win.current !== ""
                    client: mx
                    roomId: win.current
                }
                Text {
                    anchors.centerIn: parent
                    visible: !win.links && win.current === ""
                    text: "PICK A LANE"
                    color: Theme.faint
                    font.family: Theme.fontDisplay
                    font.pixelSize: Theme.szBody
                    font.letterSpacing: Theme.trkWide
                    font.capitalization: Theme.labelCase
                }
                Loader {
                    anchors.fill: parent
                    active: win.links
                    sourceComponent: Links { client: mx; networks: win.networks }
                }
            }
        }
    }

    Conduit {
        id: conduit
        // Modern Cyber: a thin bar Theme.barInset inside the window.
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: Theme.modern ? Theme.barInset : 0 }
        placeholder: "TYPE TO FIND A CHAT  ·  /UNREAD  /LINKS  /WA  /DC"
        verbs: [{ key: "/all", label: "", active: win.filterNet === "" && !win.unreadOnly },
                { key: "/unread", label: "" + win.unreadChats, active: win.unreadOnly }]
            .concat(win.networks.map(n => ({ key: "/" + n.tag.toLowerCase(), label: n.label.toLowerCase(), active: win.filterNet === n.id })))
            .concat([{ key: "/links", label: "", active: win.links }])
        status: "CTRL+K  FIND    CTRL+L  LINKS    CTRL+O  ATTACH"
        tail: win.note !== "" ? win.note
            : win.find !== "" ? win.lanes.length + " MATCH" + (win.lanes.length === 1 ? "" : "ES") + "  ·  ENTER OPENS THE FIRST"
            : (mx.online ? "online" : (mx.error || "connecting")) + "  ·  enter sends in the chat, shift+enter for a new line"
        tailColor: win.note !== "" ? Theme.warn : Theme.dim
        onCommand: line => win.exec(line)
        onVerb: key => win.exec(key)
    }

    function open(id) {
        win.links = false;
        win.current = id;
        if (win.active) { mx.markRead(id); notifier.dismiss(id); }
    }
    onActiveChanged: if (win.active && win.current) { mx.markRead(win.current); notifier.dismiss(win.current); }

    // ---- `qs-chat --selftest` (apphost/selftest.sh) -------------------------
    // Folds hand-made syncs through an offline client -- message, edit,
    // reaction, reply, redactions, and when a notification is due -- then
    // waits for the real client's first sync against the local server.
    //
    // With QS_CHAT_SELFTEST_FILE naming an image it also sends, for real: a
    // text and that image, through the same upload and send paths as the UI,
    // into #qs-chat-selftest -- a room on the local server with no bridge, so
    // nothing leaves this machine. Never touches a bridged chat.
    Matrix { id: probe; offline: true; userId: "@me:t" }
    Connections {
        id: probeAlerts
        target: probe
        property int n: 0
        property int unread: 0
        function onAlert(id, items, unread) { probeAlerts.n++; probeAlerts.unread = unread; }
    }
    Timer {
        running: win.selftest
        interval: 300
        repeat: true
        property int ticks: 0
        onTriggered: {
            if (ticks++ === 0) {
                const m = (id, c, extra) => Object.assign({ event_id: id, type: "m.room.message", sender: "@a:t",
                                                            origin_server_ts: 1000, content: c }, extra || {});
                probe.fold({ rooms: { join: { "!r": {
                    state: { events: [
                        { type: "m.bridge", state_key: "x", content: { protocol: { id: "whatsapp" }, "com.beeper.room_type": "dm" } },
                        { type: "m.room.member", state_key: "@a:t", content: { membership: "join", displayname: "Ana" } } ] },
                    timeline: { prev_batch: "p", events: [
                        m("$1", { msgtype: "m.text", body: "hi" }),
                        m("$2", { msgtype: "m.text", body: "* hey", "m.new_content": { msgtype: "m.text", body: "hey" },
                                  "m.relates_to": { rel_type: "m.replace", event_id: "$1" } }),
                        { event_id: "$3", type: "m.reaction", sender: "@me:t", content: { "m.relates_to": { rel_type: "m.annotation", event_id: "$1", key: "👍" } } },
                        m("$4", { msgtype: "m.text", body: "> <@a:t> hey\n\nyes", "m.relates_to": { "m.in_reply_to": { event_id: "$1" } } }, { sender: "@me:t" }),
                        m("$5", { msgtype: "m.image", body: "p.jpg", url: "mxc://t/x" }),
                        { event_id: "$6", type: "m.room.redaction", sender: "@a:t", redacts: "$5", content: { redacts: "$5" } },
                        { event_id: "$7", type: "m.room.redaction", sender: "@me:t", content: { redacts: "$3" } } ] },
                    unread_notifications: { notification_count: 2 } } } } });
                const r = probe.rooms["!r"], it = r.index;
                const fail = (what) => console.error("selftest:", what);
                if (r.items.length !== 3) fail("expected 3 items, got " + r.items.length);
                if (it["$1"].body !== "hey" || !it["$1"].edited) fail("edit not applied");
                if (Object.keys(it["$1"].reactions).length !== 0) fail("redacted reaction still counted");
                if (it["$4"].body !== "yes" || it["$4"].reply !== "Ana: hey") fail("reply not resolved: " + JSON.stringify(it["$4"]));
                if (it["$5"].kind !== "deleted") fail("redaction not applied");
                if (probe.chats("").length !== 1 || probe.chats("discord").length !== 0) fail("chat filter");
                if (r.unread !== 2 || !r.dm || probe.preview(r) !== "[deleted]") fail("room fields: " + r.unread + " " + r.dm + " " + probe.preview(r));
                if (probeAlerts.n !== 0) fail("the first sync notified");

                // Later syncs: a message that raises the unread count notifies;
                // one that does not (a muted chat), or one of mine, does not.
                probe.synced = true;
                const next = (id, sender, unread) => probe.fold({ rooms: { join: { "!r": {
                    timeline: { events: [m(id, { msgtype: "m.text", body: "new" }, { sender: sender, origin_server_ts: 2000 })] },
                    unread_notifications: { notification_count: unread } } } } });
                next("$8", "@a:t", 3);
                if (probeAlerts.n !== 1 || probeAlerts.unread !== 3) fail("a new message did not notify");
                next("$9", "@a:t", 3);
                if (probeAlerts.n !== 1) fail("a muted message notified");
                next("$10", "@me:t", 4);
                if (probeAlerts.n !== 1) fail("my own message notified");
                return;
            }
            if (!mx.synced) {
                if (ticks > 40) { console.error("selftest: no sync with the local server:", mx.error); Qt.quit(); }
                return;
            }
            const file = Quickshell.env("QS_CHAT_SELFTEST_FILE");
            if (!file) { Qt.quit(); return; }
            send.step(file);
            if (ticks > 120) { console.error("selftest: send round trip stuck at", send.stage); Qt.quit(); }
        }
    }
    QtObject {
        id: send
        property string stage: "room"
        property string room: ""
        property bool gotText: false
        property bool gotImage: false
        readonly property string tag: "selftest " + Date.now()
        function step(file) {
            if (send.stage === "room") {
                send.stage = "resolving";
                mx.api("GET", "/_matrix/client/v3/directory/room/" + mx.q("#qs-chat-selftest:localhost"), undefined, (st, j) => {
                    if (st === 200) { send.room = j.room_id; send.stage = "wait"; return; }
                    mx.api("POST", "/_matrix/client/v3/createRoom",
                           { room_alias_name: "qs-chat-selftest", name: "qs-chat selftest", preset: "private_chat" },
                           (st2, j2) => { if (st2 === 200) { send.room = j2.room_id; send.stage = "wait"; }
                                          else { console.error("selftest: cannot make the test room", st2); Qt.quit(); } });
                });
            } else if (send.stage === "wait" && mx.rooms[send.room]) {
                send.stage = "sent";
                win.current = send.room;
                mx.send(send.room, send.tag);
                timeline.attach([file]);
            }
        }
    }
    Connections {
        target: mx
        enabled: win.selftest
        function onAppended(id, items) {
            if (id !== send.room || send.stage !== "sent") return;
            const file = Quickshell.env("QS_CHAT_SELFTEST_FILE");
            for (const it of items) {
                if (it.kind === "text" && it.body === send.tag) send.gotText = true;
                if (it.kind === "image" && it.body === file.split("/").pop() && it.url && it.w > 0) send.gotImage = true;
            }
            if (send.gotText && send.gotImage) Qt.quit();
        }
    }
}
