// Cover, cover tint and synced lyrics for one track, from hypr/bin/trackmeta.
// trackmeta caches per track on disk, so a second shell asking for the same
// track costs a file read. Used by the deck's music view (fed from MPRIS) and
// qs-music (fed from MusicKit). The island (frame/shell.qml) still carries
// its own inline copy of this.
//
// `position` is fed by the owner, which already polls its player.
import QtQuick
import Quickshell
import Quickshell.Io
import "."

Item {
    id: tm

    property string title: ""
    property string artist: ""
    property string artUrl: ""
    property string album: ""
    property real   length: 0     // seconds, 0 = unknown
    property real   position: 0

    property string art: ""       // local cover file, "" until fetched
    property string tint: ""      // "#RRGGBB" lifted to the accent's contrast, "" = grey cover
    property string bg: ""        // "#RRGGBB" wallust's color0 background, "" = none
    property var    lyrics: []    // [[seconds, line], ...]

    readonly property string cover:  tm.art !== "" ? "file://" + tm.art : tm.artUrl
    readonly property bool   hasLyrics: tm.lyrics.length > 0

    // Index of the line being sung, -1 before the first; 0.15s covers the poll.
    readonly property int lyricIndex: {
        const l = tm.lyrics;
        let idx = -1;
        for (let i = 0; i < l.length && l[i][0] <= tm.position + 0.15; i++) idx = i;
        return idx;
    }
    function line(i: int): string {
        const s = i >= 0 && i < tm.lyrics.length ? tm.lyrics[i][1] : "";
        return s === "♪" ? "" : s;
    }

    // Spotify sends title, artist and art as separate updates; settle first.
    readonly property string key: tm.artUrl + "\n" + tm.artist + "\n" + tm.title
    onKeyChanged: { tm.art = ""; tm.tint = ""; tm.bg = ""; tm.lyrics = []; settle.restart(); }

    Timer {
        id: settle
        interval: 400
        onTriggered: {
            proc.running = false;
            if (tm.title === "" && tm.artUrl === "") return;
            proc.command = [Quickshell.env("HOME") + "/.config/hypr/bin/trackmeta",
                            "--bg", Theme.bg.toString(),
                            tm.artUrl, tm.artist, tm.title,
                            tm.album, String(Math.round(tm.length))];
            proc.running = true;
        }
    }
    Process {
        id: proc
        stdout: StdioCollector {
            onStreamFinished: {
                let d;
                try { d = JSON.parse(text); } catch (e) { return; }
                // A killed run for the previous track can still land here.
                if (d.title !== tm.title || d.artist !== tm.artist) return;
                tm.art = d.art || "";
                tm.tint = d.tint || "";
                tm.bg = d.bg || "";
                tm.lyrics = d.lyrics || [];
            }
        }
    }
}
