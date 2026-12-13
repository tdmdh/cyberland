// The field: a drawing of this desktop, from its live settings. The screen at
// the monitor's real proportions with the wallpaper in force, the island in
// the frame's top margin, two tiled windows -- the focused one bordered in
// the accent, the other at the inactive opacity and dim -- a notification,
// and under the screen the idle chain on a time axis and the module rack.
//
// Every part is a zone: click it and its settings open in the lens. The gap
// takes the wheel directly. Gaps and borders are drawn six times their size:
// true to scale, a 4px gap on a 2560px screen is under one pixel here.
import QtQuick
import "./common"

Item {
    id: sc

    readonly property real mw: win.mon.w
    readonly property real mh: win.mon.h
    readonly property int railH: 108                 // the idle chain and the rack, under the screen
    readonly property real sw: Math.max(200, Math.min(sc.width, (sc.height - sc.railH) * sc.mw / sc.mh))
    readonly property real sh: sc.sw * sc.mh / sc.mw
    readonly property real k: sc.sw / sc.mw
    readonly property int  mag: 6

    // Live values, with hypr/theme.lua's defaults.
    readonly property int  gaps:   Prefs.get("hypr.gaps_in", 4)
    readonly property int  border: Prefs.get("hypr.border", 1)
    readonly property real op:     Prefs.get("hypr.inactive_opacity", 0.94)
    readonly property bool dimOn:  Prefs.get("hypr.dim_inactive", true)
    readonly property real dimS:   Prefs.get("hypr.dim_strength", 0.22)
    readonly property bool blur:   Prefs.get("hypr.blur", true)

    // theme.lua's outer gaps: the frame draws in them, so they are fixed.
    readonly property real x0: 14 * sc.k
    readonly property real y0: 44 * sc.k
    readonly property real x1: sc.sw - 14 * sc.k
    readonly property real y1: sc.sh - 14 * sc.k
    readonly property real gapW: 2 * sc.gaps * sc.k * sc.mag            // gaps_in is per side
    readonly property real bw: sc.border > 0 ? Math.max(1, sc.border * sc.k * sc.mag) : 0
    readonly property real activeW: (sc.x1 - sc.x0 - sc.gapW) * 0.58

    // A clickable part: an outline on hover, the accent and corners when its
    // zone is in the lens.
    component Zone: MouseArea {
        id: z
        required property string zone
        readonly property bool on: win.zone === z.zone
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: win.zone = z.zone
        // Modern Cyber: the chosen zone glows on a rounded edge (no brackets);
        // a hovered one lifts a step.
        Rectangle {
            id: zoneMark
            anchors.fill: parent
            anchors.margins: -2
            radius: Theme.modern ? 6 : 0
            color: z.on ? Theme.accentWash : Theme.modern && z.containsMouse ? Theme.raised : "transparent"
            border.width: Theme.modern ? 0 : 1
            border.color: z.on ? Theme.accent : z.containsMouse ? Theme.accentEdge : "transparent"
            Glow { edge: true; radius: zoneMark.radius; on: z.on; spread: 10 }
        }
        Corners { anchors.fill: parent; anchors.margins: -5; arm: 8; stroke: Theme.accent; visible: z.on }
    }
    component Note: Text {
        color: Theme.text
        font.family: Theme.fontMono
        font.pixelSize: Theme.szMicro
    }

    // ---- the screen ---------------------------------------------------------
    Item {
        id: screen
        width: sc.sw
        height: sc.sh

        Rectangle { anchors.fill: parent; color: Theme.bg }
        Image {
            anchors.fill: parent
            source: win.wallpaper ? "file://" + win.wallpaper : ""
            sourceSize.width: 640
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            opacity: 0.55
        }
        Rectangle { anchors.fill: parent; color: "transparent"; border.width: 1; border.color: Theme.dim }
        Zone { zone: "appearance"; anchors.fill: parent }


        // ---- the windows -------------------------------------------------
        Rectangle {          // focused
            x: sc.x0; y: sc.y0
            width: sc.activeW; height: sc.y1 - sc.y0
            color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.92)
            border.width: sc.bw
            border.color: Theme.accent
        }
        Item {               // unfocused: its opacity, then the dim over it
            x: sc.x0 + sc.activeW + sc.gapW; y: sc.y0
            width: sc.x1 - x; height: sc.y1 - sc.y0
            Rectangle {
                anchors.fill: parent
                color: Theme.bg
                opacity: sc.op
                border.width: sc.bw
                border.color: Theme.dim
            }
            Rectangle { anchors.fill: parent; anchors.margins: sc.bw; color: "black"; opacity: sc.dimOn ? sc.dimS : 0 }
            Column {
                anchors.centerIn: parent
                spacing: 3
                opacity: win.zone === "windows" ? 1 : 0.55
                Note { text: "INACTIVE  " + sc.op.toFixed(2) }
                Note { text: "DIM  " + (sc.dimOn ? sc.dimS.toFixed(2) : "OFF") }
                Note { text: "BLUR  " + (sc.blur ? "ON" : "OFF") }
                Note { text: "BORDER  " + sc.border + " PX" }
            }
        }

        Zone { zone: "windows"; x: sc.x0; y: sc.y0; width: sc.x1 - sc.x0; height: sc.y1 - sc.y0 }

        // The gap: a dimension line across it, and the wheel sets it.
        MouseArea {
            id: gapArea
            x: sc.x0 + sc.activeW - 4
            y: sc.y0
            width: sc.gapW + 8
            height: sc.y1 - sc.y0
            hoverEnabled: true
            cursorShape: Qt.SizeHorCursor
            onClicked: win.zone = "windows"
            onWheel: wheel => {
                const n = Math.max(0, Math.min(20, sc.gaps + (wheel.angleDelta.y > 0 ? 1 : -1)));
                Prefs.set("hypr.gaps_in", n);
                win.zone = "windows";
                win.note = "GAPS  →  " + n + " PX";
            }
            Rectangle {
                x: 4; width: Math.max(1, sc.gapW); height: parent.height
                color: Theme.accent
                opacity: gapArea.containsMouse ? 0.5 : win.zone === "windows" ? 0.3 : 0
            }
        }
        Item {
            visible: win.zone === "windows" || gapArea.containsMouse
            x: sc.x0 + sc.activeW
            y: (sc.y0 + sc.y1) / 2
            Rectangle { width: Math.max(1, sc.gapW); height: 1; color: Theme.text }
            Rectangle { x: -1; y: -4; width: 1; height: 9; color: Theme.text }
            Rectangle { x: sc.gapW; y: -4; width: 1; height: 9; color: Theme.text }
            Rectangle {
                x: sc.gapW / 2 - width / 2; y: -22
                width: gapLabel.implicitWidth + 8; height: 16
                radius: Theme.modern ? height / 2 : 0
                color: Theme.bg
                border.width: Theme.modern ? 0 : 1
                border.color: Theme.accentEdge
                Note { id: gapLabel; anchors.centerIn: parent; text: "GAPS " + sc.gaps; color: Theme.accent }
            }
        }

        // ---- inside the focused window: the apps ---------------------------
        Column {
            id: appsCol
            x: sc.x0 + sc.bw + Theme.pad
            y: sc.y0 + sc.bw + Theme.pad
            spacing: 2
            visible: sc.sh > 180
            Repeater {
                model: [["TERMINAL", "apps.terminal", "kitty"], ["FILES", "apps.fileManager", "kitty --class superfile -e spf"],
                        ["BROWSER", "apps.browser", 'xdg-open "https://"']]
                Note {
                    required property var modelData
                    width: sc.activeW - 2 * Theme.pad - 2 * sc.bw
                    elide: Text.ElideRight
                    text: "$ " + Prefs.get(modelData[1], modelData[2]).split(/\s+/)[0] + "    " + modelData[0]
                    color: Theme.dim
                }
            }
        }
        Zone { zone: "apps"; visible: appsCol.visible; x: appsCol.x; y: appsCol.y; width: appsCol.width; height: appsCol.height }

        // ---- a notification ------------------------------------------------
        Rectangle {
            id: toast
            width: Math.max(90, 380 * sc.k); height: Math.max(30, 84 * sc.k)
            x: sc.x1 - width - 10 * sc.k; y: sc.y0 + 10 * sc.k
            color: Theme.layer2
            border.width: 1
            border.color: Theme.edge
            Note { x: 6; y: 5; text: "NOTIFY · " + Prefs.get("notify.seconds", 6) + " S"; color: Theme.text }
            // The popup's time, out of the slider's 30 s.
            Rectangle {
                x: 6; y: parent.height - 7
                width: (parent.width - 12) * Prefs.get("notify.seconds", 6) / 30; height: 2
                color: Theme.accent
            }
        }
        Zone { zone: "notify"; x: toast.x; y: toast.y; width: toast.width; height: toast.height }

        // ---- the island, in the frame's top margin --------------------------
        Rectangle {
            id: island
            width: Math.max(60, 520 * sc.k); height: Math.max(10, 28 * sc.k)
            x: (sc.sw - width) / 2; y: (sc.y0 - height) / 2
            // As the island is drawn: a capsule in Modern Cyber.
            radius: Theme.modern ? height / 2 : 0
            color: Theme.bg
            border.width: 1
            border.color: Theme.accentEdge
            Note {
                anchors.centerIn: parent
                visible: parent.height >= 12
                text: Prefs.time(new Date())
                font.pixelSize: Math.min(Theme.szMicro, parent.height - 2)
            }
        }
        Zone { zone: "interface"; x: island.x; y: island.y; width: island.width; height: island.height }
        // The wallpaper's name in the frame's top margin, left of the island:
        // the windows cover the picture itself, as they do on the real screen.
        Note {
            x: sc.x0; y: (sc.y0 - height) / 2
            width: island.x - sc.x0 - Theme.pad
            elide: Text.ElideRight
            visible: sc.y0 >= 12
            text: "WALLPAPER  " + win.wallpaper.replace(/^.*\//, "")
            color: win.zone === "appearance" ? Theme.text : Theme.dim
            font.pixelSize: Math.min(Theme.szMicro, sc.y0 - 4)
        }
    }
    Note {
        anchors { right: screen.right; top: screen.bottom; topMargin: 3 }
        text: "GAPS AND BORDERS DRAWN ×" + sc.mag + " · WHEEL ON THE GAP SETS IT"
        color: Theme.faint
    }

    // ---- the idle chain -------------------------------------------------------
    Item {
        id: idle
        y: sc.sh + 26
        width: sc.sw
        height: 40
        readonly property var marks: [["AMBIENT", Prefs.get("idle.ambient", 300)], ["LOCK", Prefs.get("idle.lock", 600)],
                                      ["OFF", Prefs.get("idle.dpms", 900)]]
        readonly property real span: Math.max.apply(null, idle.marks.map(m => m[1])) * 1.12
        readonly property real axisX: 54

        Tag { anchors.verticalCenter: parent.verticalCenter; label: "IDLE"; jp: "待機" }
        Rectangle { x: idle.axisX; y: 26; width: idle.width - idle.axisX; height: 1; color: Theme.line2 }
        Repeater {
            model: idle.marks
            Item {
                required property var modelData
                x: idle.axisX + modelData[1] / idle.span * (idle.width - idle.axisX)
                Rectangle { y: 18; width: 1; height: 9; color: Theme.accent }
                Note {
                    y: 2
                    x: -implicitWidth / 2
                    text: modelData[0] + " " + Math.round(modelData[1] / 60) + "M"
                    color: win.zone === "idle" ? Theme.text : Theme.dim
                }
            }
        }
        Zone { zone: "idle"; x: idle.axisX - 6; width: idle.width - idle.axisX + 6; height: idle.height }
    }

    // ---- the module rack --------------------------------------------------------
    Row {
        id: rack
        y: idle.y + idle.height + Theme.gap
        spacing: Theme.pad
        Tag { anchors.verticalCenter: parent.verticalCenter; label: "MODULES"; jp: "構成" }
        Repeater {
            model: win.modules
            Row {
                required property var modelData
                readonly property bool up: win.uptime[modelData.name] !== undefined
                anchors.verticalCenter: parent.verticalCenter
                spacing: Theme.gap
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 6; height: 6
                    radius: Theme.modern ? 3 : 0
                    color: !win.listed ? Theme.socket : parent.up ? Theme.accent : Theme.alert
                }
                Note { text: modelData.name; color: !win.listed || parent.up ? Theme.text : Theme.alert }
            }
        }
    }
    Zone { zone: "modules"; x: rack.x; y: rack.y; width: rack.width; height: rack.height }
}
