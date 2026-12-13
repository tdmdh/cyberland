// The notification server's two numbers. notify/shell.qml reads them through
// Prefs and applies them to the next notification; nothing restarts.
import QtQuick
import "./common"

Column {
    id: page
    spacing: Theme.pad

    Section { label: "NOTIFICATIONS"; jp: "通知"; heading: true }

    SettingRow {
        label: "POPUP TIME"; jp: "表示"
        note: "AN APP'S OWN TIMEOUT WINS.  CRITICAL STAYS UNTIL DISMISSED."
        Slider {
            from: 2; to: 30; stepSize: 1; unit: " S"
            value: Prefs.get("notify.seconds", 6)
            onMoved: x => Prefs.set("notify.seconds", x)
        }
    }
    SettingRow {
        label: "HISTORY"; jp: "履歴"
        note: "KEPT IN THE DECK'S NOTIFICATIONS VIEW; THE OLDEST GOES FIRST."
        Slider {
            from: 10; to: 200; stepSize: 10
            value: Prefs.get("notify.history", 60)
            onMoved: x => Prefs.set("notify.history", x)
        }
    }

    Text {
        text: "DO NOT DISTURB IS ON THE CONTROL PANEL (SUPER+C)."
        color: Theme.faint
        font.family: Theme.fontDisplay
        font.pixelSize: Theme.szMicro
        font.letterSpacing: Theme.trkLabel
        font.capitalization: Theme.labelCase
    }
}
