// qs-music bridge. Runs in music.apple.com's main frame (Main.qml injects it)
// and turns Apple's own MusicKit instance into a small remote:
//
//   QML -> page   window.__qsm.call(id, method, args)      (runJavaScript)
//   page -> QML   console.log("QSM " + JSON)                (javaScriptConsoleMessage)
//                 {id, ok, data | error}   answer to a call
//                 {ev: "state", ...}       player state, after every change
//                 {ev: "time", t, d}       position, twice a second at most
//                 {ev: "queue", items, pos}
//
// Ratings, the library, lyrics and the home/browse/radio shelves all take a
// catalog id (cid): a library track carries its own as playParams.catalogId.
//
// Apple's interface is never shown once signed in; the page is only the
// player, the DRM session and the API token.
(function () {
    if (window.__qsm || location.hostname !== "music.apple.com") return;

    const send = o => console.log("QSM " + JSON.stringify(o));
    let mk = null;
    let sf = "";

    const artUrl = (a, size) => a && a.url
        ? a.url.replace("{w}", size).replace("{h}", size).replace("{f}", "jpg") : "";

    const cidOf = (id, lib, pp) => (pp && pp.catalogId) || (lib || String(id).startsWith("i.") ? "" : id);

    // One shape for every list row the QML draws, whatever Apple sent.
    function row(r) {
        const a = r.attributes || {};
        const kind = r.type.replace("library-", "");
        return {
            id: r.id,
            cid: cidOf(r.id, r.type.startsWith("library-"), a.playParams),
            type: r.type,                      // songs, albums, library-playlists, stations, ...
            kind: kind,                        // songs, albums, playlists, artists, stations
            title: a.name || "",
            sub: a.artistName || a.curatorName || (a.description && a.description.short) || "",
            album: a.albumName || "",
            art: artUrl(a.artwork, 400),
            duration: (a.durationInMillis || 0) / 1000,
            explicit: a.contentRating === "explicit",
            track: a.trackNumber || 0,
            playable: !!a.playParams,
            editable: !!a.canEdit             // a library playlist you may add to
        };
    }
    const rows = list => (list || []).map(row);

    function item(i) {
        if (!i) return null;
        const pp = i.playParams || {};
        return {
            id: i.id,
            cid: cidOf(i.id, pp.isLibrary, pp),
            title: i.title || "",
            artist: i.artistName || "",
            album: i.albumName || "",
            art: artUrl(i.artwork, 1000),
            duration: (i.playbackDuration || 0) / 1000,
            explicit: !!(i.attributes && i.attributes.contentRating === "explicit")
        };
    }

    function state() {
        return {
            ev: "state",
            auth: mk.isAuthorized,
            storefront: mk.storefrontId,
            playing: mk.isPlaying,
            playbackState: mk.playbackState,
            volume: mk.volume,
            shuffle: mk.shuffleMode,           // 0 off, 1 songs
            repeat: mk.repeatMode,             // 0 none, 1 one, 2 all
            autoplay: !!mk.autoplayEnabled,    // keep going with similar songs when the queue ends
            item: item(mk.nowPlayingItem),
            t: mk.currentPlaybackTime || 0,
            d: mk.currentPlaybackDuration || 0
        };
    }

    function queue() {
        const items = mk.queue.items || [];
        return { ev: "queue", pos: mk.queue.position, items: items.slice(0, 300).map(item) };
    }

    // setQueue takes the container's kind as the key: {album: id}, {playlist: id}, ...
    const queueKey = { albums: "album", playlists: "playlist", stations: "station", songs: "song" };
    function descriptor(type, id) {
        const key = queueKey[type.replace("library-", "")];
        if (!key) throw new Error("cannot queue " + type);
        const q = {};
        q[key] = id;
        return q;
    }

    // TTML from Apple's lyrics endpoint -> [[seconds, line], ...]; untimed lyrics -> [].
    const seconds = s => s.split(":").reduce((a, x) => a * 60 + parseFloat(x), 0);
    function ttml(xml) {
        const doc = new DOMParser().parseFromString(xml, "text/xml");
        return [...doc.getElementsByTagName("p")]
            .filter(p => p.getAttribute("begin"))
            .map(p => [seconds(p.getAttribute("begin")), p.textContent.trim()]);
    }
    const shelf = (label, list) => ({ label: label, items: rows(list).filter(r => r.title) });

    const api = {
        state: () => state(),

        async search(term) {
            const r = await mk.api.music(`/v1/catalog/${sf}/search`, {
                term: term, types: "songs,albums,playlists,artists,stations", limit: 15
            });
            const res = r.data.results || {};
            const pick = k => rows(res[k] && res[k].data);
            return { songs: pick("songs"), albums: pick("albums"), playlists: pick("playlists"),
                     artists: pick("artists"), stations: pick("stations") };
        },

        async library() {
            const get = async (path, q) => {
                try { return rows((await mk.api.music(path, q)).data.data); } catch (e) { return []; }
            };
            const [playlists, added, played] = await Promise.all([
                get("/v1/me/library/playlists", { limit: 100 }),
                get("/v1/me/library/recently-added", { limit: 25 }),
                get("/v1/me/recent/played", { limit: 20 })
            ]);
            return { playlists: playlists, added: added, played: played };
        },

        // An album, playlist or artist with its tracks.
        async detail(type, id) {
            const lib = type.startsWith("library-");
            const kind = type.replace("library-", "");
            if (kind === "artists") {
                const a = (await mk.api.music(`/v1/catalog/${sf}/artists/${id}`)).data.data[0];
                const top = await mk.api.music(`/v1/catalog/${sf}/artists/${id}/view/top-songs`, { limit: 20 });
                const albums = await mk.api.music(`/v1/catalog/${sf}/artists/${id}/albums`, { limit: 25 });
                return { head: row(a), tracks: rows(top.data.data), albums: rows(albums.data.data), container: false };
            }
            const base = lib ? `/v1/me/library/${kind}/${id}` : `/v1/catalog/${sf}/${kind}/${id}`;
            const head = row((await mk.api.music(base)).data.data[0]);
            let tracks = [];
            let next = `${base}/tracks`;
            // Playlists page their tracks; 500 is plenty for a list view.
            for (let n = 0; next && n < 5; n++) {
                const r = await mk.api.music(next, n === 0 ? { limit: 100 } : undefined);
                // An empty playlist answers with no data at all.
                tracks = tracks.concat(rows(r.data && r.data.data));
                next = r.data && r.data.next;
            }
            return { head: head, tracks: tracks, albums: [], container: true };
        },

        // Listen Now: Apple's recommendations, shelf by shelf.
        async home() {
            const r = await mk.api.music("/v1/me/recommendations", { limit: 12 });
            const out = [];
            const walk = rec => {
                const rel = rec.relationships || {};
                if (rel.contents) out.push(shelf(rec.attributes.title.stringForDisplay, rel.contents.data));
                if (rel.recommendations) rel.recommendations.data.forEach(walk);
            };
            r.data.data.forEach(walk);
            return out.filter(b => b.items.length);
        },
        async browse() {
            const r = await mk.api.music(`/v1/catalog/${sf}/charts`, { types: "songs,albums,playlists", limit: 30 });
            const res = r.data.results;
            const out = [];
            for (const k of ["songs", "albums", "playlists"])
                for (const c of res[k] || []) out.push(shelf(c.name, c.data));
            return out;
        },
        async radio() {
            const get = async (path, q) => {
                try { return (await mk.api.music(path, q)).data.data; } catch (e) { return []; }
            };
            const [live, mine, recent] = await Promise.all([
                get(`/v1/catalog/${sf}/stations`, { "filter[featured]": "apple-music-live-radio" }),
                get(`/v1/catalog/${sf}/stations`, { "filter[identity]": "personal" }),
                get("/v1/me/recent/radio-stations", { limit: 20 })
            ]);
            return [shelf("Live", live), shelf("Your station", mine), shelf("Recently played", recent)]
                .filter(b => b.items.length);
        },

        // A station seeded by a song or an artist (catalog ids).
        async station(kind, id) {
            const q = {};
            q[kind === "artists" ? "artist" : "song"] = id;
            await mk.setStationQueue(q);
            await mk.play();
            return true;
        },

        // ---- the track: rating, library, lyrics ----------------------------
        async track(cid) {
            const [rating, song] = await Promise.all([
                mk.api.music("/v1/me/ratings/songs", { ids: cid }).then(r => r.data.data, () => []),
                mk.api.music(`/v1/catalog/${sf}/songs/${cid}`, { relate: "library" }).then(r => r.data.data[0], () => null)
            ]);
            const lib = song && song.relationships && song.relationships.library;
            return { cid: cid, rating: rating.length ? rating[0].attributes.value : 0,
                     inLib: !!(lib && lib.data.length) };
        },
        // 1 love, -1 dislike, 0 neither.
        async rate(kind, cid, value) {
            const path = `/v1/me/ratings/${kind}/${cid}`;
            if (value) await mk.api.music(path, undefined, { method: "PUT", body: { type: "rating", attributes: { value: value } } });
            else await mk.api.music(path, undefined, { method: "DELETE" });
            return value;
        },
        async addToLibrary(kind, cid) {
            const q = {};
            q[`ids[${kind}]`] = cid;
            await mk.api.music("/v1/me/library", q, { method: "POST" });
            return true;
        },
        async addToPlaylist(pid, cid) {
            await mk.api.music(`/v1/me/library/playlists/${pid}/tracks`, undefined,
                               { method: "POST", body: { data: [{ id: cid, type: "songs" }] } });
            return true;
        },
        async newPlaylist(name, cid) {
            const r = await mk.api.music("/v1/me/library/playlists", undefined, { method: "POST", body: {
                attributes: { name: name },
                relationships: cid ? { tracks: { data: [{ id: cid, type: "songs" }] } } : undefined
            } });
            return row(r.data.data[0]);
        },
        async lyrics(cid) {
            try {
                const r = await mk.api.music(`/v1/catalog/${sf}/songs/${cid}/lyrics`);
                return ttml(r.data.data[0].attributes.ttml);
            } catch (e) { return []; }   // no lyrics for this one
        },

        // Play a container from track `start`, or a loose list of songs.
        async play(type, id, start) {
            const q = descriptor(type, id);
            q.startPlaying = true;
            await mk.setQueue(q);
            await mk.play();
            return true;
        },
        async playSongs(ids, start) {
            await mk.setQueue({ songs: ids, startWith: start || 0, startPlaying: true });
            await mk.play();
            return true;
        },
        async playNext(type, id) { await mk.playNext(descriptor(type, id)); return true; },
        async playLater(type, id) { await mk.playLater(descriptor(type, id)); return true; },
        // Queue edits by absolute index; the playing item stays put.
        remove: i => { if (i !== mk.queue.position) mk.queue.splice(i, 1); },
        move: (from, to) => {
            const q = mk.queue;
            if (from === q.position || to <= q.position || to >= q.length) return;
            const it = q.items[from];
            q.splice(from, 1);
            q.splice(to, 0, [it]);
        },
        clearNext: () => mk.queue.clearAfterCurrent(),

        toggle: () => mk.isPlaying ? mk.pause() : mk.play(),
        next: () => mk.skipToNextItem(),
        previous: () => mk.currentPlaybackTime > 4 ? mk.seekToTime(0) : mk.skipToPreviousItem(),
        seek: t => mk.seekToTime(t),
        volume: v => { mk.volume = Math.max(0, Math.min(1, v)); },
        shuffle: () => { mk.shuffleMode = mk.shuffleMode ? 0 : 1; },
        repeat: () => {
            mk.repeatMode = (mk.repeatMode + 1) % 3;
            // MusicKit makes the autoplay station only when autoplay is switched
            // on or a queue is set, and never while repeating: with repeat
            // back off, make it now, or this queue ends in silence.
            const c = mk.playbackController;
            if (mk.repeatMode === 0 && mk.autoplayEnabled && c && c.startAutoplay) c.startAutoplay();
        },
        autoplay: () => {
            mk.autoplayEnabled = !mk.autoplayEnabled;
            try { localStorage.setItem("qsm.autoplay", mk.autoplayEnabled ? "1" : "0"); } catch (e) {}
            send(state());
        },
        jump: i => mk.changeToMediaAtIndex(i),
        queue: () => queue(),
        authorize: () => mk.authorize(),
        signOut: () => mk.unauthorize()
    };

    window.__qsm = {
        call(id, method, args) {
            Promise.resolve()
                .then(() => api[method].apply(null, args || []))
                .then(d => send({ id: id, ok: true, data: d === undefined ? null : d }),
                      e => send({ id: id, ok: false, error: String((e && (e.message || e.errorCode)) || e) }));
        }
    };

    // Apple plays the account's own storefront in full and anything else as
    // previews: a Dutch account on /us/ gets 90 seconds a track.
    async function matchStorefront() {
        try {
            const r = await mk.api.music("/v1/me/storefront");
            sf = r.data.data[0].id;
            if (!location.pathname.startsWith("/" + sf + "/")) location.replace("/" + sf + "/home");
        } catch (e) { /* not signed in yet */ }
    }

    // MusicKit's queueAutoplayTracks sets loadingAutoplayTracks and has no
    // finally: one failed load and autoplay says "already loading" for the
    // rest of the session. Clear the flag when a load throws.
    function mendAutoplay() {
        const c = mk.playbackController;
        const proto = c && Object.getPrototypeOf(c);
        if (!proto || !proto.queueAutoplayTracks || proto.__qsmMended) return;
        const queueAutoplayTracks = proto.queueAutoplayTracks;
        proto.queueAutoplayTracks = async function () {
            try { return await queueAutoplayTracks.apply(this, arguments); }
            catch (e) { this.loadingAutoplayTracks = false; console.warn("qsm: autoplay load failed", e && e.message); }
        };
        proto.__qsmMended = true;
    }

    const ready = setInterval(() => {
        if (!window.MusicKit) return;
        try { mk = MusicKit.getInstance(); } catch (e) { return; }
        if (!mk) return;
        clearInterval(ready);
        sf = mk.storefrontId || "us";

        // Autoplay is on unless you turned it off (Apple's own default).
        mendAutoplay();
        try { mk.autoplayEnabled = localStorage.getItem("qsm.autoplay") !== "0"; } catch (e) {}

        const E = MusicKit.Events;
        for (const ev of [E.playbackStateDidChange, E.nowPlayingItemDidChange, E.playbackVolumeDidChange,
                          E.shuffleModeDidChange, E.repeatModeDidChange, E.playbackDurationDidChange,
                          E.autoplayEnabledDidChange].filter(Boolean))
            mk.addEventListener(ev, () => send(state()));
        mk.addEventListener(E.authorizationStatusDidChange, () => { send(state()); matchStorefront(); });
        for (const ev of [E.queueItemsDidChange, E.queuePositionDidChange])
            mk.addEventListener(ev, () => { mendAutoplay(); send(queue()); });
        let last = 0;
        mk.addEventListener(E.playbackTimeDidChange, () => {
            const now = Date.now();
            if (now - last < 500) return;
            last = now;
            send({ ev: "time", t: mk.currentPlaybackTime || 0, d: mk.currentPlaybackDuration || 0 });
        });

        if (mk.isAuthorized) matchStorefront();
        send(state());
        send(queue());
        send({ ev: "ready" });
    }, 250);
})();
