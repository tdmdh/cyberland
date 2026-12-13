import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import "./common"

Item {
    id: view
    anchors.fill: parent

    readonly property string panelTitle: "CYBERPAD"
    readonly property string panelJp: "電脳卓"
    readonly property string panelHint: "CTRL+S SAVE  •  CTRL+ENTER RUN  •  CTRL+SPACE DISPATCH AGENT  •  CTRL+Y COPY  •  ESC CLOSE"
    readonly property int panelWidth: Theme.panelS
    readonly property int panelHeight: 400
    readonly property string placement: "center"

    signal closeRequested()

    property string buffer: ""
    property bool saved: true
    property bool copied: false
    property bool armedWipe: false
    property bool dispatched: false

    readonly property int lineCount: buffer.split("\n").length
    readonly property int charCount: buffer.length
    readonly property int wordCount: {
        const trimmed = buffer.trim();
        return trimmed === "" ? 0 : trimmed.split(/\s+/).length;
    }

    function onActivated(): void {
        editor.forceActiveFocus();
    }

    function save(): void {
        store.setText(view.buffer);
        view.saved = true;
    }

    function copyAll(): void {
        Quickshell.execDetached(["sh", "-c", "printf '%s' \"$1\" | wl-copy", "sh", view.buffer]);
        view.copied = true;
        copiedTimer.restart();
    }

    Timer {
        id: copiedTimer
        interval: 1800
        onTriggered: view.copied = false
    }

    function wipe(): void {
        if (!view.armedWipe) {
            view.armedWipe = true;
            wipeArmTimer.restart();
            return;
        }
        view.buffer = "";
        editor.text = "";
        view.save();
        view.armedWipe = false;
    }

    Timer {
        id: wipeArmTimer
        interval: 3000
        onTriggered: view.armedWipe = false
    }

    function execTerminal(): void {
        // The buffer in its own bash, so an `exit` in it still reaches the prompt.
        Prefs.terminal(["bash", "-c",
            'bash -c "$1"; echo; read -n 1 -s -r -p "[CYBERPAD] Process finished. Press any key to exit..."',
            "bash", view.buffer]);
    }

    function dispatchAgent(): void {
        const sel = editor.selectedText;
        const textToDispatch = (sel && sel.trim().length > 0) ? sel : view.buffer;
        if (!textToDispatch || textToDispatch.trim() === "") return;

        const binPath = Quickshell.env("HOME") + "/.config/hypr/bin/agent-dispatch";
        Quickshell.execDetached([binPath, textToDispatch]);
        view.dispatched = true;
        dispatchedTimer.restart();
    }

    Timer {
        id: dispatchedTimer
        interval: 2000
        onTriggered: view.dispatched = false
    }

    function handleKey(event): void {
        if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_S) {
            view.save();
            event.accepted = true;
        } else if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_Y) {
            view.copyAll();
            event.accepted = true;
        } else if ((event.modifiers & Qt.ControlModifier) && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)) {
            view.execTerminal();
            event.accepted = true;
        } else if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_Space) {
            view.dispatchAgent();
            event.accepted = true;
        }
    }

    // Dynamic Header Component
    property Component headerComponent: Component {
        Row {
            spacing: 8
            DynamicPill {
                label: "LINES"
                jp: "行数"
                value: ("00" + view.lineCount).slice(-3)
                subValue: view.saved ? "SAVED" : "DIRTY"
                tint: view.saved ? Theme.accent : Theme.warn
            }

            // Dispatched status pill with Theme.accent pulse
            Rectangle {
                id: dispatchStatusPill
                visible: view.dispatched
                height: 22
                anchors.verticalCenter: parent.verticalCenter
                implicitWidth: dispatchStatusRow.implicitWidth + 16
                color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16)
                border.width: Theme.modern ? 0 : 1
                border.color: Theme.accent
                radius: Theme.modern ? height / 2 : 0
                Glow { radius: dispatchStatusPill.radius; strength: 0.35 }

                SequentialAnimation on opacity {
                    running: view.dispatched
                    loops: Animation.Infinite
                    NumberAnimation { to: 0.35; duration: 450; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 1.0; duration: 450; easing.type: Easing.InOutSine }
                }

                Row {
                    id: dispatchStatusRow
                    anchors.centerIn: parent
                    spacing: 6

                    Rectangle {
                        width: 5; height: 5; radius: Theme.modern ? 2.5 : 0
                        color: Theme.accent
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        text: "DISPATCHED"
                        color: Theme.accent
                        font.family: Theme.fontDisplay
                        font.pixelSize: Theme.szMicro
                        font.weight: Font.Bold
                        font.letterSpacing: Theme.trkLabel
                        font.capitalization: Theme.labelCase
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        visible: Theme.showJP
                        text: "送信済"
                        font.family: Theme.fontJP
                        font.pixelSize: Theme.szMicro
                        color: Theme.accent
                        opacity: Theme.opacityJP
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }

            Btn {
                text: view.dispatched ? "DISPATCHED" : "AGENT"
                jp: "送信"
                active: view.dispatched
                tint: Theme.accent
                implicitHeight: 22
                onClicked: view.dispatchAgent()
            }
            Btn {
                text: view.copied ? "COPIED" : "COPY"
                jp: "複製"
                active: view.copied
                tint: Theme.accent
                implicitHeight: 22
                onClicked: view.copyAll()
            }
            Btn {
                text: "RUN"
                jp: "実行"
                tint: Theme.accent
                implicitHeight: 22
                onClicked: view.execTerminal()
            }
            Btn {
                text: view.armedWipe ? "CONFIRM" : "CLEAR"
                jp: "消去"
                active: view.armedWipe
                tint: Theme.alert
                implicitHeight: 22
                onClicked: view.wipe()
            }
        }
    }

    // File Store
    FileView {
        id: store
        path: Quickshell.env("HOME") + "/.local/share/hypr/scratchpad.md"
        watchChanges: true
        atomicWrites: true
        onFileChanged: reload()
        onLoaded: {
            const content = text();
            if (content !== view.buffer) {
                view.buffer = content;
                if (editor.text !== content) editor.text = content;
                view.saved = true;
            }
        }
        onLoadFailed: view.buffer = ""
    }

    Timer {
        id: autoSaveTimer
        interval: 600
        repeat: false
        onTriggered: view.save()
    }

    Component.onCompleted: {
        Quickshell.execDetached(["sh", "-c",
            'mkdir -p "$(dirname "$1")"; [ -f "$1" ] || printf "# CYBERPAD // 電脳卓\n\n- Ephemeral cyberdeck scratchpad\n- Auto-persists to ~/.local/share/hypr/scratchpad.md\n" > "$1"',
            "sh", store.path]);
    }

    // Editor Canvas. Modern Cyber: you type here, so it is a sunken well; the
    // warn edge stays while there is unsaved text, because that is data.
    Rectangle {
        anchors.fill: parent
        radius: Theme.ctlRadius
        color: Theme.modern ? Theme.sunken : Theme.card
        border.width: Theme.modern && view.saved ? 0 : 1
        border.color: view.saved ? Theme.edge : Theme.warn
        clip: true

        ScrollView {
            id: scrollArea
            anchors.fill: parent
            anchors.margins: 10
            clip: true

            TextArea {
                id: editor
                width: scrollArea.width
                text: view.buffer
                placeholderText: "// Enter code, prompts, notes, or shell commands here..."
                placeholderTextColor: Theme.faint
                color: Theme.text
                font.family: Theme.fontMono
                font.pixelSize: Theme.szBody
                wrapMode: TextEdit.Wrap
                selectByMouse: true
                background: null
                selectedTextColor: "#ffffff"
                selectionColor: Theme.accent

                Keys.onEscapePressed: event => {
                    view.closeRequested();
                    event.accepted = true;
                }

                Keys.onPressed: event => {
                    if ((event.modifiers & Qt.ControlModifier) &&
                        (event.key === Qt.Key_S ||
                         event.key === Qt.Key_Y ||
                         event.key === Qt.Key_Return ||
                         event.key === Qt.Key_Enter ||
                         event.key === Qt.Key_Space)) {
                        view.handleKey(event);
                    }
                }

                onTextChanged: {
                    if (view.buffer !== text) {
                        view.buffer = text;
                        view.saved = false;
                        autoSaveTimer.restart();
                    }
                }
            }
        }

        // Dispatched HUD overlay badge
        Rectangle {
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.margins: 10
            visible: view.dispatched
            height: 24
            implicitWidth: dispatchedHudRow.implicitWidth + 18
            color: Qt.rgba(Theme.layer1.r, Theme.layer1.g, Theme.layer1.b, 0.90)
            border.width: Theme.modern ? 0 : 1
            border.color: Theme.accent
            radius: Theme.modern ? height / 2 : 0
            z: 10
            Glow { radius: parent.radius; strength: 0.35 }

            SequentialAnimation on opacity {
                running: view.dispatched
                loops: Animation.Infinite
                NumberAnimation { to: 0.4; duration: 400; easing.type: Easing.InOutQuad }
                NumberAnimation { to: 1.0; duration: 400; easing.type: Easing.InOutQuad }
            }

            Row {
                id: dispatchedHudRow
                anchors.centerIn: parent
                spacing: 6

                Rectangle {
                    width: 6; height: 6; radius: Theme.modern ? 3 : 0
                    color: Theme.accent
                    anchors.verticalCenter: parent.verticalCenter
                }

                Text {
                    text: "DISPATCHED TO AGENT"
                    color: Theme.accent
                    font.family: Theme.fontDisplay
                    font.pixelSize: Theme.szMicro
                    font.weight: Font.Bold
                    font.letterSpacing: Theme.trkLabel
                    font.capitalization: Theme.labelCase
                    anchors.verticalCenter: parent.verticalCenter
                }

                Text {
                    visible: Theme.showJP
                    text: "送信済"
                    font.family: Theme.fontJP
                    font.pixelSize: Theme.szMicro
                    color: Theme.accent
                    opacity: Theme.opacityJP
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }
    }
}
