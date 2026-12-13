// The `orphans` lens: what can go -- packages nothing needs any more (the
// hollow cells), and the package cache. A row moves the lens to its cell.
import QtQuick
import "./common"

Item {
    id: page

    DepotQuery { id: q; args: ["cleanup"]; Component.onCompleted: run() }
    Connections { target: win; function onJobDone(ok) { q.run(); } }

    readonly property var r: q.result || { orphans: [], old_versions: { count: 0, kib: 0 }, uninstalled: { count: 0, kib: 0 }, cache_kib: 0 }
    function size(kib) { return kib >= 1048576 ? (kib / 1048576).toFixed(1) + " GB" : kib >= 1024 ? Math.round(kib / 1024) + " MB" : kib + " KB"; }
    property string armed: ""                 // the action waiting for its second click

    function act(key, label, args) {
        if (page.armed !== key) { page.armed = key; return; }
        page.armed = "";
        win.run(label, args);
    }

    Tag { id: head; label: "CLEANUP"; jp: "掃除"; size: Theme.szBody }
    Section { id: cacheHead; anchors.top: head.bottom; anchors.topMargin: Theme.pad; label: "PACKAGE CACHE"; jp: "貯蔵" }
    Flow {
        id: cacheRow
        anchors { top: cacheHead.bottom; topMargin: Theme.pad; left: parent.left; right: parent.right }
        spacing: Theme.gutter * 2
        Cluster { label: "CACHE"; jp: "全体"; value: q.result ? page.size(page.r.cache_kib) : "--"; alwaysOn: true }
        Cluster { label: "OLD VERSIONS"; jp: "旧版"; value: page.r.old_versions.count + " · " + page.size(page.r.old_versions.kib); alwaysOn: true }
        Cluster { label: "UNINSTALLED"; jp: "削除済"; value: page.r.uninstalled.count + " · " + page.size(page.r.uninstalled.kib); alwaysOn: true }
    }
    Row {
        id: cacheBtns
        anchors { top: cacheRow.bottom; topMargin: Theme.pad }
        spacing: Theme.gap
        Btn {
            text: page.armed === "clean" ? "CONFIRM" : "TRIM (KEEP 2 VERSIONS)"
            enabled: !win.jobRunning && page.r.old_versions.count + page.r.uninstalled.count > 0
            active: page.armed === "clean"
            onClicked: page.act("clean", "Trim the package cache", ["clean"])
        }
        Btn {
            text: page.armed === "clean-all" ? "CONFIRM — FREES " + page.size(page.r.cache_kib) : "CLEAR ALL"
            tint: Theme.warn
            active: page.armed === "clean-all"
            enabled: !win.jobRunning && page.r.cache_kib > 0
            onClicked: page.act("clean-all", "Clear the package cache", ["clean-all"])
        }
    }
    Text {
        id: cacheNote
        anchors { top: cacheBtns.bottom; topMargin: Theme.gap + 2; left: parent.left; right: parent.right }
        wrapMode: Text.Wrap
        text: "CLEAR ALL FREES THE MOST, BUT A DOWNGRADE OR REINSTALL THEN DOWNLOADS AGAIN."
        color: Theme.faint
        font.family: Theme.fontDisplay
        font.pixelSize: Theme.szMicro
        font.letterSpacing: Theme.trkLabel
        font.capitalization: Theme.labelCase
    }

    Section { id: orphHead; anchors.top: cacheNote.bottom; anchors.topMargin: Theme.gutter * 2; label: "ORPHANS  " + page.r.orphans.length; jp: "孤立" }
    // Hazard tape only while a destructive order waits for its second click.
    HazardTape {
        anchors { top: orphHead.bottom; topMargin: 2; left: parent.left; right: parent.right }
        height: 4; stripeWidth: 3; gap: 3
        visible: page.armed !== ""
    }
    Text {
        id: orphNote
        anchors { top: orphHead.bottom; topMargin: Theme.gap + 4; left: parent.left; right: parent.right }
        wrapMode: Text.Wrap
        text: "PULLED IN AS DEPENDENCIES OF SOMETHING SINCE REMOVED. NOTHING NEEDS THEM NOW."
        color: Theme.faint
        font.family: Theme.fontDisplay
        font.pixelSize: Theme.szMicro
        font.letterSpacing: Theme.trkLabel
        font.capitalization: Theme.labelCase
    }
    Btn {
        anchors { right: parent.right; verticalCenter: orphHead.verticalCenter }
        text: page.armed === "orphans" ? "CONFIRM — REMOVE " + page.r.orphans.length : "REMOVE ALL"
        tint: Theme.warn
        active: page.armed === "orphans"
        enabled: !win.jobRunning && page.r.orphans.length > 0
        onClicked: page.act("orphans", "Remove orphans", ["orphans"])
    }
    ListView {
        id: list
        anchors { top: orphNote.bottom; topMargin: Theme.pad; left: parent.left; right: parent.right; bottom: parent.bottom }
        clip: true
        spacing: 1
        boundsBehavior: Flickable.StopAtBounds
        model: page.r.orphans
        delegate: Row2 {
            required property var modelData
            width: list.width
            name: modelData.name
            meta: page.size(modelData.kib)
            sub: modelData.desc
            onClicked: win.pick(modelData.name)
        }
        Text {
            anchors.centerIn: parent
            visible: list.count === 0
            text: q.busy ? "READING" : "NO ORPHANS"
            color: Theme.dim
            font.family: Theme.fontDisplay
            font.pixelSize: Theme.szBody
            font.letterSpacing: Theme.trkWide
            font.capitalization: Theme.labelCase
        }
    }
}
