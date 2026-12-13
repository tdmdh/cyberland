// The Matrix client, over the plain client-server API: no SDK. The server is
// local and the bridges do not encrypt, so there is no crypto to carry, and
// XMLHttpRequest to 127.0.0.1 is all the transport this needs.
//
// Rooms are plain JS objects in `rooms`, mutated in place; `rev` ticks after
// every change so bindings that read through it re-evaluate. The open room's
// view gets its messages as signals instead -- appended, older, changed,
// reset -- so a ListView can grow without being rebuilt and losing its place.
import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: mx
    visible: false

    readonly property string dir: Quickshell.env("HOME") + "/.local/share/qs-chat"
    property string hs: ""
    property string token: ""
    property string userId: ""
    property string since: ""
    property bool   online: false
    property bool   synced: false        // first sync folded
    property string error: ""
    property bool   offline: false       // a probe for the selftest: never connects
    property var    rooms: ({})
    property int    rev: 0

    signal appended(string roomId, var items)    // newest last
    signal older(string roomId, var items)       // newest first
    signal changed(string roomId, var item)
    signal reset(string roomId)
    // New messages worth a notification: the server's unread count rose, so
    // its push rules agreed -- a chat muted on the phone is muted here too.
    signal alert(string roomId, var items, int unread)

    // ---- transport ------------------------------------------------------
    function api(method, path, body, cb) {
        const x = new XMLHttpRequest();
        x.onreadystatechange = () => {
            if (x.readyState !== XMLHttpRequest.DONE) return;
            let j = null;
            try { j = JSON.parse(x.responseText); } catch (e) {}
            // A token the server no longer knows: log in afresh, once.
            if (x.status === 401 && path.indexOf("/login") < 0 && mx.token !== "") {
                mx.token = "";
                mx.login();
                return;
            }
            if (cb) cb(x.status, j);
        };
        x.open(method, mx.hs + path);
        x.setRequestHeader("Content-Type", "application/json");
        if (mx.token) x.setRequestHeader("Authorization", "Bearer " + mx.token);
        x.send(body === undefined ? null : JSON.stringify(body));
        return x;
    }
    function q(s) { return encodeURIComponent(s); }

    // A thumbnail (or the file itself) as a URL an Image can load: the server
    // allows unauthenticated media because it listens on loopback only.
    function media(mxc, size) {
        if (!mxc || mxc.indexOf("mxc://") !== 0) return "";
        const p = mxc.slice(6);
        return size ? mx.hs + "/_matrix/media/v3/thumbnail/" + p + "?width=" + size + "&height=" + size + "&method=scale"
                    : mx.hs + "/_matrix/media/v3/download/" + p;
    }

    // ---- login ----------------------------------------------------------
    // account.json is written at setup (the password); client.json is this
    // app's own device and token, kept so a restart is not a new device.
    property var  account: null
    property bool clientRead: false
    FileView {
        path: mx.dir + "/account.json"
        onLoaded: { try { mx.account = JSON.parse(text()); } catch (e) {} mx.start(); }
        onLoadFailed: mx.error = "NO ACCOUNT — ~/.local/share/qs-chat/account.json"
    }
    FileView {
        id: clientFile
        path: mx.dir + "/client.json"
        onLoaded: {
            if (mx.offline) return;          // the selftest's probe keeps its own identity
            try { const c = JSON.parse(text()); mx.token = c.access_token; mx.userId = c.user_id; } catch (e) {}
            mx.clientRead = true; mx.start();
        }
        onLoadFailed: { mx.clientRead = true; mx.start(); }
    }
    function start() {
        if (mx.offline || !mx.account || !mx.clientRead || mx.hs) return;
        mx.hs = mx.account.homeserver;
        if (mx.token) mx.sync(); else mx.login();
    }
    function login() {
        mx.api("POST", "/_matrix/client/v3/login", {
            type: "m.login.password",
            identifier: { type: "m.id.user", user: mx.account.user_id },
            password: mx.account.password,
            initial_device_display_name: "qs-chat"
        }, (st, j) => {
            if (st !== 200 || !j) { mx.error = "LOGIN FAILED (" + st + ")"; retry.start(); return; }
            mx.token = j.access_token;
            mx.userId = j.user_id;
            clientFile.setText(JSON.stringify({ access_token: j.access_token, device_id: j.device_id, user_id: j.user_id }) + "\n");
            mx.sync();
        });
    }

    // ---- sync -------------------------------------------------------------
    readonly property string filter: JSON.stringify({
        presence: { not_types: ["*"] },
        room: { timeline: { limit: 40 }, state: { lazy_load_members: true } }
    })
    property var pending: null
    function sync() {
        watchdog.restart();
        const path = "/_matrix/client/v3/sync?filter=" + mx.q(mx.filter)
                   + (mx.since ? "&timeout=30000&since=" + mx.q(mx.since) : "&timeout=0");
        mx.pending = mx.api("GET", path, undefined, (st, j) => {
            mx.pending = null;
            watchdog.stop();
            if (st === 200 && j && j.next_batch) {
                mx.fold(j);
                mx.since = j.next_batch;
                mx.online = true;
                mx.synced = true;
                mx.error = "";
                mx.sync();
            } else {
                mx.online = false;
                mx.error = st ? "SYNC FAILED (" + st + ")" : "SERVER UNREACHABLE";
                retry.start();
            }
        });
    }
    Timer { id: retry; interval: 3000; onTriggered: mx.token ? mx.sync() : mx.login() }
    // A long poll that never returns (a server restart mid-request): give up
    // on it well after the server's own 30 s and start another.
    Timer { id: watchdog; interval: 45000; onTriggered: { if (mx.pending) mx.pending.abort(); mx.sync(); } }

    // ---- folding ----------------------------------------------------------
    function room(id) {
        let r = mx.rooms[id];
        if (!r) {
            r = { id: id, name: "", avatar: "", network: "", dm: false, space: false, members: {},
                  items: [], index: {}, pendingRel: {}, prevBatch: null, unread: 0, last: null, end: false };
            mx.rooms[id] = r;
        }
        return r;
    }

    function applyState(r, e) {
        const c = e.content || {};
        switch (e.type) {
        case "m.room.name":   r.name = c.name || ""; break;
        case "m.room.avatar": r.avatar = c.url || ""; break;
        case "m.room.create": r.space = c.type === "m.space"; break;
        case "m.bridge":
            r.network = (c.protocol && c.protocol.id) || "";
            r.dm = c["com.beeper.room_type"] === "dm";
            break;
        case "m.room.member":
            if (c.membership === "join" || c.membership === "invite")
                r.members[e.state_key] = { name: c.displayname || e.state_key, avatar: c.avatar_url || "" };
            else delete r.members[e.state_key];
            break;
        }
    }

    function nameOf(r, uid) {
        if (uid === mx.userId) return "You";
        const m = r.members[uid];
        return m ? m.name : uid.replace(/^@/, "").replace(/:.*$/, "");
    }

    // What a message becomes on screen. Bodies stay plain text: formatted
    // HTML from a bridge is not trusted into a rich Text.
    function itemOf(e) {
        const c = e.content || {};
        const mt = c.msgtype || (e.type === "m.sticker" ? "m.image" : "");
        const kinds = { "m.text": "text", "m.notice": "notice", "m.emote": "emote", "m.image": "image",
                        "m.file": "file", "m.video": "video", "m.audio": "audio" };
        const it = { id: e.event_id, sender: e.sender, ts: e.origin_server_ts, kind: kinds[mt] || "text",
                     body: c.body || "", url: c.url || "", w: 0, h: 0, edited: false, reply: "", reactions: {} };
        if (c.info) { it.w = c.info.w || 0; it.h = c.info.h || 0; }
        const rel = c["m.relates_to"] || {};
        if (rel["m.in_reply_to"]) {
            it.replyTo = rel["m.in_reply_to"].event_id;
            // Older bridges prefix the quoted message; the reply line shows it.
            it.body = it.body.replace(/^(> .*\n)+\n?/, "");
        }
        if (e.unsigned && e.unsigned.redacted_because) { it.kind = "deleted"; it.body = ""; }
        return it;
    }

    // Edits, reactions and redactions change an item instead of adding one.
    // Their target may not be loaded yet (paging back finds the edit before
    // the message), so they wait in pendingRel until it is.
    function relate(r, e) {
        const c = e.content || {};
        const rel = c["m.relates_to"] || {};
        let target = "", fn = null;
        if (e.type === "m.room.message" && rel.rel_type === "m.replace") {
            target = rel.event_id;
            // An edit may swap the media too: WhatsApp's login QR refreshes this way.
            fn = it => { const n = c["m.new_content"] || c; it.body = n.body || ""; it.edited = true; if (n.url) it.url = n.url; };
        } else if (e.type === "m.reaction" && rel.rel_type === "m.annotation") {
            target = rel.event_id;
            r.index["rx:" + e.event_id] = { target: target, key: rel.key };
            fn = it => { it.reactions[rel.key] = (it.reactions[rel.key] || 0) + 1; };
        } else if (e.type === "m.room.redaction") {
            const id = c.redacts || e.redacts;
            const rx = r.index["rx:" + id];
            if (rx) {
                target = rx.target;
                fn = it => { if (--it.reactions[rx.key] <= 0) delete it.reactions[rx.key]; };
            } else {
                target = id;
                fn = it => { it.kind = "deleted"; it.body = ""; it.url = ""; };
            }
        } else {
            return false;
        }
        const it = r.index[target];
        if (it && it.sender !== undefined) { fn(it); mx.changed(r.id, it); }
        else (r.pendingRel[target] = r.pendingRel[target] || []).push(fn);
        return true;
    }

    // One timeline event in: a new item, or null when it only changed one.
    function add(r, e) {
        if (mx.relate(r, e)) return null;
        if (e.type !== "m.room.message" && e.type !== "m.sticker") return null;
        if (r.index[e.event_id]) return null;          // already have it
        const it = mx.itemOf(e);
        r.index[it.id] = it;
        for (const fn of r.pendingRel[it.id] || []) fn(it);
        delete r.pendingRel[it.id];
        if (it.replyTo) {
            const t = r.index[it.replyTo];
            it.reply = t && t.sender !== undefined ? mx.nameOf(r, t.sender) + ": " + t.body : "↩ an earlier message";
        }
        return it;
    }

    function fold(j) {
        const join = (j.rooms && j.rooms.join) || {};
        for (const id in join) {
            const jr = join[id], r = mx.room(id);
            for (const e of (jr.state && jr.state.events) || []) mx.applyState(r, e);
            const tl = jr.timeline || { events: [] };
            // A gap: what is held no longer joins up with what just arrived.
            if (tl.limited && r.items.length) { r.items = []; r.index = {}; r.pendingRel = {}; r.end = false; mx.reset(id); }
            if (r.items.length === 0) r.prevBatch = tl.prev_batch || null;
            const added = [];
            for (const e of tl.events || []) {
                if (e.state_key !== undefined) mx.applyState(r, e);
                const it = mx.add(r, e);
                if (it) { r.items.push(it); added.push(it); }
            }
            if (added.length) { r.last = added[added.length - 1]; mx.appended(id, added); }
            const before = r.unread;
            if (jr.unread_notifications) r.unread = jr.unread_notifications.notification_count || 0;
            // Not on the first sync: that is history, not news.
            const news = added.filter(it => it.sender !== mx.userId && it.kind !== "notice");
            if (mx.synced && r.network && !r.space && r.unread > before && news.length)
                mx.alert(id, news, r.unread);
        }
        for (const id in (j.rooms && j.rooms.leave) || {}) delete mx.rooms[id];
        mx.rev++;
    }

    // ---- paging back ------------------------------------------------------
    property var paging: ({})
    function back(roomId) {
        const r = mx.rooms[roomId];
        if (!r || r.end || !r.prevBatch || mx.paging[roomId]) return;
        mx.paging[roomId] = true;
        mx.api("GET", "/_matrix/client/v3/rooms/" + mx.q(roomId) + "/messages?dir=b&limit=40&from=" + mx.q(r.prevBatch)
                    + "&filter=" + mx.q(JSON.stringify({ lazy_load_members: true })), undefined, (st, j) => {
            delete mx.paging[roomId];
            if (st !== 200 || !j) return;
            for (const e of j.state || []) mx.applyState(r, e);
            // Oldest first, so an edit or reaction meets its message first.
            const chunk = (j.chunk || []).slice().reverse(), got = [];
            for (const e of chunk) { const it = mx.add(r, e); if (it) got.push(it); }
            r.items = got.concat(r.items);
            r.prevBatch = j.end || null;
            r.end = !j.end || (j.chunk || []).length === 0;
            if (got.length) mx.older(roomId, got.reverse());
            mx.rev++;
        });
    }

    // ---- what the views read ----------------------------------------------
    function title(r) {
        if (r.name) return r.name;
        for (const uid in r.members) if (uid !== mx.userId && !/bot:/.test(uid)) return r.members[uid].name;
        return r.id;
    }
    function preview(r) {
        const it = r.last;
        if (!it) return "";
        const who = it.sender === mx.userId ? "You: " : (r.dm ? "" : mx.nameOf(r, it.sender) + ": ");
        const what = { image: "[photo]", video: "[video]", audio: "[voice]", file: "[file]", deleted: "[deleted]" }[it.kind];
        return who + (what || it.body.split("\n")[0]);
    }
    // Chats: bridged rooms, not the spaces bridges group them in.
    function chats(network) {
        mx.rev;
        return Object.keys(mx.rooms).map(k => mx.rooms[k])
            .filter(r => r.network && !r.space && (network === "" || r.network === network))
            .sort((a, b) => (b.last ? b.last.ts : 0) - (a.last ? a.last.ts : 0));
    }
    // A bridge bot's management room: the one unbridged room it is in.
    function botRoom(bot) {
        mx.rev;
        for (const k in mx.rooms) { const r = mx.rooms[k]; if (!r.network && !r.space && r.members[bot]) return k; }
        return "";
    }
    function openBotRoom(bot, cb) {
        mx.api("POST", "/_matrix/client/v3/createRoom", { is_direct: true, invite: [bot], preset: "trusted_private_chat" },
               (st, j) => cb(st === 200 && j ? j.room_id : ""));
    }

    // ---- writing ------------------------------------------------------------
    function send(roomId, text, cb) {
        mx.api("PUT", "/_matrix/client/v3/rooms/" + mx.q(roomId) + "/send/m.room.message/qs" + Date.now() + Math.random().toString(36).slice(2),
               { msgtype: "m.text", body: text }, (st, j) => { if (cb) cb(st === 200); });
    }
    // An uploaded file (qs-chat-upload's output) as its message.
    function sendContent(roomId, content, cb) {
        mx.api("PUT", "/_matrix/client/v3/rooms/" + mx.q(roomId) + "/send/m.room.message/qs" + Date.now() + Math.random().toString(36).slice(2),
               content, (st, j) => { if (cb) cb(st === 200); });
    }
    // Read up to the newest item. The bridge passes it on: the other side
    // sees the message read (WhatsApp's blue ticks).
    function markRead(roomId) {
        const r = mx.rooms[roomId];
        if (!r || !r.last || r.readUpTo === r.last.id || mx.offline) return;
        r.readUpTo = r.last.id;
        mx.api("POST", "/_matrix/client/v3/rooms/" + mx.q(roomId) + "/read_markers",
               { "m.fully_read": r.last.id, "m.read": r.last.id });
    }
}
