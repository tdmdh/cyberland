// The idle chain. idle/shell.qml reads these through Prefs and applies them
// live; nothing restarts.
import QtQuick
import "./common"

Column {
    id: page
    spacing: Theme.pad

    // Stored in seconds, as IdleMonitor takes them; shown in minutes.
    component Minutes: Slider {
        required property string key
        required property int fallback
        stepSize: 1; unit: " MIN"
        value: Prefs.get(key, fallback) / 60
        onMoved: x => Prefs.set(key, x * 60)
    }

    Section { label: "IDLE"; jp: "待機"; heading: true }

    SettingRow {
        label: "AMBIENT"; jp: "環境"
        note: "THE IDLE SCREEN COMES UP."
        Minutes { key: "idle.ambient"; fallback: 300; from: 1; to: 60 }
    }
    SettingRow {
        label: "LOCK"; jp: "施錠"
        note: "THE SESSION LOCKS."
        Minutes { key: "idle.lock"; fallback: 600; from: 1; to: 120 }
    }
    SettingRow {
        label: "SCREEN OFF"; jp: "消灯"
        note: "DISPLAYS POWER DOWN.  ANY KEY OR MOVE WAKES THEM."
        Minutes { key: "idle.dpms"; fallback: 900; from: 1; to: 180 }
    }

    Text {
        text: "INHIBITORS (VIDEO, GAMES) STILL HOLD ALL THREE OFF."
        color: Theme.faint
        font.family: Theme.fontDisplay
        font.pixelSize: Theme.szMicro
        font.letterSpacing: Theme.trkLabel
        font.capitalization: Theme.labelCase
    }
}
