// The programs this desktop hands work to. Hyprland's binds read them
// through settings.lua (Main.qml); the deck's terminal actions through
// Prefs.terminal. Each is a shell command, as a keybind would run it.
import QtQuick
import "./common"

Column {
    id: page
    spacing: Theme.pad

    readonly property var apps: [
        { key: "terminal", label: "TERMINAL", jp: "端末", fallback: "kitty",
          note: "SUPER+RETURN, AND A PROJECT OPENED FROM THE DECK." },
        { key: "terminalExec", label: "RUN IN TERMINAL", jp: "実行", fallback: "kitty",
          note: "WHAT RUNS A COMMAND IN ONE:  foot · alacritty -e · wezterm start --" },
        { key: "fileManager", label: "FILE MANAGER", jp: "書類", fallback: "kitty --class superfile -e spf",
          note: "SUPER+E." },
        { key: "browser", label: "BROWSER", jp: "閲覧", fallback: 'xdg-open "https://"',
          note: "SUPER+B." }
    ]

    function bin(cmd) { return cmd.trim().split(/\s+/)[0]; }

    Which {
        id: which
        names: page.apps.map(a => page.bin(Prefs.get("apps." + a.key, a.fallback)))
    }

    Section { label: "APPS"; jp: "応用"; heading: true }

    Repeater {
        model: page.apps
        SettingRow {
            id: app
            required property var modelData
            label: modelData.label
            jp: modelData.jp
            note: modelData.note
            TextSetting {
                key: "apps." + app.modelData.key
                fallback: app.modelData.fallback
                readonly property bool ok: which.found[page.bin(value)] === true
                status: !which.done ? "" : ok ? "FOUND" : "NOT FOUND"
                bad: which.done && !ok
            }
        }
    }
}
