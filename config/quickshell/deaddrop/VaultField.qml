// The field: the vault itself. Locked, all it shows is its ciphertext -- one
// cell per byte on disk (coarser past 6000), noise by construction, so the
// size is the only thing it gives away. Open, every note is a row: its title, and a black bar
// as long as its body, so you can see which note is the long one without
// reading any of them.
import QtQuick
import "./common"

Item {
    id: f

    // ---- locked: the shape of the ciphertext --------------------------------
    Item {
        anchors.fill: parent
        visible: win.mode !== "open"

        Tag {
            id: head
            label: win.mode === "new" ? "NO VAULT YET" : "CIPHERTEXT  " + win.bytes(win.cipherBytes) + "  ·  A CELL PER " + noise.per + " B"
            jp: "暗号"
        }
        Canvas {
            id: noise
            anchors { top: head.bottom; topMargin: Theme.pad; left: parent.left; right: parent.right; bottom: parent.bottom }
            readonly property int per: Math.max(1, Math.ceil(win.cipherBytes / 6000))
            readonly property int cells: Math.ceil(win.cipherBytes / noise.per)
            readonly property var key: [cells, width, height, Theme.dim, Theme.layer3]
            onKeyChanged: requestPaint()
            onPaint: {
                const g = getContext("2d");
                g.reset();
                const step = 7, cols = Math.max(1, Math.floor(width / step));
                // A fixed hash per cell: the picture never changes for the same size.
                for (let i = 0; i < noise.cells; i++) {
                    const h = Math.sin(i * 12.9898) * 43758.5453, v = h - Math.floor(h);
                    const y = Math.floor(i / cols) * step;
                    if (y > height) break;
                    g.globalAlpha = 0.15 + v * 0.55;
                    g.fillStyle = v > 0.82 ? Theme.dim : Theme.layer3;
                    g.fillRect(i % cols * step, y, step - 2, step - 2);
                }
            }
        }
    }

    // ---- open: the notes as redactions -------------------------------------
    Item {
        anchors.fill: parent
        visible: win.mode === "open"
        readonly property int longest: Math.max(1, ...win.notes.map(n => n.body.length))

        Tag { id: openHead; label: "NOTES  " + win.notes.length; jp: "投函" }
        ListView {
            id: list
            anchors { top: openHead.bottom; topMargin: Theme.pad; left: parent.left; right: parent.right; bottom: parent.bottom }
            clip: true
            spacing: 2
            boundsBehavior: Flickable.StopAtBounds
            model: win.notes
            delegate: Item {
                id: row
                required property var modelData
                required property int index
                readonly property bool on: win.sel === index
                width: list.width
                height: 46

                Rectangle {
                    anchors.fill: parent
                    color: row.on ? Theme.accentWash : rowMouse.containsMouse ? Theme.cardHover : "transparent"
                    Rectangle { width: 2; height: parent.height; color: Theme.accent; visible: row.on }
                }
                Column {
                    x: Theme.pad
                    width: parent.width - 2 * Theme.pad
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 5
                    Row {
                        width: parent.width
                        spacing: Theme.pad
                        Text {
                            width: parent.width - when.implicitWidth - Theme.pad
                            elide: Text.ElideRight
                            text: row.modelData.title || "UNTITLED"
                            color: row.modelData.title ? Theme.text : Theme.dim
                            font.family: Theme.fontDisplay
                            font.pixelSize: Theme.szBody
                            font.letterSpacing: Theme.trkLabel
                        }
                        Text {
                            id: when
                            text: Qt.formatDateTime(new Date(row.modelData.t), "yyyy-MM-dd")
                            color: Theme.faint
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.szMicro
                        }
                    }
                    // The redaction: as long as the body, relative to the longest note.
                    Rectangle {
                        width: Math.max(10, parent.width * row.modelData.body.length / list.parent.longest)
                        height: 8
                        radius: Theme.modern ? 4 : 0
                        color: Theme.modern ? (row.on ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.35) : Theme.raisedHi) : "black"
                        border.width: Theme.modern ? 0 : 1
                        border.color: row.on ? Theme.accentEdge : Theme.edge
                    }
                }
                MouseArea {
                    id: rowMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { win.sel = row.index; win.editing = false; win.develop(false); }
                }
            }
        }
    }
}
