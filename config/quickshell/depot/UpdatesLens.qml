// The `up` lens: what is waiting to be upgraded, and the Arch news first:
// some upgrades need a manual step, and the news is where Arch says so.
// The field lights the same packages; a row moves the lens to its cell.
import QtQuick
import "./common"

Item {
    id: lens

    readonly property var r: updatesQ.result
    readonly property var repo: r ? r.repo : []
    readonly property var aur: r ? r.aur : []
    readonly property var news: r ? r.news : []

    Tag { id: head; label: "UPDATES"; jp: "更新"; size: Theme.szBody }

    Flow {
        id: summary
        anchors { top: head.bottom; topMargin: Theme.pad; left: parent.left; right: parent.right }
        spacing: Theme.gutter * 2
        Cluster { label: "REPOSITORIES"; jp: "公式"; value: lens.r ? "" + lens.repo.length : "--"; alwaysOn: true }
        Cluster { label: "AUR"; jp: "利用者"; value: lens.r ? "" + lens.aur.length : "--"; alwaysOn: true }
        Cluster {
            label: "LAST UPGRADE"; jp: "前回"
            value: lens.r && lens.r.last_upgrade ? lens.r.last_upgrade.slice(0, 10) : "--"
            alwaysOn: true
        }
    }
    Row {
        id: actions
        anchors { top: summary.bottom; topMargin: Theme.pad }
        spacing: Theme.gap
        Btn {
            width: win.upgradeArmed ? 300 : 150
            text: win.upgradeArmed ? "READ THE NEWS — ORDER AGAIN" : "UPGRADE ALL"
            jp: win.upgradeArmed ? "" : "全更新"
            tint: win.upgradeArmed ? Theme.warn : Theme.accent
            active: true
            enabled: !win.jobRunning && lens.repo.length + lens.aur.length > 0
            onClicked: win.upgrade()
        }
        Btn { text: updatesQ.busy ? "CHECKING" : "CHECK"; enabled: !updatesQ.busy; onClicked: updatesQ.run() }
    }

    Section { id: newsHead; anchors.top: actions.bottom; anchors.topMargin: Theme.gutter; label: "ARCH NEWS"; jp: "報道" }
    Column {
        id: newsCol
        anchors { top: newsHead.bottom; topMargin: Theme.pad; left: parent.left; right: parent.right }
        spacing: Theme.gap
        Repeater {
            model: lens.news.slice(0, 3)
            Row2 {
                required property var modelData
                width: newsCol.width
                name: modelData.title
                sub: modelData.date + (modelData.new ? "   NEW SINCE YOUR LAST UPGRADE" : "")
                border.width: Theme.modern ? 0 : 1
                border.color: modelData.new ? Theme.warn : Theme.edge
                lit: modelData.new
                litColor: Theme.warn
                onClicked: Qt.openUrlExternally(modelData.link)
            }
        }
    }

    Section { id: listHead; anchors.top: newsCol.bottom; anchors.topMargin: Theme.gutter; label: "WAITING"; jp: "待機" }
    ListView {
        id: list
        anchors { top: listHead.bottom; topMargin: Theme.pad; left: parent.left; right: parent.right; bottom: parent.bottom }
        clip: true
        spacing: 1
        boundsBehavior: Flickable.StopAtBounds
        model: lens.aur.map(u => Object.assign({ aur: true }, u)).concat(lens.repo)
        delegate: Row2 {
            required property var modelData
            width: list.width
            name: modelData.name
            meta: modelData.old + "  →  " + modelData.new + (modelData.aur ? "   AUR" : "")
            onClicked: win.pick(modelData.name)
        }
        Text {
            anchors.centerIn: parent
            visible: list.count === 0
            text: updatesQ.busy ? "CHECKING FOR UPDATES" : updatesQ.error || "UP TO DATE"
            color: Theme.dim
            font.family: Theme.fontDisplay
            font.pixelSize: Theme.szBody
            font.letterSpacing: Theme.trkWide
            font.capitalization: Theme.labelCase
        }
    }
}
