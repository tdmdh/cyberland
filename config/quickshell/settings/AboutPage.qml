// What this is, where it keeps things, and which of the programs it leans
// on are installed. The list is what a fresh install has to provide: core
// first, then the ones a single feature needs.
import QtQuick
import Quickshell
import Quickshell.Io
import "./common"

Item {
    id: page

    readonly property string home: Quickshell.env("HOME")
    readonly property string root: Quickshell.shellDir.replace(/\/[^\/]+\/?$/, "")
    property string version: ""

    // [command, what needs it, core]
    readonly property var deps: [
        ["hyprctl",         "COMPOSITOR",                true],
        ["qs",              "QUICKSHELL",                true],
        ["python3",         "HELPERS IN hypr/bin",       true],
        ["jq",              "HELPERS",                   true],
        ["swww",            "WALLPAPER",                 true],
        ["wallust",         "PALETTE FROM WALLPAPER",    true],
        ["cliphist",        "CLIPBOARD HISTORY",         true],
        ["wl-copy",         "CLIPBOARD",                 true],
        ["wl-clip-persist", "CLIPBOARD AFTER CLOSE",     true],
        ["notify-send",     "HELPER NOTICES",            true],
        ["wpctl",           "VOLUME",                    true],
        ["cava",            "SPECTRUM AND MUSIC STAGE",  false],
        ["qalc",            "SEARCH: MATHS",             false],
        ["fd",              "SEARCH: FILES",             false],
        ["git",             "FORGE AND PROJECTS",        false],
        ["docker",          "CONTAINERS PANEL",          false],
        ["ss",              "PORT RADAR",                false],
        ["gpg",             "DEAD DROP",                 false],
        ["magick",          "WALLPAPER EFFECTS",         false],
        ["grimblast",       "SCREENSHOTS",               false],
        ["satty",           "SCREENSHOT ANNOTATION",     false],
        ["hyprpicker",      "COLOUR PICKER",             false],
        ["udiskie",         "AUTOMOUNT",                 false],
        ["playerctl",       "MEDIA KEYS",                false],
        ["yay",             "DEPOT: AUR",                false],
        ["ollama",          "SENSORS: LOCAL MODELS",     false],
        ["bun",             "BUILD SENTINEL",            false]
    ]

    Which { id: which; names: page.deps.map(d => d[0]) }
    readonly property int missing: which.done ? page.deps.filter(d => d[2] && !which.found[d[0]]).length : 0

    Process {
        running: true
        command: ["qs", "--version"]
        stdout: StdioCollector { onStreamFinished: page.version = text.trim().split("\n")[0] }
    }

    component Line: Row {
        property string name
        property string value
        spacing: Theme.pad
        Text {
            width: 120
            text: parent.name
            color: Theme.dim
            font.family: Theme.fontDisplay
            font.pixelSize: Theme.szMicro
            font.letterSpacing: Theme.trkLabel
            font.capitalization: Theme.labelCase
        }
        Text {
            text: parent.value
            color: Theme.text
            font.family: Theme.fontMono
            font.pixelSize: Theme.szMicro
        }
    }

    Column {
        id: top
        width: parent.width
        spacing: Theme.gap + 2

        Section { label: "ABOUT"; jp: "情報"; heading: true }
        Item { width: 1; height: Theme.gap }
        Line { name: "QUICKSHELL"; value: page.version || "--" }
        Line { name: "CONFIG"; value: page.root.replace(page.home, "~") }
        Line { name: "SETTINGS"; value: (page.root + "/settings.json").replace(page.home, "~") }
        Line { name: "HYPRLAND"; value: "~/.config/hypr/settings.lua  (WRITTEN FROM THE ABOVE)" }
        Item { width: 1; height: Theme.gap }
        Btn {
            width: 180
            text: "OPEN CONFIG FOLDER"
            onClicked: Quickshell.execDetached(["xdg-open", page.root])
        }
    }

    Section {
        id: depHead
        anchors.top: top.bottom
        anchors.topMargin: Theme.gutter
        label: "DEPENDENCIES"; jp: "依存"
    }
    Text {
        id: depNote
        anchors.top: depHead.bottom
        anchors.topMargin: Theme.gap
        text: !which.done ? "CHECKING PATH"
            : page.missing > 0 ? page.missing + " CORE PROGRAM" + (page.missing > 1 ? "S" : "") + " MISSING: THE DESKTOP WILL BE INCOMPLETE."
            : "EVERY CORE PROGRAM IS INSTALLED.  A MISSING OPTIONAL ONE TURNS OFF ITS FEATURE."
        color: page.missing > 0 ? Theme.alert : Theme.faint
        font.family: Theme.fontDisplay
        font.pixelSize: Theme.szMicro
        font.letterSpacing: Theme.trkLabel
        font.capitalization: Theme.labelCase
    }

    Flow {
        anchors { top: depNote.bottom; topMargin: Theme.pad; left: parent.left; right: parent.right }
        spacing: 0
        Repeater {
            model: page.deps
            Row {
                id: dep
                required property var modelData
                readonly property bool ok: which.found[modelData[0]] === true
                width: page.width >= 700 ? Math.floor(page.width / 2) : page.width
                height: 20
                spacing: Theme.pad
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 6; height: 6
                    color: !which.done ? Theme.socket
                         : dep.ok ? Theme.accent
                         : dep.modelData[2] ? Theme.alert : Theme.dim
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 120
                    text: dep.modelData[0]
                    color: dep.ok || !which.done ? Theme.text : Theme.dim
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.szMicro
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: dep.modelData[1] + (dep.modelData[2] ? "" : "  ·  OPTIONAL")
                    color: Theme.faint
                    font.family: Theme.fontDisplay
                    font.pixelSize: Theme.szMicro
                    font.letterSpacing: Theme.trkLabel
                    font.capitalization: Theme.labelCase
                }
            }
        }
    }
}
