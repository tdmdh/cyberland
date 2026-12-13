// The Quickshell modules this desktop runs, whether each is up, a restart,
// and whether it starts at login (modules.<name>, which hypr/conf/autostart.lua
// reads through settings.lua). The list and its poller live in Main.qml: the
// drawing's rack shows them too, and polls fast only while this lens is open.
import QtQuick
import "./common"

Column {
    id: page
    spacing: Theme.pad

    Section { label: "MODULES"; jp: "構成"; heading: true }

    Repeater {
        model: win.modules
        SettingRow {
            id: mod
            required property var modelData
            readonly property bool up: win.uptime[modelData.name] !== undefined
            readonly property bool busy: win.restarting[modelData.name] === true
            label: modelData.name.toUpperCase()
            jp: modelData.jp
            note: modelData.desc

            Row {
                spacing: Theme.pad
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "AT LOGIN"
                    color: Theme.dim
                    font.family: Theme.fontDisplay
                    font.pixelSize: Theme.szMicro
                    font.letterSpacing: Theme.trkLabel
                    font.capitalization: Theme.labelCase
                }
                Toggle {
                    anchors.verticalCenter: parent.verticalCenter
                    checked: Prefs.get("modules." + mod.modelData.name, true)
                    onToggled: x => Prefs.set("modules." + mod.modelData.name, x)
                }
                Item { width: Theme.pad; height: 1 }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 150
                    horizontalAlignment: Text.AlignRight
                    text: mod.busy ? "RESTARTING"
                        : mod.up ? "UP " + win.uptime[mod.modelData.name].toUpperCase()
                        : "STOPPED"
                    color: mod.up || mod.busy ? Theme.text : Theme.alert
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.szMicro
                    font.letterSpacing: Theme.trkTight
                }
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 6; height: 6
                    color: mod.up ? Theme.accent : Theme.alert
                }
                Btn {
                    width: 96
                    text: mod.up ? "RESTART" : "START"
                    enabled: !mod.busy
                    onClicked: win.restart(mod.modelData.name)
                }
            }
        }
    }
}
