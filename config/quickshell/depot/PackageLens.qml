// The lens on one cell: what the package is, why it is here, what it needs
// and what needs it. Both lists are the graph: a name in them moves the lens
// there. Removing it first shows everything that would go with it.
import QtQuick
import "./common"

Flickable {
    id: lens
    contentHeight: detail.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    DepotQuery { id: info; args: ["info", win.sel] }
    DepotQuery { id: preview; args: ["remove-preview", win.sel] }

    // Arrow keys move the lens faster than pacman answers, and a query that
    // is already running ignores run(): once it lands, ask again for whatever
    // is under the lens by then.
    readonly property var p: info.result && info.result.name === win.sel ? info.result : ({})
    readonly property var pkg: win.pkgs.find(x => x.name === win.sel) || ({})
    readonly property var up: win.upd[win.sel]
    Connections {
        target: info
        function onBusyChanged() { if (!info.busy && info.result && info.result.name && info.result.name !== win.sel && win.sel) Qt.callLater(info.run); }
    }
    function load() {
        preview.result = null;
        if (win.sel) info.run();
        if (win.wantRemove !== "" && win.wantRemove === win.sel) { win.wantRemove = ""; preview.run(); }
    }
    Connections {
        target: win
        function onSelChanged() { lens.load(); }
        function onWantRemoveChanged() { lens.load(); }
        function onJobDone(ok) { lens.load(); }
    }
    Component.onCompleted: load()

    function size(kib) { return kib >= 1048576 ? (kib / 1048576).toFixed(1) + " GB" : kib >= 1024 ? Math.round(kib / 1024) + " MB" : kib + " KB"; }
    readonly property var needs: (lens.p.depends || []).map(d => d.split(/[<>=]/)[0])

    // A name you can follow: the lens moves to it if it is installed.
    component Link: Text {
        required property string modelData
        readonly property bool here: win.pkgs.some(x => x.name === modelData)
        text: modelData
        color: !here ? Theme.faint : lm.containsMouse ? Theme.accent : win.upd[modelData] ? Theme.accent : Theme.text
        font.family: Theme.fontMono
        font.pixelSize: Theme.szMicro
        font.underline: lm.containsMouse && here
        MouseArea {
            id: lm
            anchors.fill: parent
            hoverEnabled: true
            enabled: parent.here
            cursorShape: Qt.PointingHandCursor
            onClicked: win.pick(parent.modelData)
        }
    }

    Column {
        id: detail
        width: parent.width
        spacing: Theme.pad

        Tag { label: "LENS"; jp: "鏡" }
        GlitchText {
            width: parent.width
            wrapMode: Text.WrapAnywhere
            text: win.sel
            color: Theme.text
            fontFamily: Theme.fontDisplay
            pixelSize: Theme.szLead * 2
            weight: Font.DemiBold
            letterSpacing: 0
        }
        Text {
            text: lens.up ? lens.up.old + "  →  " + lens.up.new : (lens.p.version || lens.pkg.version || "--")
            color: lens.up ? Theme.accent : Theme.text
            font.family: Theme.fontMono
            font.pixelSize: Theme.szValue
        }
        Text {
            width: parent.width
            wrapMode: Text.Wrap
            text: lens.p.desc || lens.pkg.desc || ""
            color: Theme.dim
            font.family: Theme.fontDisplay
            font.pixelSize: Theme.szBody
        }
        Flow {
            width: parent.width
            spacing: Theme.gutter
            Readout { anchors.verticalCenter: undefined; label: "SIZE"; value: lens.pkg.kib ? lens.size(lens.pkg.kib) : "--" }
            Readout {
                anchors.verticalCenter: undefined
                label: lens.pkg.orphan ? "ORPHAN" : lens.pkg.explicit ? "INSTALLED BY YOU" : "A DEPENDENCY"
                value: (lens.pkg.date || "").replace(/\s+\d+:\d+:\d+/, "")
            }
        }

        Section { width: parent.width; label: "NEEDED BY  " + (lens.p.required_by || []).length; jp: "依存元" }
        Flow {
            width: parent.width
            spacing: Theme.pad
            Repeater { model: lens.p.required_by || []; Link {} }
            Text {
                visible: (lens.p.required_by || []).length === 0
                text: info.busy && !lens.p.name ? "READING" : "NOTHING — REMOVING IT BREAKS NO OTHER PACKAGE"
                color: Theme.faint
                font.family: Theme.fontDisplay
                font.pixelSize: Theme.szMicro
                font.letterSpacing: Theme.trkLabel
            }
        }
        Section { width: parent.width; label: "NEEDS  " + lens.needs.length; jp: "依存先" }
        Flow {
            width: parent.width
            spacing: Theme.pad
            Repeater { model: lens.needs; Link {} }
        }

        // Remove: first what would go, then a deliberate second order.
        Item { width: 1; height: Theme.gap }
        Row {
            spacing: Theme.gap
            visible: !preview.result
            Btn {
                text: preview.busy ? "CHECKING" : "REMOVE…"
                jp: "削除"
                enabled: !win.jobRunning && !!lens.p.name && (lens.p.required_by || []).length === 0
                onClicked: preview.run()
            }
            Btn { text: "CLOSE LENS"; onClicked: win.sel = "" }
        }
        Text {
            visible: (lens.p.required_by || []).length > 0
            width: parent.width
            wrapMode: Text.Wrap
            text: "OTHER PACKAGES NEED IT: REMOVE THOSE FIRST."
            color: Theme.faint
            font.family: Theme.fontDisplay
            font.pixelSize: Theme.szMicro
            font.letterSpacing: Theme.trkLabel
            font.capitalization: Theme.labelCase
        }
        Column {
            visible: !!preview.result
            width: parent.width
            spacing: Theme.gap + 2
            // Hazard tape only where something is about to be destroyed.
            HazardTape { width: parent.width; height: 4; stripeWidth: 3; gap: 3 }
            Text {
                width: parent.width
                wrapMode: Text.Wrap
                text: preview.result ? "THIS REMOVES " + preview.result.targets.length + ":  " + preview.result.targets.join("  ") : ""
                color: Theme.warn
                font.family: Theme.fontMono
                font.pixelSize: Theme.szMicro
            }
            Row {
                spacing: Theme.gap
                Btn {
                    text: "CONFIRM REMOVE"
                    tint: Theme.alert
                    active: true
                    enabled: !win.jobRunning && !!preview.result && preview.result.targets.length > 0
                    onClicked: { win.run("Remove " + win.sel, ["remove", win.sel]); preview.result = null; }
                }
                Btn { text: "CANCEL"; onClicked: preview.result = null }
            }
        }
    }
}
