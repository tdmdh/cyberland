// Dead Drop: an offline scratchpad for secrets -- tokens, recovery codes,
// half-thoughts -- encrypted at rest with a passphrase.
//
// The vault is one gpg file (AES256, symmetric), rewritten whole on every
// save. The passphrase only ever travels over gpg's stdin, never argv, and
// --no-symkey-cache keeps gpg-agent from remembering it. In the open vault
// a note is struck through until you hold it; the app locks itself after
// three idle minutes, or one minute after it loses focus.
//
// ponytail: plaintext lives in this process's memory while the vault is
// open, and JS strings cannot be scrubbed -- locking drops them to the GC.
import QtQuick
import QtQuick.Window
import Quickshell
import Quickshell.Io
import "./common"

Window {
    id: win
    width: 1100
    height: 760
    visible: true
    title: "Dead Drop"
    color: "transparent"

    // QS_DEADDROP_VAULT is for the selftest's throwaway vault.
    readonly property string vault: Quickshell.env("QS_DEADDROP_VAULT")
                                    || Quickshell.env("HOME") + "/.local/share/deaddrop/vault.gpg"
    readonly property bool selftest: Qt.application.arguments.indexOf("--selftest") >= 0

    property string mode: "probe"       // probe | new | locked | open
    property string pass: ""
    property var    notes: []           // [{ title, body, t }]
    property int    sel: -1
    property string msg: ""
    property bool   msgBad: false
    property bool   busy: false
    property bool   revealed: false     // hold-to-read
    property bool   editing: false

    readonly property var note: win.sel >= 0 && win.sel < win.notes.length ? win.notes[win.sel] : null

    function say(text, bad) { win.msg = text; win.msgBad = !!bad; }

    Process {
        running: true
        command: ["test", "-f", win.vault]
        onExited: code => win.mode = code === 0 ? "locked" : "new"
    }

    // Diagnostics to /dev/null: the exit code is the whole answer, and a wrong
    // passphrase is an ordinary event here, not an error worth a log line.
    readonly property var gpg: ["gpg", "--batch", "--quiet", "--no-symkey-cache", "--logger-file", "/dev/null",
                                "--pinentry-mode", "loopback", "--passphrase-fd", "0"]

    // ---- open -----------------------------------------------------------
    Process {
        id: dec
        command: win.gpg.concat(["--decrypt", win.vault])
        stdinEnabled: true
        stdout: StdioCollector { id: plain }
        onStarted: { dec.write(win.pass + "\n"); dec.stdinEnabled = false; }
        onExited: code => {
            dec.stdinEnabled = true;
            win.busy = false;
            let v = null;
            if (code === 0) { try { v = JSON.parse(plain.text); } catch (e) {} }
            if (!v || !Array.isArray(v.notes)) {
                win.pass = "";
                win.say(code === 0 ? "VAULT UNREADABLE" : "WRONG PASSPHRASE", true);
                return;
            }
            win.notes = v.notes;
            win.sel = v.notes.length ? 0 : -1;
            win.mode = "open";
            win.say("", false);
            win.poke();
        }
    }
    function unlock(p) {
        if (p === "" || win.busy) return;
        win.pass = p;
        win.busy = true;
        win.say("DECRYPTING", false);
        dec.running = true;
    }

    // ---- save -----------------------------------------------------------
    // Written beside the vault, then renamed over it: a failed or killed
    // save leaves the last good vault, never half of one.
    Process {
        id: enc
        command: ["sh", "-c",
            'v=$1; shift; umask 077 && mkdir -p "$(dirname "$v")" && "$@" && mv -f "$v.tmp" "$v"',
            "sh", win.vault].concat(win.gpg).concat(["--yes", "--symmetric", "--cipher-algo", "AES256", "-o", win.vault + ".tmp"])
        stdinEnabled: true
        onStarted: {
            enc.write(win.payload);
            win.payload = "";
            enc.stdinEnabled = false;
        }
        onExited: code => {
            enc.stdinEnabled = true;
            if (code !== 0) win.say("SAVE FAILED — NOTHING WRITTEN", true);
            else if (win.mode === "new") { win.mode = "open"; win.say("", false); }
            if (win.queued !== "") { win.payload = win.queued; win.queued = ""; enc.running = true; }
        }
    }
    // Taken when the save is asked for, not when gpg starts: a lock right
    // after an edit clears pass and notes before gpg is even up.
    property string payload: ""
    property string queued: ""
    function save() {
        const p = win.pass + "\n" + JSON.stringify({ notes: win.notes });
        if (enc.running) win.queued = p;
        else { win.payload = p; enc.running = true; }
    }
    Timer { id: saveSoon; interval: 800; onTriggered: win.save() }

    function create(p, again) {
        if (p.length < 8) return win.say("AT LEAST 8 CHARACTERS", true);
        if (p !== again) return win.say("THE TWO DO NOT MATCH", true);
        win.pass = p;
        win.notes = [];
        win.sel = -1;
        win.save();
        win.poke();
    }

    // ---- notes ----------------------------------------------------------
    function edit(field, value) {
        if (!win.note || win.note[field] === value) return;
        const list = win.notes.slice();
        list[win.sel] = Object.assign({}, win.note, { [field]: value, t: Date.now() });
        win.notes = list;
        saveSoon.restart();
    }
    function add() {
        win.notes = [{ title: "", body: "", t: Date.now() }].concat(win.notes);
        win.sel = 0;
        win.editing = true;
        titleField.focusInput();
        win.save();
    }
    property bool armed: false
    function remove() {
        if (!win.note) return;
        if (!win.armed) { win.armed = true; disarm.restart(); return; }
        win.armed = false;
        win.notes = win.notes.filter((n, i) => i !== win.sel);
        win.sel = Math.min(win.sel, win.notes.length - 1);
        win.save();
    }
    Timer { id: disarm; interval: 3000; onTriggered: win.armed = false }

    // To the clipboard as sensitive, so cliphist never keeps it, and cleared
    // after 30s unless something else was copied since. Over stdin: argv is
    // readable by every process of this user.
    Process {
        id: copier
        command: ["sh", "-c", 'd=$(cat); printf %s "$d" | wl-copy --sensitive; sleep 30; '
                            + '[ "$(wl-paste -n 2>/dev/null)" = "$d" ] && wl-copy --clear']
        stdinEnabled: true
        onStarted: { copier.write(win.copying); win.copying = ""; copier.stdinEnabled = false; }
        onExited: copier.stdinEnabled = true
    }
    property string copying: ""
    function copy() {
        if (!win.note || win.note.body === "") return;
        copier.running = false;
        win.copying = win.note.body;
        copier.running = true;
        win.say("COPIED — CLEARS IN 30S, NEVER IN HISTORY", false);
    }

    // ---- reading -----------------------------------------------------------
    // Held: the scan runs down the note (instantly with motion off).
    // Released, or the window left: the veil drops back at once.
    property real developed: 0
    NumberAnimation { id: developing; target: win; property: "developed"; from: 0; to: 1; duration: Theme.morphMs * 2; easing.type: Easing.InOutQuad }
    function develop(on) {
        developing.stop();
        win.revealed = on;
        if (on) developing.start(); else win.developed = 0;
    }

    // ---- the conduit's language --------------------------------------------
    //   new | edit | copy | delete (twice) | lock
    //   anything else: the first note whose title starts with it
    function exec(line) {
        const s = line.trim().toLowerCase();
        if (s === "" || win.mode !== "open") return;
        if (s === "new") return win.add();
        if (s === "edit") { if (win.note) win.editing = !win.editing; return; }
        if (s === "copy") return win.copy();
        if (s === "delete") return win.remove();
        if (s === "lock") return win.lock();
        const i = win.notes.findIndex(n => (n.title || "").toLowerCase().startsWith(s));
        if (i >= 0) { win.sel = i; win.editing = false; win.develop(false); }
        else win.say("NO NOTE CALLED " + s.toUpperCase(), true);
    }

    // The vault's size on disk: all a locked vault shows of itself.
    property int cipherBytes: 0
    function bytes(n) { return n >= 1024 ? (n / 1024).toFixed(1) + " KB" : n + " B"; }
    Process {
        id: sizer
        command: ["sh", "-c", 'stat -c %s "$1" 2>/dev/null || echo 0', "sh", win.vault]   // no vault yet: 0
        stdout: StdioCollector { onStreamFinished: win.cipherBytes = parseInt(text) || 0 }
    }
    onModeChanged: sizer.running = true
    Connections { target: enc; function onExited() { sizer.running = true; } }

    function lock() {
        if (win.mode !== "open") return;
        if (saveSoon.running) { saveSoon.stop(); win.save(); }
        win.notes = [];
        win.pass = "";
        win.sel = -1;
        win.develop(false);
        win.editing = false;
        win.mode = "locked";
        win.say("LOCKED", false);
    }

    // ---- auto-lock --------------------------------------------------------
    // Every sign of life restarts the idle clock; the ruler counts down to
    // whichever lock comes first.
    property double lastAct: Date.now()
    property double awayAt: 0
    property double tick: Date.now()
    function poke() { idle.restart(); win.lastAct = Date.now(); }
    readonly property real lockIn: Math.max(0, Math.min(idle.interval - (win.tick - win.lastAct),
                                                        away.running ? away.interval - (win.tick - win.awayAt) : Infinity))
    function clock(ms) { const s = Math.ceil(ms / 1000); return Math.floor(s / 60) + ":" + ("0" + s % 60).slice(-2); }
    Timer { interval: 1000; repeat: true; running: win.mode === "open"; onTriggered: win.tick = Date.now() }
    Timer { id: idle; interval: 180000; running: win.mode === "open"; onTriggered: win.lock() }
    Timer { id: away; interval: 60000; onTriggered: win.lock() }
    onActiveChanged: {
        if (win.active) away.stop();
        else if (win.mode === "open") { away.restart(); win.awayAt = Date.now(); win.develop(false); }
    }

    // Orders from anywhere: hypr/bin/qs-do drop <order>
    Remote {
        app: "deaddrop"
        ready: win.mode !== "probe"
        // `lock` from anywhere stays quiet; anything else wants the vault open in front of you.
        onCommand: line => { win.exec(line); if (line.trim().toLowerCase() !== "lock") raise(); }
    }

    Shortcut { sequence: "Ctrl+L"; onActivated: win.lock() }
    Shortcut { sequence: "Ctrl+N"; enabled: win.mode === "open"; onActivated: win.add() }
    Shortcut { sequence: "F2"; enabled: win.note !== null; onActivated: win.editing = !win.editing }

    // ---- drawing ----------------------------------------------------------
    // On the Signal Field direction (see depot/Main.qml): the field is the
    // vault -- ciphertext while locked, every note as a redaction bar the
    // length of its body while open -- and the lens is the selected note,
    // which develops line by line under a scanline while held and closes at
    // once on release. The conduit only exists while the vault is open: a
    // passphrase never goes anywhere near it.
    // Modern Cyber: the slab; Hyprland rounds the window to Theme.radius (rules.lua).
    Rectangle { anchors.fill: parent; radius: Theme.radius; color: Theme.modern ? Theme.slab : Theme.card }

    // Any input in the window counts as not idle.
    HoverHandler { onPointChanged: win.poke() }
    TapHandler { gesturePolicy: TapHandler.DragThreshold; onPressedChanged: win.poke() }

    // Typing on the field is an order.
    Item {
        id: keys
        focus: win.mode === "open"
        Keys.onPressed: event => {
            if (win.mode === "open" && event.text.length === 1 && event.text >= " " && !(event.modifiers & Qt.ControlModifier)) {
                conduit.text += event.text;
                conduit.focusInput();
                event.accepted = true;
            }
        }
    }

    EdgeRuler {
        id: ruler
        width: parent.width
        cells: [
            ["VAULT", win.mode === "open" ? "OPEN" : win.mode === "new" ? "NONE YET" : "LOCKED"],
            ["CIPHER", "AES256"],
            ["NOTES", win.mode === "open" ? "" + win.notes.length : "--"],
            ["AT REST", win.cipherBytes > 0 ? win.bytes(win.cipherBytes) : "--"]
        ]
        readout: win.mode === "open" ? "LOCKS IN " + win.clock(win.lockIn) : win.vault.replace(Quickshell.env("HOME"), "~")
    }

    Item {
        id: body
        anchors { top: ruler.bottom; bottom: win.mode === "open" ? conduit.top : parent.bottom; left: parent.left; right: parent.right }
        readonly property bool wide: win.width >= 1000
        readonly property int fieldW: 380

        // ---- the field: the vault ---------------------------------------------
        VaultField {
            id: field
            x: Theme.gutter
            y: Theme.gutter
            width: body.wide ? body.fieldW : body.width - 2 * Theme.gutter
            height: body.wide ? body.height - 2 * Theme.gutter : Math.round(body.height * 0.34) - Theme.gutter
        }

        // ---- the lens ---------------------------------------------------------
        Item {
            id: lens
            x: body.wide ? field.x + field.width + Theme.gutter : 0
            y: body.wide ? 0 : field.y + field.height + Theme.gutter
            width: body.width - x
            height: body.height - y

            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Theme.accentWash }
                    GradientStop { position: 0.4; color: "transparent" }
                }
            }
            Rectangle { width: body.wide ? 1 : parent.width; height: body.wide ? parent.height : 1; color: Theme.line2 }

            // ---- locked / new ---------------------------------------------
            Column {
                anchors.centerIn: parent
                spacing: Theme.pad
                visible: win.mode === "locked" || win.mode === "new"
                width: Math.min(340, lens.width - 2 * Theme.gutter)

                Tag {
                    anchors.horizontalCenter: parent.horizontalCenter
                    label: win.mode === "new" ? "NEW VAULT" : "VAULT LOCKED"
                    jp: win.mode === "new" ? "新規" : "施錠"
                    size: Theme.szValue
                }
                Text {
                    width: parent.width
                    visible: win.mode === "new"
                    wrapMode: Text.WordWrap
                    horizontalAlignment: Text.AlignHCenter
                    text: "CHOOSE A PASSPHRASE. IT IS THE ONLY KEY: FORGET IT AND THE VAULT IS GONE."
                    color: Theme.faint
                    font.family: Theme.fontDisplay
                    font.pixelSize: Theme.szMicro
                    font.letterSpacing: Theme.trkLabel
                    font.capitalization: Theme.labelCase
                }
                Field {
                    id: passField
                    width: parent.width
                    echoMode: TextInput.Password
                    placeholder: "PASSPHRASE"
                    onAccepted: win.mode === "new" ? again.focusInput() : win.unlock(passField.text)
                    onTextChanged: win.poke()
                }
                Field {
                    id: again
                    visible: win.mode === "new"
                    width: parent.width
                    echoMode: TextInput.Password
                    placeholder: "AGAIN"
                    onAccepted: win.create(passField.text, again.text)
                }
                Btn {
                    width: parent.width
                    text: win.mode === "new" ? "CREATE" : "UNLOCK"
                    jp: win.mode === "new" ? "作成" : "解錠"
                    active: true
                    enabled: !win.busy
                    onClicked: win.mode === "new" ? win.create(passField.text, again.text) : win.unlock(passField.text)
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: win.msg
                    color: win.msgBad ? Theme.alert : Theme.dim
                    font.family: Theme.fontDisplay
                    font.pixelSize: Theme.szMicro
                    font.letterSpacing: Theme.trkLabel
                    font.capitalization: Theme.labelCase
                }
                // Clear the fields on every way in and out of this screen.
                onVisibleChanged: { passField.text = ""; again.text = ""; if (visible) passField.focusInput(); }
            }

            // ---- one note ---------------------------------------------------
            Item {
                id: pane
                anchors { fill: parent; margins: Theme.gutter }
                visible: win.mode === "open" && win.note !== null

                Field {
                    id: titleField
                    anchors { left: parent.left; right: actions.left; rightMargin: Theme.pad }
                    placeholder: "TITLE"
                    pixelSize: Theme.szValue
                    text: win.note ? win.note.title : ""
                    onTextChanged: { win.edit("title", text); win.poke(); }
                }
                Row {
                    id: actions
                    anchors.right: parent.right
                    spacing: Theme.gap
                    Btn { text: win.editing ? "DONE" : "EDIT"; active: win.editing; onClicked: win.editing = !win.editing }
                    Btn { text: "COPY"; onClicked: win.copy() }
                }

                // Hazard tape only while a delete waits for its second order.
                HazardTape {
                    id: tape
                    anchors { top: titleField.bottom; topMargin: Theme.gap + 2; left: parent.left; right: parent.right }
                    height: win.armed ? 4 : 0
                    visible: win.armed
                    stripeWidth: 3; gap: 3
                }

                Rectangle {
                    id: bodyBox
                    anchors { top: tape.bottom; topMargin: Theme.pad - (win.armed ? 0 : Theme.gap + 2); left: parent.left; right: parent.right
                              bottom: status.top; bottomMargin: Theme.pad }
                    // Modern Cyber: the note is typed here: a sunken well, lit with focus.
                    radius: Theme.ctlRadius
                    color: Theme.modern ? Theme.sunken : Theme.socket
                    border.width: Theme.modern ? (body2.activeFocus ? 1 : 0) : 1
                    border.color: body2.activeFocus ? Theme.accentEdge : Theme.edge
                    Glow { edge: true; radius: bodyBox.radius; on: body2.activeFocus; spread: 12 }
                    clip: true

                    Flickable {
                        id: bodyFlick
                        anchors.fill: parent
                        anchors.margins: Theme.pad
                        contentHeight: body2.implicitHeight
                        boundsBehavior: Flickable.StopAtBounds
                        // Not merely covered: not drawn at all until read.
                        visible: win.editing || win.revealed
                        TextEdit {
                            id: body2
                            width: bodyFlick.width
                            wrapMode: TextEdit.WrapAnywhere
                            readOnly: !win.editing
                            selectByMouse: win.editing
                            textFormat: TextEdit.PlainText
                            color: Theme.text
                            selectionColor: Theme.accentDim
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.szBody
                            text: win.note ? win.note.body : ""
                            onTextChanged: { if (win.editing) win.edit("body", text); win.poke(); }
                        }
                    }

                    // ---- the redaction, and the scan that develops it -----
                    // The veil covers everything below the scanline; holding
                    // runs the line down, releasing drops the veil back at once.
                    Item {
                        id: veil
                        visible: !win.editing
                        y: bodyBox.height * win.developed
                        width: parent.width
                        height: parent.height - y
                        clip: true
                        Rectangle { anchors.fill: parent; radius: Theme.ctlRadius; color: Theme.modern ? Theme.sunken : Theme.socket }
                        Column {
                            y: Theme.pad - veil.y
                            x: Theme.pad
                            width: bodyBox.width - 2 * Theme.pad
                            spacing: 10
                            Repeater {
                                // One bar per line of the note, so its shape
                                // shows and its content does not.
                                model: win.note ? Math.min(40, win.note.body.split("\n").length) : 0
                                Rectangle {
                                    required property int index
                                    readonly property string line: win.note ? (win.note.body.split("\n")[index] || "") : ""
                                    width: Math.max(24, Math.min(parent.width, line.length * 8))
                                    height: 10
                                    // Modern Cyber: skeleton lines, not censor bars.
                                    radius: Theme.modern ? 5 : 0
                                    color: Theme.modern ? Theme.raisedHi : "black"
                                    border.width: Theme.modern ? 0 : 1
                                    border.color: Theme.edge
                                }
                            }
                        }
                        Text {
                            anchors.centerIn: parent
                            visible: win.developed === 0
                            text: win.note && win.note.body === "" ? "EMPTY  —  F2 TO WRITE" : "HOLD TO DEVELOP"
                            color: Theme.text
                            font.family: Theme.fontDisplay
                            font.pixelSize: Theme.szBody
                            font.letterSpacing: Theme.trkWide
                            font.capitalization: Theme.labelCase
                        }
                    }
                    Rectangle {      // the scanline
                        visible: win.revealed && win.developed > 0 && win.developed < 1
                        y: veil.y - height
                        width: parent.width
                        height: 18
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: "transparent" }
                            GradientStop { position: 1.0; color: Theme.accentWash }
                        }
                        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 2; color: Theme.accent }
                    }
                    MouseArea {
                        anchors.fill: parent
                        enabled: !win.editing
                        cursorShape: Qt.PointingHandCursor
                        onPressed: win.develop(true)
                        onReleased: win.develop(false)
                        onCanceled: win.develop(false)
                    }
                }

                Text {
                    id: status
                    anchors.bottom: parent.bottom
                    width: parent.width
                    elide: Text.ElideMiddle
                    text: win.msg !== "" ? win.msg
                        : enc.running ? "SAVING" : win.notes.length + " NOTES  ·  " + win.vault.replace(Quickshell.env("HOME"), "~")
                    color: win.msgBad ? Theme.alert : Theme.dim
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.szMicro
                }
            }

            Text {
                anchors.centerIn: parent
                visible: win.mode === "open" && win.note === null
                text: "NO NOTES  —  TYPE NEW"
                color: Theme.faint
                font.family: Theme.fontDisplay
                font.pixelSize: Theme.szBody
                font.letterSpacing: Theme.trkWide
                font.capitalization: Theme.labelCase
            }
        }
    }

    Conduit {
        id: conduit
        visible: win.mode === "open"
        // Modern Cyber: a thin bar Theme.barInset inside the window.
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: Theme.modern ? Theme.barInset : 0 }
        placeholder: "A VERB, OR A NOTE'S TITLE TO OPEN IT"
        verbs: [
            { key: "new", label: "" },
            { key: "edit", label: "", active: win.editing },
            { key: "copy", label: "30s" },
            { key: "delete", label: win.armed ? "again to confirm" : "", active: win.armed },
            { key: "lock", label: "" }
        ]
        status: "HOLD A NOTE TO READ    F2  EDIT    CTRL+L  LOCK"
        tail: win.msg !== "" ? win.msg : "locks after 3 min idle, or 1 min unfocused"
        tailColor: win.msgBad ? Theme.alert : Theme.dim
        onCommand: line => { win.exec(line); if (!win.editing) keys.forceActiveFocus(); }
        onVerb: key => { win.exec(key); if (!win.editing) keys.forceActiveFocus(); }
        onCleared: keys.forceActiveFocus()
    }
    Timer { interval: 4000; running: win.msg !== "" && win.mode === "open"; onTriggered: win.say("", false) }

    // `qs-deaddrop --selftest` (apphost/selftest.sh). With QS_DEADDROP_VAULT
    // naming a throwaway vault it runs the whole round trip through the real
    // functions: create, write a note, lock, refuse a wrong passphrase, open,
    // read the note back. Without it, it only loads -- it never touches the
    // real vault. Any output fails the selftest.
    property int stage: 0
    readonly property bool roundTrip: win.selftest && Quickshell.env("QS_DEADDROP_VAULT") !== undefined
    readonly property bool saving: enc.running || win.payload !== "" || win.queued !== ""
    Timer {
        running: win.selftest
        interval: 150
        repeat: true
        property int ticks: 0
        onTriggered: {
            if (!win.roundTrip) { Qt.quit(); return; }
            if (++ticks > 150) { console.error("selftest: round trip stuck at stage", win.stage, win.mode, win.msg); Qt.quit(); return; }
            const pw = "selftest passphrase";
            switch (win.stage) {
            case 0: if (win.mode !== "new") return;
                    win.create(pw, pw); break;
            case 1: if (win.mode !== "open" || win.saving) return;
                    win.add(); win.edit("title", "probe"); win.edit("body", "s3cret\nline 2");
                    saveSoon.stop(); win.save(); break;
            case 2: if (win.saving) return;
                    win.lock(); win.unlock("wrong passphrase"); break;
            case 3: if (win.busy) return;
                    if (win.mode !== "locked" || win.msg !== "WRONG PASSPHRASE") console.error("selftest: a wrong passphrase was not refused");
                    win.unlock(pw); break;
            case 4: if (win.busy) return;
                    if (win.mode !== "open" || win.notes.length !== 1 || win.notes[0].title !== "probe"
                        || win.notes[0].body !== "s3cret\nline 2")
                        console.error("selftest: the note did not survive lock and unlock:", JSON.stringify(win.notes));
                    Qt.quit(); return;
            }
            win.stage++;
        }
    }
}
