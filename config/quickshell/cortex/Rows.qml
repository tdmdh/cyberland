// The list inside the sessions, memory and reminders modals: a line to type
// into (it filters, and Enter makes what is typed), rows under it, and one
// destructive key that only arms on the first press. The app decides what each
// commit means; this only carries keys and draws.
//
//   rows: [{ key, text, meta, lit }]   lit: drawn in the accent (the session asked into)
//   armed: the row key whose Delete is waiting for its second press
import QtQuick
import "./common"

Column {
    id: rs

    property var    rows: []
    property string placeholder: "TYPE TO FILTER"
    property string armed: ""
    property string armLabel: "DEL AGAIN"
    property string empty: "NOTHING HERE"
    property int    shownMax: 9
    property int    sel: 0
    property alias  text: input.text

    // What the filter leaves, the picked row under it.
    readonly property var shown: {
        const q = input.text.trim().toLowerCase();
        return q === "" ? rs.rows : rs.rows.filter(r => (r.text + " " + r.meta).toLowerCase().indexOf(q) >= 0);
    }
    readonly property var current: rs.shown[Math.min(rs.sel, rs.shown.length - 1)] || null

    signal enter(string typed, var row)   // Enter: what is typed, and the picked row (or null)
    signal remove(var row)                 // Delete, the first press
    signal tab(var row)
    signal dismiss()

    function focusInput() { input.forceActiveFocus(); }
    function reset() { input.text = ""; rs.sel = 0; }
    function pick(key) {
        const i = rs.shown.findIndex(r => r.key === key);
        if (i >= 0) rs.sel = i;
    }

    width: parent ? parent.width : 0
    spacing: Theme.gap + 2
    onShownChanged: if (rs.sel >= rs.shown.length) rs.sel = Math.max(0, rs.shown.length - 1)

    Item {
        width: parent.width
        height: 22
        Text {
            id: caret
            anchors.verticalCenter: parent.verticalCenter
            text: "▸"
            color: Theme.accent
            font.family: Theme.fontMono
            font.pixelSize: Theme.szValue
        }
        TextInput {
            id: input
            anchors { left: caret.right; leftMargin: Theme.pad; right: parent.right; verticalCenter: parent.verticalCenter }
            clip: true
            color: Theme.text
            selectionColor: Theme.accentDim
            selectedTextColor: Theme.text
            font.family: Theme.fontMono
            font.pixelSize: Theme.szValue
            onTextChanged: rs.sel = 0
            // Attached keys run before TextInput's own, so Delete arms instead
            // of deleting forward; Backspace still edits.
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Down) { rs.sel = Math.min(rs.sel + 1, rs.shown.length - 1); event.accepted = true; }
                else if (event.key === Qt.Key_Up) { rs.sel = Math.max(rs.sel - 1, 0); event.accepted = true; }
                else if (event.key === Qt.Key_Delete) { if (rs.current) rs.remove(rs.current); event.accepted = true; }
                else if (event.key === Qt.Key_Tab) { rs.tab(rs.current); event.accepted = true; }
                else if (event.key === Qt.Key_Escape) { rs.dismiss(); event.accepted = true; }
                else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { rs.enter(input.text.trim(), rs.current); event.accepted = true; }
            }
        }
        Text {
            anchors { left: input.left; verticalCenter: parent.verticalCenter }
            visible: input.text === ""
            text: rs.placeholder
            color: Theme.faint
            font.family: Theme.fontDisplay
            font.pixelSize: Theme.szMicro
            font.letterSpacing: Theme.trkLabel
            font.capitalization: Theme.labelCase
        }
    }

    Text {
        visible: rs.shown.length === 0
        text: rs.empty
        color: Theme.dim
        font.family: Theme.fontDisplay
        font.pixelSize: Theme.szBody
        font.letterSpacing: Theme.trkLabel
        font.capitalization: Theme.labelCase
    }

    // A window of shownMax rows that follows the pick.
    readonly property int first: Math.max(0, Math.min(rs.sel - rs.shownMax + 1, rs.shown.length - rs.shownMax))
    Repeater {
        model: rs.shown.slice(rs.first, rs.first + rs.shownMax)
        Item {
            id: row
            required property var modelData
            required property int index
            readonly property bool picked: rs.first + index === rs.sel
            readonly property bool armedHere: rs.armed !== "" && rs.armed === modelData.key
            width: rs.width
            height: 26
            Rectangle {
                anchors.fill: parent
                color: row.armedHere ? Qt.rgba(Theme.alert.r, Theme.alert.g, Theme.alert.b, 0.14)
                     : row.picked ? Theme.cardActive : "transparent"
            }
            HazardTape {
                visible: row.armedHere
                anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                width: 6
            }
            Text {
                anchors { left: parent.left; leftMargin: Theme.pad; right: meta.left; rightMargin: Theme.gutter; verticalCenter: parent.verticalCenter }
                text: row.modelData.text
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: row.armedHere ? Theme.alert : row.modelData.lit ? Theme.accent : row.picked ? Theme.text : Theme.dim
                font.family: Theme.fontMono
                font.pixelSize: Theme.szBody
            }
            Text {
                id: meta
                anchors { right: parent.right; rightMargin: Theme.pad; verticalCenter: parent.verticalCenter }
                text: row.armedHere ? rs.armLabel : row.modelData.meta
                color: row.armedHere ? Theme.alert : Theme.dim
                font.family: row.armedHere ? Theme.fontDisplay : Theme.fontMono
                font.letterSpacing: row.armedHere ? Theme.trkLabel : 0
                font.pixelSize: Theme.szMicro
            }
            MouseArea {
                anchors.fill: parent
                onClicked: { rs.sel = rs.first + row.index; input.forceActiveFocus(); }
                onDoubleClicked: rs.enter("", row.modelData)
            }
        }
    }
}
