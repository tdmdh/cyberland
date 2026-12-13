// qs-music: Apple Music, drawn by this desktop.
//
// Apple's web player (music.apple.com) runs in a WebEngineView that stays out
// of sight once you are signed in: it is the player, the Widevine session and
// the API token, nothing more. bridge.js, injected into that page, turns its
// MusicKit instance into a remote; everything on screen is our QML.
//
// Signing in is the one time Apple's page shows: its own sheet, in the body
// of this window. The session lives in ~/.local/share/qs-music.
//
// Three things the page needs, learned in a throwaway spike:
//   - Chrome's Widevine CDM (apphost/main.cpp passes its path)
//   - a Chrome user agent, or Apple serves an unsupported-browser page
//   - no passkeys in Apple's sign-in frames: QtWebEngine claims passkey
//     autofill but cannot serve it, and the sheet hangs after the email
import QtQuick
import QtQuick.Window
import QtWebEngine
import Quickshell
import Quickshell.Io
import "./common"

Window {
    id: win
    width: 1300
    height: 860
    visible: true
    title: win.item ? win.item.title + " — " + win.item.artist : "Music"
    color: "transparent"

    // ---- player state, pushed by bridge.js ----------------------------------
    property bool   ready: false
    property bool   auth: false
    property string storefront: ""
    property bool   playing: false
    property int    playbackState: 0
    property var    item: null          // {id, cid, title, artist, album, art, duration, explicit}
    property real   t: 0
    property real   d: 0
    property real   volume: 1
    property int    shuffle: 0
    property int    repeat: 0
    property bool   autoplay: false
    property var    queueItems: []
    property int    queuePos: -1
    readonly property bool loading: win.playbackState === 1 || win.playbackState === 8

    // ---- the playing track's standing: rating, library, Apple's lyrics -------
    property string trackCid: ""
    property int    rating: 0           // 1 loved, -1 disliked
    property bool   inLib: false
    property var    appleLyrics: []
    readonly property string cid: win.item ? win.item.cid : ""
    onCidChanged: {
        win.trackCid = win.cid;
        win.rating = 0;
        win.inLib = false;
        win.appleLyrics = [];
        if (win.cid === "") return;
        const want = win.cid;
        win.call("track", [want], d => { if (d && want === win.trackCid) { win.rating = d.rating; win.inLib = d.inLib; } });
        win.call("lyrics", [want], d => { if (d && want === win.trackCid) win.appleLyrics = d; });
    }
    // Apple's own synced lyrics first, trackmeta's (lrclib) when Apple has none.
    readonly property var lyrics: win.appleLyrics.length ? win.appleLyrics : meta.lyrics
    readonly property bool hasLyrics: win.lyrics.length > 0
    readonly property int lyricIndex: {
        const l = win.lyrics;
        let idx = -1;
        for (let i = 0; i < l.length && l[i][0] <= win.t + 0.15; i++) idx = i;
        return idx;
    }
    function line(i) {
        const s = i >= 0 && i < win.lyrics.length ? win.lyrics[i][1] : "";
        return s === "♪" ? "" : s;
    }
    property bool showLyrics: false     // the Now lens shows lyrics instead of up next

    // Cover tint and synced lyrics, as the island and the deck have them.
    TrackMeta {
        id: meta
        title: win.item ? win.item.title : ""
        artist: win.item ? win.item.artist : ""
        artUrl: win.item ? win.item.art.replace("1000x1000", "600x600") : ""
        album: win.item ? win.item.album : ""
        length: win.d
        position: win.t
    }
    readonly property alias meta: meta
    property color tint: meta.tint !== "" ? meta.tint : Theme.accent
    property color coverBg: (meta.bg && meta.bg !== "") ? meta.bg : Qt.darker(win.tint, 3.5)
    Behavior on tint { ColorAnimation { duration: Theme.easeMs * 2 } }
    Behavior on coverBg { ColorAnimation { duration: Theme.easeMs * 2 } }

    // ---- cava ----------------------------------------------------------------
    // One spectrum for both views that draw it, and only while one is showing
    // and something plays.
    readonly property int bands: 36
    property var levels: []
    Process {
        running: win.playing && win.visible && !win.full && win.lens === "NowPlaying.qml"
        command: ["cava", "-p", Quickshell.shellDir + "/cava.conf"]
        stdout: SplitParser {
            onRead: line => {
                const parts = line.split(";");
                if (parts.length < win.bands) return;
                const b = [];
                for (let i = 0; i < win.bands; i++) b.push(Math.max(0, Math.min(100, parseInt(parts[i]) || 0)));
                win.levels = b;
            }
        }
        onRunningChanged: if (!running) win.levels = []
    }

    // ---- full mode -----------------------------------------------------------
    // The record, the lyrics and the spectrum over the whole window, and the
    // window asks to go fullscreen -- the way a video player does, on the
    // user's word only. If the compositor says no, it still fills the tile.
    property bool full: false
    function setFull(on) {
        if (on && !win.item) { win.note = "NOTHING PLAYING"; return; }
        win.full = on;
        win.visibility = on ? Window.FullScreen : Window.Windowed;
        if (!on) keys.forceActiveFocus();
    }

    // ---- navigation -------------------------------------------------------
    // On the Signal Field direction (see depot/Main.qml): the field is a wall
    // of covers -- your library, or a search's results (CoverWall) -- and the
    // lens is Now Playing, an album/playlist/artist, or a search's songs. The
    // bottom edge is the track's scrub line; orders go through the conduit.
    property string wall: "library"    // home | browse | radio | library | search
    property bool   songsLens: false    // the lens holds the search's songs
    property var detail: null           // {type, id} of an album, playlist or artist
    property var history: []            // details behind the current one
    property string searchText: ""      // the last query and its results
    property var    searchRes: null
    property bool   searching: false
    property string note: ""
    property string hover: ""           // the wall tile under the pointer, for the ruler

    readonly property string lens: win.detail ? "DetailPage.qml" : win.songsLens ? "SongsLens.qml" : "NowPlaying.qml"

    function open(type, id) {
        if (win.detail) win.history = win.history.concat([win.detail]);
        win.detail = { type: type, id: id };
    }
    function back() {
        if (win.history.length > 0) {
            win.detail = win.history[win.history.length - 1];
            win.history = win.history.slice(0, -1);
        } else {
            win.detail = null;
        }
    }
    function showNow() { win.detail = null; win.history = []; win.songsLens = false; }

    // The library, for the wall. Read once the player is up.
    property var    lib: null
    property string libError: ""
    function loadLib() { win.call("library", [], (d, err) => { win.lib = d; win.libError = err || ""; }); }
    onReadyChanged: if (win.ready && !win.lib) win.loadLib()

    // Home (Listen Now), browse (charts) and radio: Apple's shelves, read
    // the first time their wall is shown. {wall: [{label, items}]}
    property var shelves: ({})
    property var shelfErrors: ({})
    function showWall(w) {
        win.wall = w;
        win.songsLens = false;
        if (w === "library" || w === "search" || win.shelves[w]) return;
        win.call(w, [], (d, err) => {
            win.shelves = Object.assign({}, win.shelves, { [w]: d || [] });
            win.shelfErrors = Object.assign({}, win.shelfErrors, { [w]: err || "" });
        });
    }
    function refreshWall() {
        if (win.wall === "library") return win.loadLib();
        if (win.wall === "search") return win.search(win.searchText);
        win.shelves = Object.assign({}, win.shelves, { [win.wall]: undefined });
        win.showWall(win.wall);
    }

    // ---- what you can do to a song, an album, a playlist ---------------------
    // `r` is a bridge row, or the playing item ({cid, title, ...}).
    function say(s) { win.note = s.toUpperCase(); }
    function rate(r, value) {
        if (!r || !r.cid) return win.say("this one is not in apple's catalog");
        const kind = r.kind && r.kind !== "songs" ? r.kind : "songs";
        win.call("rate", [kind, r.cid, value], (d, err) => {
            if (err) return win.say("could not rate: " + err);
            if (r.cid === win.trackCid) win.rating = value;
            win.say(value === 1 ? "loved  " + r.title : value === -1 ? "disliked  " + r.title : "cleared rating  " + r.title);
        });
    }
    function addToLibrary(r) {
        if (!r || !r.cid) return win.say("this one is not in apple's catalog");
        win.call("addToLibrary", [r.kind || "songs", r.cid], (d, err) => {
            if (err) return win.say("could not add: " + err);
            if (r.cid === win.trackCid) win.inLib = true;
            win.say("added to library  " + r.title);
            win.lib = null; win.loadLib();
        });
    }
    function addToPlaylist(r, pl) {
        if (!r || !r.cid) return win.say("this one is not in apple's catalog");
        win.call("addToPlaylist", [pl.id, r.cid], (d, err) => win.say(err ? "could not add: " + err : "added to " + pl.title + "  " + r.title));
    }
    // `playlist <name>`: into the library playlist of that name, made if there is none.
    property var pendingSong: null      // the song a "new playlist…" from a menu is for
    function toPlaylist(name) {
        const r = win.pendingSong || win.item;
        win.pendingSong = null;
        if (name === "") return win.say("playlist <name>");
        const n = name.toLowerCase();
        const pl = (win.lib ? win.lib.playlists : []).find(p => p.editable && p.title.toLowerCase() === n);
        if (pl) return win.addToPlaylist(r, pl);
        win.call("newPlaylist", [name, r ? r.cid : ""], (d, err) => {
            if (err) return win.say("could not make the playlist: " + err);
            win.say("new playlist " + name + (r ? "  with  " + r.title : ""));
            win.lib = null; win.loadLib();
        });
    }
    function station(kind, cid) {
        if (!cid) return win.say("no station for this one");
        win.call("station", [kind, cid], (d, err) => { if (err) win.say("could not start the station: " + err); });
    }
    function queueRow(r, later) {
        win.call(later ? "playLater" : "playNext", [r.type, r.id], (d, err) => win.say(err ? "could not queue: " + err : (later ? "later  " : "next  ") + r.title));
    }

    // Right-click on a row or tile: ActionMenu, at the pointer. `qi` is the
    // absolute queue index for an up-next row, -1 elsewhere.
    function menuFor(r, x, y, qi) { menu.openFor(r, x, y, qi === undefined ? -1 : qi); }
    function pickPlaylist(r, x, y) { menu.openFor(r, x, y, -1); menu.picking = true; }
    // The playing item as a row, for the same actions.
    readonly property var nowRow: win.item ? { id: win.item.id, cid: win.item.cid, title: win.item.title,
                                               sub: win.item.artist, kind: "songs", type: "songs" } : null

    function search(q) {
        q = q.trim();
        if (q === "" || !win.ready) return;
        win.searchText = q;
        win.searchRes = null;
        win.searching = true;
        win.wall = "search";
        win.detail = null;
        win.history = [];
        win.songsLens = true;
        win.call("search", [q], (d, err) => {
            if (q !== win.searchText) return;    // a newer search went out
            win.searching = false;
            win.searchRes = d;
            if (err) win.note = "SEARCH FAILED: " + err.toUpperCase();
        });
    }

    // ---- the conduit's language --------------------------------------------
    //   play | pause | next | prev | shuffle | repeat | autoplay | vol 0–100
    //   love | dislike | add | playlist <name> | station | lyrics | clear
    //   home | browse | radio | library | now | back | full | refresh
    //   ?term (or any other text: a search) | signout (twice)
    property bool signOutArmed: false
    function exec(line) {
        const s = line.trim(), w = s.toLowerCase().split(/\s+/), v = w[0];
        win.note = "";
        if (s === "") return;
        if (s[0] === "?") return win.search(s.slice(1));
        if (v !== "signout") win.signOutArmed = false;
        switch (v) {
        case "play": case "pause": case "toggle": return win.call("toggle");
        case "next": case "skip": return win.call("next");
        case "prev": case "previous": return win.call("previous");
        case "shuffle": return win.call("shuffle");
        case "repeat": return win.call("repeat");
        case "autoplay": return win.call("autoplay");
        case "now": return win.showNow();
        case "full": return win.setFull(!win.full);
        case "home": case "browse": case "radio": case "library": return win.showWall(v);
        case "refresh": return win.refreshWall();
        case "love": return win.rate(win.item, win.rating === 1 ? 0 : 1);
        case "dislike": return win.rate(win.item, win.rating === -1 ? 0 : -1);
        case "add": return win.addToLibrary(win.item);
        case "playlist": return win.toPlaylist(s.slice(8).trim());
        case "station": return win.station("songs", win.cid);
        case "lyrics": win.showNow(); win.showLyrics = !win.showLyrics; return;
        case "clear": return win.call("clearNext");
        case "back": return win.back();
        case "search": return win.search(s.slice(6));
        case "vol": case "volume": {
            const n = Number(w[1]);
            if (!(n >= 0 && n <= 100)) { win.note = "VOL GOES 0–100"; return; }
            return win.call("volume", [n / 100]);
        }
        case "signout":
            if (!win.signOutArmed) { win.signOutArmed = true; win.note = "SIGN OUT OF APPLE MUSIC? SIGNOUT AGAIN"; return; }
            win.signOutArmed = false;
            return win.call("signOut");
        }
        win.search(s);
    }

    // A tile or row was chosen: containers open, playable things play.
    function choose(r, list, index) {
        const kind = r.kind;
        if (kind === "albums" || kind === "playlists" || kind === "artists") win.open(r.type, r.id);
        else if (kind === "stations") win.call("play", [r.type, r.id, 0]);
        else if (kind === "songs") {
            const songs = (list || [r]).filter(x => x.kind === "songs");
            win.call("playSongs", [songs.map(x => x.id), Math.max(0, songs.indexOf(r))]);
        }
    }

    // ---- the bridge -----------------------------------------------------
    property int seq: 0
    property var pending: ({})

    function call(method, args, cb) {
        const id = ++win.seq;
        if (cb) win.pending[id] = cb;
        web.runJavaScript("window.__qsm && window.__qsm.call(" + id + ", " + JSON.stringify(method)
                          + ", " + JSON.stringify(args || []) + ")");
    }

    function receive(msg) {
        let m;
        try { m = JSON.parse(msg); } catch (e) { return; }
        if (m.id !== undefined) {
            const cb = win.pending[m.id];
            delete win.pending[m.id];
            if (cb) cb(m.ok ? m.data : null, m.ok ? "" : m.error);
            if (!m.ok) console.warn("qs-music:", m.error);
        } else if (m.ev === "state") {
            win.auth = m.auth;
            win.storefront = m.storefront || "";
            win.playing = m.playing;
            win.playbackState = m.playbackState;
            win.volume = m.volume;
            win.shuffle = m.shuffle;
            win.repeat = m.repeat;
            win.autoplay = m.autoplay;
            win.item = m.item;
            win.t = m.t;
            win.d = m.d;
        } else if (m.ev === "time") {
            win.t = m.t;
            win.d = m.d;
        } else if (m.ev === "queue") {
            win.queueItems = m.items;
            win.queuePos = m.pos;
        } else if (m.ev === "ready") {
            win.ready = true;
        }
    }

    // The page restarts on every navigation (the storefront fix reloads it):
    // until the bridge reports in again, nothing is ready.
    Connections {
        target: web
        function onLoadingChanged(info) {
            if (info.status === WebEngineView.LoadStartedStatus) win.ready = false;
        }
    }

    // `qs-music --selftest` (apphost/selftest.sh): walk library, a playlist,
    // a search, an artist and Now Playing -- each read from Apple for real --
    // then quit. Plays nothing. SELFTEST_STEP_MS slows it down for screenshots.
    readonly property bool selftest: Qt.application.arguments.indexOf("--selftest") >= 0
    property int  step: 0
    Timer {
        running: win.selftest && win.ready && win.auth
        interval: Number(Quickshell.env("SELFTEST_STEP_MS")) || 3000
        repeat: true
        onTriggered: {
            const s = win.step++;
            if (s === 0) win.exec("library");
            else if (s === 1) { if (win.lib && win.lib.playlists.length) win.open(win.lib.playlists[0].type, win.lib.playlists[0].id); }
            else if (s === 2) win.exec("?kendrick lamar");
            else if (s === 3) { if (win.searchRes && win.searchRes.artists.length) win.open("artists", win.searchRes.artists[0].id); }
            else if (s === 4) win.exec("now");
            else Qt.quit();
        }
    }
    // Signed out, the walk cannot run: say so and leave.
    Timer {
        running: win.selftest && !(win.ready && win.auth)
        interval: 45000
        onTriggered: { console.warn("qs-music selftest: never became ready/signed in"); Qt.exit(1); }
    }

    // ---- shortcuts ------------------------------------------------------
    // Orders from anywhere: hypr/bin/qs-do music <order>
    Remote {
        app: "music"
        ready: win.ready && win.auth
        // Transport orders work from anywhere without pulling the window up.
        onCommand: line => { win.exec(line); if (!/^(play|pause|toggle|next|skip|prev|previous|shuffle|repeat|autoplay|love|dislike|add|station|clear|vol|volume)\b/i.test(line.trim())) raise(); }
    }

    Shortcut { sequence: "Ctrl+1"; onActivated: win.showNow() }
    Shortcut { sequence: "Ctrl+2"; onActivated: { conduit.text = "?"; conduit.focusInput(); } }
    Shortcut { sequence: "Ctrl+3"; onActivated: win.exec("library") }
    Shortcut { sequence: "Ctrl+4"; onActivated: win.exec("home") }
    Shortcut { sequence: "Ctrl+5"; onActivated: win.exec("browse") }
    Shortcut { sequence: "Ctrl+6"; onActivated: win.exec("radio") }
    Shortcut { sequence: "Ctrl+L"; onActivated: win.exec("lyrics") }
    Shortcut { sequence: "Ctrl+F"; onActivated: { conduit.text = "?"; conduit.focusInput(); } }
    Shortcut { sequence: "Ctrl+Space"; onActivated: win.call("toggle") }
    Shortcut { sequence: "F11"; onActivated: win.setFull(!win.full) }
    Shortcut { sequence: "Ctrl+Right"; onActivated: win.call("next") }
    Shortcut { sequence: "Ctrl+Left"; onActivated: win.call("previous") }
    Shortcut { sequence: "Alt+Left"; enabled: win.detail !== null; onActivated: win.back() }

    // ---- Apple's page ---------------------------------------------------
    WebEngineProfilePrototype {
        id: profileProto
        storageName: "qs-music"
        persistentCookiesPolicy: WebEngineProfile.ForcePersistentCookies
    }

    // While signing in, Apple's page fills the body; otherwise it sits behind
    // everything, hidden (it keeps playing).
    readonly property bool signingIn: !win.auth

    // ---- drawing ----------------------------------------------------------
    // Modern Cyber: the slab; Hyprland rounds the window to Theme.radius (rules.lua).
    Rectangle { anchors.fill: parent; radius: Theme.radius; color: Theme.modern ? Theme.slab : Theme.card }

    // Typing anywhere is an order (or a search).
    Item {
        id: keys
        focus: !win.signingIn
        Keys.onPressed: event => {
            if (event.text.length === 1 && event.text >= " " && !(event.modifiers & Qt.ControlModifier)) {
                conduit.text += event.text;
                conduit.focusInput();
                event.accepted = true;
            }
        }
    }

    EdgeRuler {
        id: ruler
        width: parent.width
        cells: [
            ["WALL", win.wall === "search" ? "?" + win.searchText.toUpperCase() : win.wall.toUpperCase()],
            ["LENS", win.detail ? win.detail.type.replace("library-", "").replace(/s$/, "").toUpperCase()
                   : win.songsLens ? "SONGS" : "NOW"],
            ["VOL", Math.round(win.volume * 100) + "%"],
            ["STORE", win.auth ? win.storefront.toUpperCase() : "--"]
        ]
        readout: win.hover !== "" ? win.hover
               : win.item ? win.item.title + "  —  " + win.item.artist : win.signingIn ? "SIGN IN WITH YOUR APPLE ACCOUNT — THIS PAGE IS APPLE'S OWN" : ""
    }

    Item {
        id: body
        anchors { top: ruler.bottom; bottom: win.signingIn ? parent.bottom : scrub.top; left: parent.left; right: parent.right }
        readonly property bool wide: win.width >= 1100
        readonly property int lensW: Math.max(520, Math.round(body.width * 0.46))

        // While signing in, Apple's page fills the body; otherwise it sits
        // behind everything, hidden (it keeps playing).
        WebEngineView {
            id: web
            anchors.fill: parent
            visible: win.signingIn
            settings.playbackRequiresUserGesture: false
            settings.showScrollBars: false
            url: "about:blank"

            userScripts.collection: [
                {
                    name: "no-passkeys",
                    injectionPoint: WebEngineScript.DocumentCreation,
                    worldId: WebEngineScript.MainWorld,
                    runsOnSubFrames: true,
                    sourceCode: "if (location.hostname === 'idmsa.apple.com') "
                              + "Object.defineProperty(window, 'PublicKeyCredential', "
                              + "{ value: undefined, configurable: true });"
                },
                {
                    name: "qsm-bridge",
                    injectionPoint: WebEngineScript.DocumentReady,
                    worldId: WebEngineScript.MainWorld,
                    runsOnSubFrames: false,
                    sourceUrl: Qt.resolvedUrl("bridge.js")
                }
            ]

            onJavaScriptConsoleMessage: (level, message, line, source) => {
                if (message.startsWith("QSM ")) win.receive(message.slice(4));
            }
            // Links out of Apple's page (help, "forgot password") go to the browser.
            onNewWindowRequested: request => Qt.openUrlExternally(request.requestedUrl)

            // Set here, not bound: the binding runs before the prototype
            // has its instance, and setProfile(null) crashes.
            Component.onCompleted: {
                profile = profileProto.instance();
                profile.httpUserAgent = "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 "
                                      + "(KHTML, like Gecko) Chrome/155.0.0.0 Safari/537.36";
                url = "https://music.apple.com/";
            }
        }

        // Before the page has its player there is nothing to show either way.
        Column {
            anchors.centerIn: parent
            visible: !win.ready && !win.auth && web.loading
            spacing: 10
            Item {   // Pip anchors itself vertically, which a Column forbids
                anchors.horizontalCenter: parent.horizontalCenter
                width: 8; height: 8
                Pip { size: 8 }
            }
            Tag { label: "REACHING APPLE MUSIC"; jp: "接続中" }
        }

        // ---- the field: a wall of covers -----------------------------------
        CoverWall {
            id: coverWall
            visible: !win.signingIn
            x: Theme.gutter
            y: Theme.gutter
            width: body.wide ? body.width - body.lensW - 2 * Theme.gutter : body.width - 2 * Theme.gutter
            height: body.wide ? body.height - 2 * Theme.gutter : Math.round(body.height * 0.36) - Theme.gutter
        }

        // ---- the lens -------------------------------------------------------
        Item {
            visible: !win.signingIn
            x: body.wide ? body.width - body.lensW : 0
            y: body.wide ? 0 : coverWall.y + coverWall.height + Theme.gutter
            width: body.wide ? body.lensW : body.width
            height: body.height - y

            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Qt.rgba(win.tint.r, win.tint.g, win.tint.b, 0.12) }
                    GradientStop { position: 0.4; color: "transparent" }
                }
            }
            Rectangle { width: body.wide ? 1 : parent.width; height: body.wide ? parent.height : 1; color: Theme.line2 }

            Loader {
                id: pageLoader
                anchors { fill: parent; margins: Theme.gutter }
                source: win.lens
            }
        }
    }

    ScrubEdge {
        id: scrub
        visible: !win.signingIn
        anchors { left: parent.left; right: parent.right; bottom: conduit.top }
    }

    Conduit {
        id: conduit
        visible: !win.signingIn
        // Modern Cyber: a thin bar Theme.barInset inside the window.
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: Theme.modern ? Theme.barInset : 0 }
        placeholder: "PLAY · NEXT · ?SEARCH — OR JUST TYPE WHAT YOU WANT TO HEAR"
        verbs: [
            { key: win.playing ? "pause" : "play", label: "", active: win.playing },
            { key: "prev", label: "" },
            { key: "next", label: "" },
            { key: "shuffle", label: "", active: win.shuffle !== 0 },
            { key: "repeat", label: win.repeat === 1 ? "one" : win.repeat === 2 ? "all" : "", active: win.repeat !== 0 },
            { key: "autoplay", label: "∞", active: win.autoplay },
            { key: "love", label: win.rating === 1 ? "♥" : "♡", active: win.rating === 1 },
            { key: "now", label: "", active: win.lens === "NowPlaying.qml" },
            { key: "lyrics", label: "", active: win.showLyrics },
            { key: "full", label: "f11" },
            { key: "home", label: "", active: win.wall === "home" },
            { key: "browse", label: "", active: win.wall === "browse" },
            { key: "radio", label: "", active: win.wall === "radio" },
            { key: "library", label: "", active: win.wall === "library" },
            { key: "?", label: "search", active: win.wall === "search" }
        ].concat(win.detail ? [{ key: "back", label: "" }] : [])
        status: "CTRL+SPACE  PLAY    CTRL+← →  SKIP    WHEEL ON THE EDGE  VOLUME"
        tail: win.note !== "" ? win.note
            : win.searching ? "searching for " + win.searchText
            : win.item ? (win.loading ? "buffering  ·  " : win.playing ? "on air  ·  " : "on hold  ·  ") + win.item.artist + (win.item.album ? "  ·  " + win.item.album : "")
            : "nothing playing  ·  pick something from the wall"
        tailColor: win.note !== "" ? Theme.warn : Theme.dim
        onCommand: line => { win.exec(line); keys.forceActiveFocus(); }
        onVerb: key => {
            if (key === "?") { conduit.text = "?"; conduit.focusInput(); }
            else { win.exec(key); keys.forceActiveFocus(); }
        }
        onCleared: keys.forceActiveFocus()
    }

    FullPlayer {
        anchors.fill: parent
        visible: win.full
    }

    ActionMenu { id: menu; anchors.fill: parent }
}
