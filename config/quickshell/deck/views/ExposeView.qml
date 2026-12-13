import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import "./common"

Item {
    id: view
    anchors.fill: parent

    readonly property string panelTitle: "EXPOSE"
    readonly property string panelJp: "一覧"
    readonly property string panelHint: "1-9  JUMP TO WORKSPACE  •  CLICK  FOCUS  •  ESC  CLOSE"
    readonly property bool fullBleed: true
    readonly property string placement: "center"

    signal closeRequested()

    property var spaces: []
    property string sig: ""

    // The deck calls this once per arrival (open or switch); rows Arrive on it.
    property int entry: 0
    function onEntered(): void { view.entry++; }

    function onActivated(): void {
        view.rebuild();
    }

    function handleKey(event): void {
        if (event.key === Qt.Key_Escape) {
            view.closeRequested();
            event.accepted = true;
        } else if (event.key >= Qt.Key_1 && event.key <= Qt.Key_9) {
            Hyprland.dispatch("hl.dsp.focus({ workspace = " + (event.key - Qt.Key_0) + " })");
            view.closeRequested();
            event.accepted = true;
        }
    }

    function rebuild(): void {
        Hyprland.refreshWorkspaces();
        Hyprland.refreshMonitors();
        Hyprland.refreshToplevels();

        let onScreen = {};
        for (const m of Hyprland.monitors.values) {
            if (m.activeWorkspace) onScreen[m.activeWorkspace.id] = true;
        }
        const focused = Hyprland.focusedWorkspace;

        let byWs = {};
        for (const t of Hyprland.toplevels.values) {
            const o = t.lastIpcObject;
            if (!o || !o.workspace || o.workspace.id < 0) continue;
            if (!byWs[o.workspace.id]) byWs[o.workspace.id] = [];
            byWs[o.workspace.id].push({
                address: o.address,
                cls: (o.class || o.initialClass || "?").toLowerCase(),
                title: o.title || "",
                x: o.at ? o.at[0] : 0,  y: o.at ? o.at[1] : 0,
                w: o.size ? o.size[0] : 1, h: o.size ? o.size[1] : 1,
                toplevel: t.wayland,
                focused: o.focusHistoryID === 0
            });
        }

        let list = [];
        for (const ws of Hyprland.workspaces.values) {
            const o = ws.lastIpcObject;
            if (!o || o.id < 0) continue;
            const wins = byWs[o.id] || [];
            wins.sort((a, b) => a.x - b.x);
            list.push({
                id: o.id,
                label: ("0" + o.id).slice(-2),
                focused: !!focused && focused.id === o.id,
                onScreen: !!onScreen[o.id],
                windows: wins
            });
        }
        list.sort((a, b) => a.id - b.id);
        // Rebuilding drops every delegate, and with it every thumbnail. A terminal
        // title that spins fires several events a second, so only structure counts.
        const sig = list.map(w => w.id + (w.focused ? "*" : "") + (w.onScreen ? "^" : "") + ":"
            + w.windows.map(c => c.address + "@" + c.w + "x" + c.h + (c.focused ? "*" : "")).join(",")).join("|");
        if (sig === view.sig) return;
        view.sig = sig;
        view.spaces = list;
    }

    Connections {
        target: Hyprland
        function onRawEvent(_) { if (view.visible) debounce.restart(); }
    }
    Timer { id: debounce; interval: 60; onTriggered: view.rebuild() }

    // ---- Header Component ------------------------------------------------
    property Component headerComponent: Component {
        Row {
            spacing: 8
            DynamicPill {
                label: "SPACES"
                jp: "領域"
                value: ("0" + view.spaces.length).slice(-2)
                subValue: "WORKSPACES"
                tint: Theme.accent
                anchors.verticalCenter: parent.verticalCenter
            }
            DynamicPill {
                label: "WINDOWS"
                jp: "窓"
                value: ("0" + view.spaces.reduce((n, w) => n + w.windows.length, 0)).slice(-2)
                subValue: "TOPLEVELS"
                tint: Theme.accent
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }

    // ---- Body ------------------------------------------------------------
    Flickable {
        anchors.fill: parent
        contentWidth: width
        contentHeight: grid.height + 40
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        Flow {
            id: grid
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: 20
            spacing: 22

            readonly property int cellW: 420
            readonly property int perRow: Math.max(1, Math.min(
                view.spaces.length,
                Math.floor((view.width - 40 + spacing) / (cellW + spacing))))
            width: grid.perRow * (cellW + spacing) - spacing

            Repeater {
                model: view.spaces

                Item {
                    id: cell
                    required property var modelData
                    required property int index
                    Arrive { target: cell; index: cell.index; entry: view.entry }
                    width: grid.cellW
                    height: 318

                    scale: cellMouse.pressed ? 0.98 : (cellMouse.containsMouse ? 1.015 : 1.0)
                    Behavior on scale { NumberAnimation { duration: Theme.easeMs; easing.type: Easing.OutCubic } }

                    // Modern Cyber: a raised card at the slab's radius, its windows
                    // 12px in at radius - 12; the focused one's edge is lit.
                    Rectangle {
                        id: cellCard
                        anchors.fill: parent
                        anchors.margins: 4
                        radius: Theme.radius
                        color: Theme.modern ? (cell.modelData.focused ? Theme.raisedHi : Theme.raised)
                             : cell.modelData.focused ? Theme.card : Qt.rgba(Theme.layer2.r, Theme.layer2.g, Theme.layer2.b, 0.25)
                        border.width: Theme.modern ? 0 : 1
                        border.color: cell.modelData.focused ? Theme.accent : Theme.edge
                        clip: true
                        Glow { edge: true; radius: cellCard.radius; on: cell.modelData.focused; spread: 14 }

                        // Top specular catch
                        Rectangle {
                            anchors { top: parent.top; left: parent.left; right: parent.right }
                            height: 1
                            visible: cell.modelData.focused && !Theme.modern
                            color: Theme.accentEdge
                        }
                    }

                    // Workspace id
                    Row {
                        x: 16; y: 14
                        spacing: 6
                        Text {
                            text: cell.modelData.focused ? "[" + cell.modelData.label + "]"
                                                         : " " + cell.modelData.label + " "
                            color: cell.modelData.focused ? Theme.accent
                                 : cell.modelData.onScreen ? Theme.text : Theme.dim
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.szValue
                            font.weight: Font.Bold
                        }
                        Text {
                            visible: Theme.showJP
                            anchors.verticalCenter: parent.verticalCenter
                            text: "作業領域"
                            color: Theme.dim
                            font.family: Theme.fontJP
                            font.pixelSize: Theme.szMicro
                        }
                    }

                    // Windows representation
                    Row {
                        id: winRow
                        x: 16
                        y: 52
                        width: cell.width - 32
                        height: 210
                        spacing: 4

                        readonly property real total:
                            cell.modelData.windows.reduce((n, c) => n + Math.max(c.w, 1), 0) || 1

                        Repeater {
                            model: cell.modelData.windows
                            Rectangle {
                                id: winBox
                                required property var modelData
                                clip: true
                                width: Math.max(26, (winRow.width - (cell.modelData.windows.length - 1) * 4)
                                                    * modelData.w / winRow.total)
                                height: winRow.height
                                radius: Theme.inner(Theme.radius, 12)
                                color: modelData.focused ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.18)
                                     : Theme.modern ? Theme.sunken : Theme.card
                                border.width: Theme.modern ? 0 : 1
                                border.color: modelData.focused ? Theme.accent : Theme.edge
                                Glow { edge: true; radius: winBox.radius; on: winBox.modelData.focused; spread: 10 }

                                Rectangle {
                                    visible: !Theme.modern
                                    anchors { top: parent.top; left: parent.left; right: parent.right }
                                    anchors.margins: 4
                                    height: 1
                                    color: Theme.accentWash
                                }

                                // The real window. One frame, taken when the panel comes up: a null
                                // source while hidden frees the buffer and makes reopening capture
                                // afresh, so it never shows a stale window and never runs live.
                                // Letterboxed: the box is a share of the row, not the window's shape.
                                ScreencopyView {
                                    id: shot
                                    captureSource: view.visible ? winBox.modelData.toplevel : null
                                    live: false
                                    anchors.centerIn: parent
                                    readonly property real fit: sourceSize.width > 0
                                        ? Math.min((winBox.width - 2) / sourceSize.width,
                                                   (winBox.height - 2) / sourceSize.height) : 0
                                    width: sourceSize.width * fit
                                    height: sourceSize.height * fit
                                    visible: hasContent
                                }

                                Text {
                                    anchors.centerIn: parent
                                    visible: !shot.hasContent
                                    width: parent.width - 8
                                    horizontalAlignment: Text.AlignHCenter
                                    text: modelData.cls
                                    color: modelData.focused ? Theme.accent : Theme.dim
                                    font.family: Theme.fontDisplay
                                    font.pixelSize: Theme.szBody
                                    font.letterSpacing: Theme.trkLabel
                                    elide: Text.ElideRight
                                }
                            }
                        }
                    }

                    Text {
                        x: 16
                        y: 270
                        width: cell.width - 32
                        text: cell.modelData.windows.length === 0 ? "EMPTY"
                              : cell.modelData.windows.map(c => c.cls).join(" · ")
                        color: Theme.dim
                        font.family: Theme.fontDisplay
                        font.pixelSize: Theme.szBody
                        font.letterSpacing: Theme.trkLabel
                        font.capitalization: cell.modelData.windows.length === 0 ? Theme.labelCase : Font.MixedCase
                        elide: Text.ElideRight
                    }

                    MouseArea {
                        id: cellMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            Hyprland.dispatch("hl.dsp.focus({ workspace = " + cell.modelData.id + " })");
                            view.closeRequested();
                        }
                    }
                }
            }
        }
    }
}
