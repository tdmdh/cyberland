// The open chat: its messages, newest at the bottom, and the composer.
//
// The ListView runs bottom-to-top with the newest message at index 0, so new
// messages insert at 0 and older pages append at the end -- neither moves
// what you are reading. Its ListModel is fed by the client's signals rather
// than bound to an array, for the same reason.
import QtQuick
import QtQuick.Window
import QtQuick.Dialogs
import Quickshell
import Quickshell.Io
import "./common"

Item {
    id: tl

    property var    client
    property string roomId: ""
    readonly property var room: { tl.client.rev; return tl.client.rooms[tl.roomId] || null; }

    ListModel { id: msgs }

    function row(it, r) {
        r = r || tl.client.rooms[tl.roomId];
        const rx = Object.keys(it.reactions).map(k => k + (it.reactions[k] > 1 ? " " + it.reactions[k] : "")).join("   ");
        return { eid: it.id, sender: it.sender, name: tl.client.nameOf(r, it.sender),
                 mine: it.sender === tl.client.userId, ts: it.ts, kind: it.kind, body: it.body,
                 thumb: tl.client.media(it.url, 480), full: tl.client.media(it.url, 0),
                 w: it.w, h: it.h, edited: it.edited, reply: it.reply, rx: rx };
    }
    // Looks the room up itself: in onRoomIdChanged the `room` binding may
    // still hold the previous room.
    function load() {
        msgs.clear();
        const r = tl.client.rooms[tl.roomId];
        if (!r) return;
        for (let i = r.items.length - 1; i >= 0; i--) msgs.append(tl.row(r.items[i], r));
        list.positionViewAtBeginning();
        if (r.items.length < 20) tl.client.back(tl.roomId);
    }
    onRoomIdChanged: { tl.load(); composer.forceActiveFocus(); }

    Connections {
        target: tl.client
        function onAppended(rid, items) {
            if (rid !== tl.roomId) return;
            for (const it of items) msgs.insert(0, tl.row(it));
            if (tl.Window.window && tl.Window.window.active) tl.client.markRead(rid);
        }
        function onOlder(rid, items) {
            if (rid === tl.roomId) for (const it of items) msgs.append(tl.row(it));
        }
        function onChanged(rid, it) {
            if (rid !== tl.roomId) return;
            for (let i = 0; i < msgs.count; i++)
                if (msgs.get(i).eid === it.id) { msgs.set(i, tl.row(it)); break; }
        }
        function onReset(rid) { if (rid === tl.roomId) tl.load(); }
    }

    // ---- attachments ------------------------------------------------------
    // One upload at a time through hypr/bin/qs-chat-upload, each job pinned to
    // the chat it was dropped on, so switching chats mid-upload sends nothing
    // to the wrong person.
    property var queue: []
    property var job: null
    property string upError: ""
    function attach(paths, temp) {
        for (const p of paths) tl.queue.push({ path: p, room: tl.roomId, temp: !!temp });
        tl.upError = "";
        if (!tl.job) tl.next();
    }
    function next() {
        tl.job = tl.queue.shift() || null;
        if (!tl.job) return;
        up.command = [Quickshell.env("HOME") + "/.config/hypr/bin/qs-chat-upload", tl.job.path];
        up.running = true;
    }
    Process {
        id: up
        stdout: StdioCollector { id: upOut }
        onExited: {
            let msg = null;
            try { msg = JSON.parse(upOut.text); } catch (e) {}
            const j = tl.job;
            if (msg && msg.url) tl.client.sendContent(j.room, msg, ok => { if (!ok) tl.upError = "NOT SENT: " + msg.body; });
            else tl.upError = (msg && msg.error ? msg.error : "UPLOAD FAILED") + ": " + j.path.split("/").pop();
            if (j.temp) Quickshell.execDetached(["rm", "-f", j.path]);
            tl.next();
        }
    }
    function pathOf(u) { return decodeURIComponent(u.toString().replace(/^file:\/\//, "")); }

    Shortcut { sequence: "Ctrl+O"; enabled: tl.visible && tl.roomId !== ""; onActivated: picker.open() }
    FileDialog {
        id: picker
        title: "Send files"
        fileMode: FileDialog.OpenFiles
        onAccepted: { const l = []; for (let i = 0; i < selectedFiles.length; i++) l.push(tl.pathOf(selectedFiles[i])); tl.attach(l); }
    }

    // Ctrl+V with an image on the clipboard (a screenshot) sends the image;
    // anything else pastes as usual. The image goes through a file in the
    // runtime dir, removed once uploaded.
    Process {
        id: clip
        command: ["sh", "-c", 'for t in image/png image/jpeg image/webp image/gif; do '
                            + 'if wl-paste -l 2>/dev/null | grep -qx "$t"; then '
                            + 'f="${XDG_RUNTIME_DIR:-/tmp}/qs-chat-paste-$(date +%s%N).${t#image/}"; '
                            + 'wl-paste -t "$t" > "$f" && echo "$f"; exit 0; fi; done']
        stdout: StdioCollector { id: clipOut }
        onExited: { const f = clipOut.text.trim(); if (f) tl.attach([f], true); else composer.paste(); }
    }

    // ---- header ---------------------------------------------------------
    Row {
        id: head
        spacing: Theme.pad
        GlitchText {
            anchors.verticalCenter: parent.verticalCenter
            text: tl.room ? tl.client.title(tl.room).toUpperCase() : ""
            color: Theme.text
            fontFamily: Theme.fontDisplay
            pixelSize: Theme.szLead
            letterSpacing: Theme.trkWide
            weight: Font.DemiBold
        }
        Tag {
            anchors.verticalCenter: parent.verticalCenter
            label: tl.room ? win.network(tl.room.network).label + (tl.room.dm ? "  ·  DIRECT" : "  ·  GROUP") : ""
            jp: tl.room ? (win.network(tl.room.network).jp || "") : ""
        }
    }
    Rectangle {
        id: rule
        anchors { top: head.bottom; topMargin: Theme.pad; left: parent.left; right: parent.right }
        height: 1
        opacity: Theme.modern ? 0 : 1   // Modern Cyber: space, not a rule (it still anchors the list)
        color: Theme.edge
    }

    // ---- messages ---------------------------------------------------------
    ListView {
        id: list
        anchors { top: rule.bottom; topMargin: Theme.pad; left: parent.left; right: parent.right
                  bottom: composerBox.top; bottomMargin: Theme.pad + (upStatus.visible ? upStatus.height + 4 : 0) }
        clip: true
        verticalLayoutDirection: ListView.BottomToTop
        boundsBehavior: Flickable.StopAtBounds
        spacing: 2
        model: msgs
        // The top of the view is the oldest held message: page back from there.
        onAtYBeginningChanged: if (atYBeginning && count > 0) tl.client.back(tl.roomId)
        delegate: Message {
            width: list.width
            // The message drawn above this one (older), for grouping.
            readonly property var above: index + 1 < msgs.count ? msgs.get(index + 1) : null
            head: !above || above.sender !== model.sender || model.ts - above.ts > 5 * 60000
        }
    }

    DropArea {
        id: drop
        anchors.fill: list
        onDropped: d => { if (d.hasUrls) { const l = []; for (const u of d.urls) l.push(tl.pathOf(u)); tl.attach(l); } }
        Rectangle {
            anchors.fill: parent
            visible: drop.containsDrag
            color: Theme.accentWash
            Corners { anchors.fill: parent; anchors.margins: Theme.pad; arm: 22 }
            Tag { anchors.centerIn: parent; label: "DROP TO SEND"; jp: "送信"; size: Theme.szValue }
        }
    }

    // What is uploading, or what failed.
    Text {
        id: upStatus
        anchors { left: parent.left; bottom: composerBox.top; bottomMargin: 4 }
        visible: text !== ""
        text: tl.upError !== "" ? tl.upError
            : tl.job ? "UPLOADING  " + tl.job.path.split("/").pop() + (tl.queue.length ? "  ·  " + tl.queue.length + " MORE" : "") : ""
        color: tl.upError !== "" ? Theme.alert : Theme.dim
        font.family: Theme.fontMono
        font.pixelSize: Theme.szMicro
    }

    // ---- composer -----------------------------------------------------------
    Btn {
        id: attachBtn
        anchors { left: parent.left; bottom: parent.bottom }
        height: 40
        text: "ATTACH"
        jp: "添付"
        onClicked: picker.open()
    }
    Rectangle {
        id: composerBox
        anchors { left: attachBtn.right; leftMargin: Theme.gap; right: parent.right; bottom: parent.bottom }
        height: Math.min(140, Math.max(40, composer.contentHeight + 2 * Theme.pad))
        // Modern Cyber: you type here, so a sunken well, its edge lit with focus.
        radius: Theme.ctlRadius
        color: Theme.modern ? Theme.sunken : Theme.socket
        border.width: Theme.modern ? (composer.activeFocus ? 1 : 0) : 1
        border.color: composer.activeFocus ? Theme.accentEdge : Theme.edge
        Glow { edge: true; radius: composerBox.radius; on: composer.activeFocus; spread: 12 }

        Flickable {
            anchors.fill: parent
            anchors.margins: Theme.pad
            contentHeight: composer.contentHeight
            clip: true
            TextEdit {
                id: composer
                width: parent.width
                wrapMode: TextEdit.Wrap
                textFormat: TextEdit.PlainText
                color: Theme.text
                selectionColor: Theme.accentDim
                font.family: Theme.fontDisplay
                font.pixelSize: Theme.szBody + 1
                Keys.onPressed: e => {
                    if (e.matches(StandardKey.Paste)) { clip.running = true; e.accepted = true; }
                }
                Keys.onReturnPressed: e => {
                    if (e.modifiers & Qt.ShiftModifier) { e.accepted = false; return; }
                    const t = composer.text.trim();
                    if (t !== "" && tl.roomId) {
                        tl.client.send(tl.roomId, t, ok => { if (!ok) sendError.visible = true; });
                        composer.text = "";
                        sendError.visible = false;
                    }
                }
            }
        }
        Text {
            anchors { left: parent.left; leftMargin: Theme.pad; verticalCenter: parent.verticalCenter }
            visible: composer.text === "" && !composer.activeFocus
            text: "MESSAGE"
            color: Theme.faint
            font.family: Theme.fontDisplay
            font.pixelSize: Theme.szMicro
            font.letterSpacing: Theme.trkLabel
            font.capitalization: Theme.labelCase
        }
        Text {
            id: sendError
            visible: false
            anchors { right: parent.right; rightMargin: Theme.pad; verticalCenter: parent.verticalCenter }
            text: "NOT SENT"
            color: Theme.alert
            font.family: Theme.fontDisplay
            font.pixelSize: Theme.szMicro
            font.letterSpacing: Theme.trkLabel
            font.capitalization: Theme.labelCase
        }
    }
}
