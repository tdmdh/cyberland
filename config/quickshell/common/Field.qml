// A single-line text input in a socket. Dead Drop and qs-chat share it; the
// deck still hand-rolls its own in eight views.
import QtQuick
import "."

Rectangle {
    id: f

    property alias text: input.text
    property alias echoMode: input.echoMode
    property string placeholder: ""
    property int    pixelSize: Theme.szBody
    signal accepted()
    signal editingFinished()    // Enter, or focus leaving: a setting commits

    implicitWidth: 320
    implicitHeight: 30
    // Modern Cyber: a sunken well (you type into it), its edge lit only while
    // it has focus.
    color: Theme.modern ? Theme.sunken : Theme.socket
    radius: Theme.ctlRadius
    border.width: Theme.modern ? (input.activeFocus ? 1 : 0) : 1
    border.color: input.activeFocus ? Theme.accentEdge : Theme.edge
    Behavior on border.color { ColorAnimation { duration: Theme.easeFastMs } }

    function focusInput() { input.forceActiveFocus(); }

    Glow { edge: true; radius: f.radius; on: input.activeFocus; spread: 12 }


    TextInput {
        id: input
        anchors.fill: parent
        anchors.leftMargin: Theme.pad
        anchors.rightMargin: Theme.pad
        verticalAlignment: TextInput.AlignVCenter
        clip: true
        color: Theme.text
        selectionColor: Theme.accentDim
        selectedTextColor: Theme.text
        font.family: Theme.fontMono
        font.pixelSize: f.pixelSize
        passwordCharacter: "■"
        onAccepted: f.accepted()
        onEditingFinished: f.editingFinished()
    }
    Text {
        anchors.fill: input
        verticalAlignment: Text.AlignVCenter
        visible: input.text === "" && f.placeholder !== ""
        text: f.placeholder
        color: Theme.faint
        font.family: Theme.fontDisplay
        font.pixelSize: Theme.szMicro
        font.letterSpacing: Theme.trkLabel
        font.capitalization: Theme.labelCase
    }
}
