import QtQuick
import QtQuick.Controls
import "./common"

Item {
    id: overlay
    anchors.fill: parent
    visible: false

    signal dismissed()

    // Semi-transparent backdrop
    Rectangle {
        anchors.fill: parent
        color: "#d0090a0f"

        MouseArea {
            anchors.fill: parent
            onClicked: overlay.dismissed()
        }
    }

    // Centered Tactical Codex Card
    Rectangle {
        radius: Theme.modern ? Theme.radius : 0
        id: card
        anchors.centerIn: parent
        width: Math.min(parent.width - 48, 1080)
        height: Math.min(parent.height - 48, 620)
        color: Theme.cardDark
        border.width: Theme.modern ? 0 : (1)
        border.color: Theme.accentEdge

        // Corner accent marks
        Rectangle { width: 8; height: 2; color: Theme.accent; anchors { left: parent.left; top: parent.top } }
        Rectangle { width: 2; height: 8; color: Theme.accent; anchors { left: parent.left; top: parent.top } }
        Rectangle { width: 8; height: 2; color: Theme.accent; anchors { right: parent.right; top: parent.top } }
        Rectangle { width: 2; height: 8; color: Theme.accent; anchors { right: parent.right; top: parent.top } }
        Rectangle { width: 8; height: 2; color: Theme.accent; anchors { left: parent.left; bottom: parent.bottom } }
        Rectangle { width: 2; height: 8; color: Theme.accent; anchors { left: parent.left; bottom: parent.bottom } }
        Rectangle { width: 8; height: 2; color: Theme.accent; anchors { right: parent.right; bottom: parent.bottom } }
        Rectangle { width: 2; height: 8; color: Theme.accent; anchors { right: parent.right; bottom: parent.bottom } }

        Column {
            anchors.fill: parent
            anchors.margins: Theme.gutter
            spacing: Theme.gutter

            // Header Item
            Item {
                width: parent.width
                height: 28

                Row {
                    anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                    spacing: Theme.pad

                    Badge { text: "FOLIO // CODEX"; tint: Theme.accent }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "KEYBOARD CONTROL MATRIX"
                        color: Theme.accent
                        font.family: Theme.fontDisplay
                        font.pixelSize: Theme.szLead
                        font.letterSpacing: Theme.trkWide
                        font.capitalization: Theme.labelCase
                    }
                }

                Row {
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    spacing: Theme.pad

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "VIM / ZATHURA COMPATIBLE"
                        color: Theme.dim
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.szMicro
                        font.letterSpacing: Theme.trkLabel
                        font.capitalization: Theme.labelCase
                    }

                    Badge {
                        text: "ESC / ? TO CLOSE"
                        tint: Theme.accentDim
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: overlay.dismissed()
                        }
                    }
                }
            }

            Rectangle { visible: !Theme.modern; width: parent.width; height: 1; color: Theme.line2 }

            // 4-Column Cheat Grid
            Row {
                width: parent.width
                height: parent.height - 90
                spacing: Theme.pad

                // Column 1: Navigation
                Column {
                    width: Math.floor((parent.width - Theme.pad * 3) / 4)
                    spacing: 8

                    Row {
                        spacing: 6
                        Badge { text: "01"; tint: Theme.accent }
                        Text { text: "PAGE NAVIGATION"; color: Theme.text; font.family: Theme.fontDisplay; font.pixelSize: Theme.szBody; font.weight: Font.DemiBold }
                    }

                    Rectangle { visible: !Theme.modern; width: parent.width; height: 1; color: Theme.edge }

                    CheatsheetRow { key: "j  /  ↓"; desc: "Next spread / down" }
                    CheatsheetRow { key: "k  /  ↑"; desc: "Prev spread / up" }
                    CheatsheetRow { key: "l  /  →"; desc: "Next page / spread" }
                    CheatsheetRow { key: "h  /  ←"; desc: "Prev page / spread" }
                    CheatsheetRow { key: "Space"; desc: "Next spread" }
                    CheatsheetRow { key: "S-Space"; desc: "Prev spread" }
                    CheatsheetRow { key: "d  /  C-d"; desc: "Half page down" }
                    CheatsheetRow { key: "u  /  C-u"; desc: "Half page up" }
                    CheatsheetRow { key: "g g  /  Home"; desc: "First page (p.1)" }
                    CheatsheetRow { key: "G  /  End"; desc: "Last page" }
                    CheatsheetRow { key: "[N] g / Enter"; desc: "Jump to page N" }
                }

                // Column 2: View & Display
                Column {
                    width: Math.floor((parent.width - Theme.pad * 3) / 4)
                    spacing: 8

                    Row {
                        spacing: 6
                        Badge { text: "02"; tint: Theme.accent }
                        Text { text: "VIEW & DISPLAY"; color: Theme.text; font.family: Theme.fontDisplay; font.pixelSize: Theme.szBody; font.weight: Font.DemiBold }
                    }

                    Rectangle { visible: !Theme.modern; width: parent.width; height: 1; color: Theme.edge }

                    CheatsheetRow { key: "b"; desc: "Toggle book spread" }
                    CheatsheetRow { key: "c"; desc: "Toggle cover alone" }
                    CheatsheetRow { key: "i"; desc: "Toggle dark mode" }
                    CheatsheetRow { key: "f"; desc: "Fit page to window" }
                    CheatsheetRow { key: "w"; desc: "Fit page width" }
                    CheatsheetRow { key: "+  /  ="; desc: "Zoom in (+15%)" }
                    CheatsheetRow { key: "-"; desc: "Zoom out (-15%)" }
                    CheatsheetRow { key: "0"; desc: "Reset zoom (100%)" }
                    CheatsheetRow { key: "r"; desc: "Rotate 90° clockwise" }
                    CheatsheetRow { key: "R"; desc: "Rotate 90° counter-CW" }
                }

                // Column 3: Search & Outline
                Column {
                    width: Math.floor((parent.width - Theme.pad * 3) / 4)
                    spacing: 8

                    Row {
                        spacing: 6
                        Badge { text: "03"; tint: Theme.accent }
                        Text { text: "SEARCH & OUTLINE"; color: Theme.text; font.family: Theme.fontDisplay; font.pixelSize: Theme.szBody; font.weight: Font.DemiBold }
                    }

                    Rectangle { visible: !Theme.modern; width: parent.width; height: 1; color: Theme.edge }

                    CheatsheetRow { key: "/"; desc: "Search in document" }
                    CheatsheetRow { key: "n"; desc: "Next match result" }
                    CheatsheetRow { key: "N"; desc: "Previous match result" }
                    CheatsheetRow { key: "t"; desc: "Toggle side lens (TOC)" }
                    CheatsheetRow { key: "Tab"; desc: "Cycle lens tabs" }
                    CheatsheetRow { key: "S-Tab"; desc: "Cycle tabs reverse" }
                }

                // Column 4: System & Library
                Column {
                    width: Math.floor((parent.width - Theme.pad * 3) / 4)
                    spacing: 8

                    Row {
                        spacing: 6
                        Badge { text: "04"; tint: Theme.accent }
                        Text { text: "SYSTEM & LIBRARY"; color: Theme.text; font.family: Theme.fontDisplay; font.pixelSize: Theme.szBody; font.weight: Font.DemiBold }
                    }

                    Rectangle { visible: !Theme.modern; width: parent.width; height: 1; color: Theme.edge }

                    CheatsheetRow { key: "o"; desc: "Open PDF file picker" }
                    CheatsheetRow { key: ":"; desc: "Conduit command bar" }
                    CheatsheetRow { key: "q"; desc: "Close doc / Quit app" }
                    CheatsheetRow { key: "1 .. 9"; desc: "Open Nth recent doc" }
                    CheatsheetRow { key: "Esc"; desc: "Clear buffer / Dismiss" }
                    CheatsheetRow { key: "?"; desc: "Toggle this cheatsheet" }
                }
            }
        }
    }

    component CheatsheetRow: Row {
        property string key: ""
        property string desc: ""
        width: parent.width
        spacing: 8

        Rectangle {
            radius: Theme.modern ? 4 : 0
            width: 84
            height: 22
            color: Theme.modern ? Theme.raised : Theme.card
            border.width: Theme.modern ? 0 : (1)
            border.color: Theme.accentEdge

            Text {
                anchors.centerIn: parent
                text: key
                color: Theme.accent
                font.family: Theme.fontMono
                font.pixelSize: Theme.szMicro
                font.weight: Font.Bold
            }
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: desc
            color: Theme.text
            font.family: Theme.fontDisplay
            font.pixelSize: Theme.szMicro
            elide: Text.ElideRight
            width: parent.width - 92
        }
    }
}
