// What you can do to one song, album, playlist or artist: a small list at
// the pointer, from a right click anywhere (Main's menuFor). An up-next row
// adds its queue moves. "Add to playlist" turns the list into your playlists.
// Any click outside, or Esc, closes it.
import QtQuick
import "./common"

Item {
    id: m
    visible: false

    property var r: null
    property int qi: -1                 // absolute queue index, -1 = not a queue row
    property bool picking: false        // showing playlists to add to
    property real px: 0
    property real py: 0
    property Item back: null            // had the keys before the menu

    function openFor(r, x, y, qi) {
        m.r = r;
        m.qi = qi;
        m.picking = false;
        m.px = x;
        m.py = y;
        m.visible = m.actions.length > 0;
        if (!m.visible) return;
        m.back = win.activeFocusItem;
        m.forceActiveFocus();
    }
    function close() {
        if (!m.visible) return;
        m.visible = false;
        if (m.activeFocus && m.back) m.back.forceActiveFocus();
    }

    readonly property string kind: m.r ? (m.r.kind || "songs") : ""
    readonly property bool  song: m.kind === "songs"
    readonly property var actions: {
        const r = m.r, a = [];
        if (!r) return a;
        if (m.qi >= 0) {
            a.push(["PLAY NOW", () => win.call("jump", [m.qi])]);
            if (m.qi > win.queuePos + 1) a.push(["MOVE UP", () => win.call("move", [m.qi, m.qi - 1])]);
            if (m.qi < win.queueItems.length - 1) a.push(["MOVE DOWN", () => win.call("move", [m.qi, m.qi + 1])]);
            a.push(["REMOVE FROM QUEUE", () => win.call("remove", [m.qi])]);
        } else if (m.kind === "stations") {
            a.push(["PLAY STATION", () => win.choose(r)]);
        } else if (m.kind !== "artists") {
            a.push(["PLAY NEXT", () => win.queueRow(r, false)]);
            a.push(["PLAY LATER", () => win.queueRow(r, true)]);
        }
        if (r.cid && m.kind !== "stations" && m.kind !== "artists") {
            const mine = r.cid === win.trackCid;
            a.push([mine && win.rating === 1 ? "UNLOVE" : "LOVE", () => win.rate(r, mine && win.rating === 1 ? 0 : 1)]);
            a.push([mine && win.rating === -1 ? "UNDO DISLIKE" : "DISLIKE", () => win.rate(r, mine && win.rating === -1 ? 0 : -1)]);
            if (!(r.type || "").startsWith("library-") && !(mine && win.inLib))
                a.push(["ADD TO LIBRARY", () => win.addToLibrary(r)]);
        }
        if (r.cid && m.song) {
            a.push(["ADD TO PLAYLIST…", null]);
            a.push(["CREATE STATION", () => win.station("songs", r.cid)]);
        }
        if (m.kind === "artists") a.push(["CREATE STATION", () => win.station("artists", r.id)]);
        return a;
    }
    readonly property var playlists: (win.lib ? win.lib.playlists : []).filter(p => p.editable)
    readonly property var lines: m.picking
        ? m.playlists.map(p => [Theme.modern ? p.title : p.title.toUpperCase(), () => win.addToPlaylist(m.r, p)])
            .concat([[Theme.modern ? "new playlist…" : "NEW PLAYLIST…", () => {
                win.pendingSong = m.r;
                conduit.text = "playlist ";
                conduit.focusInput();
            }]])
        : m.actions

    Keys.onEscapePressed: m.close()
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onPressed: m.close()
        onWheel: m.close()
    }

    Rectangle {
        id: box
        x: Math.max(8, Math.min(m.px, m.width - width - 8))
        y: Math.max(8, Math.min(m.py, m.height - height - 8))
        width: 230
        height: col.implicitHeight + 2
        radius: Theme.modern ? Theme.ctlRadius + 4 : 0
        color: Theme.layer1
        border.color: win.tint
        border.width: Theme.modern ? 0 : 1

        Column {
            id: col
            x: 1; y: 1
            width: parent.width - 2

            Text {   // whose menu this is
                width: parent.width
                leftPadding: Theme.pad; rightPadding: Theme.pad; topPadding: 8; bottomPadding: 6
                text: m.picking ? "ADD TO PLAYLIST" : m.r ? m.r.title : ""
                color: win.tint
                font.family: Theme.fontDisplay
                font.pixelSize: Theme.szMicro
                font.letterSpacing: Theme.trkLabel
                font.weight: Font.Bold
                elide: Text.ElideRight
            }
            Repeater {
                model: m.lines
                Rectangle {
                    id: line
                    required property var modelData
                    width: col.width
                    height: 28
                    color: lm.containsMouse ? Theme.cardHover : "transparent"
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        x: Theme.pad
                        width: parent.width - 2 * Theme.pad
                        text: line.modelData[0]
                        color: lm.containsMouse ? Theme.text : Theme.dim
                        font.family: Theme.fontDisplay
                        font.pixelSize: Theme.szBody
                        font.letterSpacing: Theme.trkLabel
                        // Actions lower in Modern Cyber; playlist names are data and keep their case.
                        font.capitalization: m.picking ? Font.MixedCase : Theme.labelCase
                        elide: Text.ElideRight
                    }
                    MouseArea {
                        id: lm
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            const act = line.modelData[1];
                            if (!act) { m.picking = true; return; }   // the playlist page
                            act();
                            m.close();
                        }
                    }
                }
            }
        }
    }
}
