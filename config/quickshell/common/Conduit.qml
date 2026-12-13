// The conduit: one command line on an app's bottom edge, in place of a page
// rail and a footer of key hints. Empty, it lists its verbs; while a job runs
// its tail line is the log. Depot is the first app on it (see the Signal
// Field direction); the app parses what is typed, this only carries it.
//
//   verbs: [{ key, label, active, inert }]   key is what gets typed (or clicked);
//                                             an inert verb is only read
//   typing: false   verbs only, no line to type in (a panel with nothing to order)
//
// Modern Cyber makes it the Cyber Search bar: one thin line, the prompt and
// what you type on the left, the verbs on the right; the tail, when there is
// one, under it. Its host insets it Theme.barInset, so its corner is the
// slab's radius less that.
import QtQuick
import QtQuick.Effects
import "."

Rectangle {
    id: cd

    property var    verbs: []
    property string status: ""          // right of the prompt
    property string tail: ""            // one line under the verbs
    property color  tailColor: Theme.dim
    property string placeholder: "TYPE A VERB"
    property alias  text: input.text
    property bool   typing: true
    property alias  inputFocus: input.activeFocus

    signal command(string line)          // Enter
    signal verb(string key)              // a verb was clicked
    signal cleared()                     // Esc on an empty line

    function focusInput() { input.forceActiveFocus(); }
    function blurInput() { input.focus = false; }

    implicitHeight: Theme.modern ? col.implicitHeight : col.implicitHeight + 2 * Theme.pad
    color: Theme.modern ? Theme.sunken : Theme.cardDark
    radius: Theme.inner(Theme.radius, Theme.barInset)
    Glow { edge: true; radius: cd.radius; on: input.activeFocus; spread: 12 }

    Rectangle {
        visible: !Theme.modern
        width: parent.width; height: 1
        color: input.activeFocus ? Theme.accentEdge : Theme.line2
    }

    // A verb: its key, then what it does. Clickable unless inert. (An inline
    // component cannot see `cd`, so a click goes out as `picked`.)
    component Verb: Item {
        id: v
        required property var modelData
        signal picked(string key)
        width: vr.implicitWidth
        height: vr.implicitHeight
        readonly property int size: Theme.modern ? Theme.szMicro : Theme.szBody
        Row {
            id: vr
            spacing: 6
            Text {
                visible: text !== ""
                text: v.modelData.key
                color: v.modelData.active || vm.containsMouse ? Theme.accent : Theme.text
                font.family: Theme.fontMono
                font.pixelSize: v.size
                font.weight: Font.Bold
                font.capitalization: Theme.labelCase
                Behavior on color { ColorAnimation { duration: Theme.easeFastMs } }
            }
            Text {
                text: v.modelData.label || ""
                color: Theme.dim
                font.family: Theme.fontMono
                font.pixelSize: v.size
                font.capitalization: Theme.labelCase
            }
        }
        MouseArea {
            id: vm
            anchors.fill: parent
            enabled: !v.modelData.inert
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: v.picked(v.modelData.key)
        }
    }

    Column {
        id: col
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: Theme.modern ? 0 : Theme.pad
                  leftMargin: Theme.modern ? 10 : Theme.pad; rightMargin: Theme.modern ? 12 : Theme.pad }
        spacing: Theme.modern ? 0 : Theme.gap + 2

        Item {
            width: parent.width
            height: Theme.modern ? 28 : 22
            visible: cd.typing || Theme.modern
            Text {
                id: caret
                visible: cd.typing
                anchors.verticalCenter: parent.verticalCenter
                text: "▸"
                color: Theme.accent
                font.family: Theme.fontMono
                font.pixelSize: Theme.szValue
                // Modern Cyber: the prompt is always live, so it is always lit.
                layer.enabled: Theme.modern
                layer.effect: MultiEffect {
                    shadowEnabled: true
                    shadowColor: Theme.accent
                    shadowBlur: 0.7
                    shadowHorizontalOffset: 0
                    shadowVerticalOffset: 0
                    blurMax: 12
                }
            }
            TextInput {
                id: input
                visible: cd.typing
                anchors { left: caret.right; leftMargin: Theme.modern ? 8 : Theme.pad; right: statusText.left; rightMargin: Theme.gutter
                          verticalCenter: parent.verticalCenter }
                clip: true
                color: Theme.text
                selectionColor: Theme.accentDim
                selectedTextColor: Theme.text
                font.family: Theme.fontMono
                font.pixelSize: Theme.szValue
                onAccepted: { const l = input.text; input.text = ""; if (l.trim() !== "") Sfx.play("order"); cd.command(l); }
                Keys.onEscapePressed: { if (input.text !== "") input.text = ""; else { input.focus = false; cd.cleared(); } }
            }
            Text {
                anchors { left: input.left; verticalCenter: parent.verticalCenter }
                visible: cd.typing && input.text === ""
                text: cd.placeholder
                color: Theme.faint
                font.family: Theme.fontDisplay
                font.pixelSize: Theme.szMicro
                font.letterSpacing: Theme.trkLabel
                font.capitalization: Theme.labelCase
            }
            Text {
                id: statusText
                anchors { right: Theme.modern ? verbRow.left : parent.right; rightMargin: Theme.modern && text !== "" ? Theme.gutter : 0
                          verticalCenter: parent.verticalCenter }
                text: cd.status
                color: Theme.dim
                font.family: Theme.fontDisplay
                font.pixelSize: Theme.szMicro
                font.letterSpacing: Theme.trkLabel
                font.capitalization: Theme.labelCase
            }
            // Modern Cyber: the verbs on the line itself, at its right edge.
            Row {
                id: verbRow
                visible: Theme.modern
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: Theme.pad
                Repeater { model: Theme.modern ? cd.verbs : []; Verb { onPicked: key => cd.verb(key) } }
            }
        }

        Flow {
            visible: !Theme.modern
            width: parent.width
            spacing: Theme.pad
            Repeater { model: Theme.modern ? [] : cd.verbs; Verb { onPicked: key => cd.verb(key) } }
        }

        Text {
            width: parent.width
            visible: cd.tail !== ""
            bottomPadding: Theme.modern ? 8 : 0
            elide: Text.ElideRight
            text: cd.tail
            color: cd.tailColor
            font.family: Theme.fontMono
            font.pixelSize: Theme.szMicro
        }
    }
}
