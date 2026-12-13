// A panel's chassis, in the apps' Signal Field grammar: a ruler on the top
// edge (the title, decrypting on entry, and the view's own readouts), the
// body, and a conduit on the bottom edge. The deck and Panel both draw with it.
//
// No ornament that carries nothing: the laser rim, its sweep, the corner
// brackets and the accent rules are gone. The key hints became the conduit's
// verbs; a verb with one key behind it can be clicked (verb(key)), and
// keyEvent() makes the event a view's handleKey expects.
//
// Children go into the body. `chrome` is the height everything around the
// body takes, for a container sizing itself to its content.
import QtQuick
import QtQuick.Effects
import "."

Item {
    id: ch

    property string title
    property string jp
    property string hint
    property bool   bare: false     // card only; the body fills it
    property bool   dark: false     // nothing dims the desktop behind: use the darker card
    property bool   hazard: false   // a destructive order is armed
    property color  hazardColor: Theme.warn
    property bool   typing: false   // the conduit takes typed orders (the deck)
    property string status: ""      // right of the conduit's prompt
    property string placeholder: "TYPE A PANEL, A VERB, OR AN APP AND AN ORDER"
    // Modern Cyber's corner data mark: what this panel is (`control·01`),
    // with the time after it. Cyber 26 has the ruler instead.
    property string mark: ""
    property int    pad: Theme.modern ? 20 : 22
    property int    gap: 12

    default property alias content: body.data
    property alias headerItems: headerSlot.data
    readonly property alias bodyItem: body
    readonly property real  bodyImplicitHeight: body.implicitHeight
    readonly property int   chrome: ch.bare ? 0 : header.height + footer.height + 2 * ch.gap + 1 + ch.rim   // + the edge margins
    // The conduit's inset: in Modern Cyber it is a bar Theme.barInset inside the slab.
    readonly property int   rim: Theme.modern ? Theme.barInset : 1
    readonly property var   verbs: ch.parse(ch.hint)

    signal backgroundClicked()
    signal verb(string key)
    signal command(string line)
    signal cleared()

    function glitch() { titleText.trigger(); }
    function focusConduit() { footer.focusInput(); }

    // ---- hints -> verbs -------------------------------------------------------
    // "↑ ↓  MOVE  •  ENTER  COPY  •  CTRL+D  DEL", "[D] DIFF", "M  MUTE       ESC  CLOSE".
    // A segment that is not a key and a label (a sentence, a legend) stays
    // whole, read-only. So does a chord: CTRL+W WIPE, SHIFT+ENTER FORCE KILL
    // and the like are the destructive ones, and they stay on the keys.
    readonly property var keyNames: ({
        ESC: Qt.Key_Escape, ENTER: Qt.Key_Return, SPACE: Qt.Key_Space, TAB: Qt.Key_Tab,
        DEL: Qt.Key_Delete, BACKSPACE: Qt.Key_Backspace, HOME: Qt.Key_Home, END: Qt.Key_End
    })
    function parse(hint) {
        const out = [];
        for (const seg of (hint || "").split(/\s*•\s*|\s{4,}/)) {
            const s = seg.trim();
            if (!s) continue;
            let m = /^\[([^\]]+)\]\s+(.+)$/.exec(s) || /^(.+?)\s{2,}(.+)$/.exec(s)
                 || /^((?:CTRL\+|SHIFT\+|ALT\+|⇧)*(?:[A-Z0-9\/]|ESC|ENTER|SPACE|TAB|DEL|F\d{1,2}))\s+(.+)$/.exec(s);
            const key = m ? m[1].trim() : "", label = m ? m[2].trim() : s;
            const e = ch.keyEvent(key);
            out.push({ key: key, label: label, inert: e === null || e.modifiers !== 0 });
        }
        return out;
    }
    // "CTRL+D" -> { key, text, modifiers, accepted }, or null when the key is
    // not one key (arrows, ranges, TYPE, CLICK...).
    function keyEvent(key) {
        let k = (key || "").split(" / ")[0].trim();
        if (k.length > 1 && k.indexOf("/") > 0) k = k.split("/")[0];
        let mods = 0;
        for (;;) {
            if (k.startsWith("CTRL+")) { mods |= Qt.ControlModifier; k = k.slice(5); }
            else if (k.startsWith("SHIFT+")) { mods |= Qt.ShiftModifier; k = k.slice(6); }
            else if (k.startsWith("ALT+")) { mods |= Qt.AltModifier; k = k.slice(4); }
            else if (k.startsWith("⇧")) { mods |= Qt.ShiftModifier; k = k.slice(1); }
            else break;
        }
        let code = ch.keyNames[k], text = "";
        if (code === undefined && /^[A-Z0-9\/]$/.test(k)) { code = k.charCodeAt(0); text = mods ? "" : k.toLowerCase(); }
        if (code === undefined && /^F\d{1,2}$/.test(k)) code = Qt.Key_F1 + parseInt(k.slice(1)) - 1;
        if (code === undefined) return null;
        if (code === Qt.Key_Space && !mods) text = " ";
        return { key: code, text: text, modifiers: mods, accepted: false, isAutoRepeat: false };
    }

    property string clock: ""   // the corner mark's time
    // The mark gives way to the view's readouts: shown only when the title, the
    // readouts and the mark all fit across the header (Anurati titles are wide).
    readonly property bool markShown: markText.text !== ""
        && titleText.x + titleText.implicitWidth + Theme.gutter + headerSlot.implicitWidth
           + (headerSlot.implicitWidth > 0 ? Theme.gutter : 0) + markText.implicitWidth + ch.pad <= header.width

    // Modern Cyber: the slab, with no edge; its silhouette is the edge.
    Rectangle {
        anchors.fill: parent
        color: Theme.modern ? Theme.slab : ch.dark ? Theme.cardDark : Theme.card
        radius: Theme.radius
        border.width: Theme.modern ? 0 : 1
        border.color: Theme.edge

        // Swallows clicks on the card itself; the body's children sit above it.
        MouseArea {
            anchors.fill: parent
            onClicked: ch.backgroundClicked()
        }
    }

    // Modern Cyber's grain: monochrome noise at a few percent, so translucent
    // dark reads as a material, not tinted glass. One tile (textures/grain.png,
    // from `magick -size 256x256 xc:gray50 -attenuate 1.2 +noise Gaussian
    // -colorspace Gray`), masked to the slab's rounded corners.
    Image { id: grain; anchors.fill: parent; source: "textures/grain.png"; fillMode: Image.Tile; visible: false }
    Item {
        id: grainMask
        anchors.fill: parent
        visible: false
        layer.enabled: Theme.modern
        Rectangle { anchors.fill: parent; radius: Theme.radius }
    }
    MultiEffect {
        anchors.fill: parent
        visible: Theme.modern
        source: grain
        maskEnabled: true
        maskSource: grainMask
        opacity: 0.04
    }

    // ---- the ruler: title left, the view's readouts right ---------------------
    EdgeRuler {
        id: header
        anchors { top: parent.top; left: parent.left; right: parent.right; margins: 1 }
        height: Theme.modern ? 52 : 44
        visible: !ch.bare

        GlitchText {
            id: titleText
            anchors { left: parent.left; leftMargin: ch.pad; verticalCenter: parent.verticalCenter; verticalCenterOffset: -2 }
            text: ch.title
            jp: ch.jp
            color: Theme.text
            jpColor: Theme.accent
            fontFamily: Theme.fontTitle
            pixelSize: Theme.modern ? Theme.szLead : Theme.szValue
            letterSpacing: Theme.trkTitle
            weight: Theme.modern ? Font.Normal : Font.DemiBold
        }
        Row {
            id: headerSlot
            anchors { right: ch.markShown ? markText.left : parent.right; rightMargin: ch.markShown ? Theme.gutter : ch.pad
                      verticalCenter: parent.verticalCenter; verticalCenterOffset: -2 }
            spacing: 20
        }
        Text {
            id: markText
            visible: ch.markShown
            anchors { right: parent.right; rightMargin: ch.pad; verticalCenter: parent.verticalCenter; verticalCenterOffset: -2 }
            text: Theme.modern && ch.mark !== "" ? ch.mark + "   " + ch.clock : ""
            color: Theme.faint
            font.family: Theme.fontMono
            font.pixelSize: Theme.szMicro
        }
    }
    Timer {
        running: markText.text !== "" && ch.visible
        interval: 1000
        repeat: true
        triggeredOnStart: true
        onTriggered: ch.clock = Qt.formatTime(new Date(), Prefs.get("ui.clock24", true) ? "hh:mm:ss" : "h:mm:ss ap")
    }

    HazardTape {
        visible: !ch.bare && ch.hazard
        anchors { top: header.bottom; left: parent.left; right: parent.right; margins: 1; topMargin: 0 }
        height: 3
        stripeColor: ch.hazardColor
        stripeWidth: 3
        gap: 3
    }

    Item {
        id: body
        anchors {
            top: ch.bare ? parent.top : header.bottom
            bottom: ch.bare ? parent.bottom : footer.top
            left: parent.left
            right: parent.right
            topMargin: ch.bare ? 0 : ch.gap
            bottomMargin: ch.bare ? 0 : ch.gap
            leftMargin: ch.bare ? 0 : ch.pad
            rightMargin: ch.bare ? 0 : ch.pad
        }
        implicitHeight: children.length > 0 ? children[0].implicitHeight : 0
        clip: true
    }

    // ---- the conduit ----------------------------------------------------------
    Conduit {
        id: footer
        anchors { bottom: parent.bottom; left: parent.left; right: parent.right; margins: ch.rim }
        visible: !ch.bare
        typing: ch.typing
        verbs: ch.verbs
        status: ch.status
        placeholder: ch.placeholder
        onVerb: key => ch.verb(key)
        onCommand: line => ch.command(line)
        onCleared: ch.cleared()
    }
}
