// How the whole desktop reads: design, clock, labels, motion, type. Every module
// reads these through Theme or Prefs, so a change lands everywhere at once,
// this window included.
import QtQuick
import "./common"

Column {
    id: page
    spacing: Theme.pad

    component Switch: SettingRow {
        id: sw
        required property string key
        property bool def: true
        Toggle {
            checked: Prefs.get(sw.key, sw.def)
            onToggled: x => Prefs.set(sw.key, x)
        }
    }

    component Face: SettingRow {
        id: fc
        required property string key
        required property string fallback
        TextSetting {
            key: fc.key
            fallback: fc.fallback
            readonly property bool ok: Qt.fontFamilies().indexOf(value) >= 0
            status: ok ? "IN USE" : "NOT INSTALLED"
            bad: !ok
        }
    }

    Section { label: "INTERFACE"; jp: "画面"; heading: true }

    SettingRow {
        label: "DESIGN"; jp: "意匠"
        note: "CYBER 26: GLASS, CONDENSED CAPS, RULED.  MODERN CYBER: SOLID SLABS, ANURATI TITLES, QUIET LABELS."
        Row {
            spacing: Theme.pad
            Btn { text: "CYBER 26"; active: !Theme.modern; onClicked: Prefs.set("ui.design", "cyber26") }
            Btn { text: "MODERN CYBER"; active: Theme.modern; onClicked: Prefs.set("ui.design", "modern") }
        }
    }

    Switch {
        key: "ui.clock24"
        label: "24-HOUR CLOCK"; jp: "時計"
        note: "OFF: 12-HOUR, ON THE ISLAND AND THE IDLE SCREEN."
    }
    Switch {
        key: "ui.jp"
        label: "JAPANESE LABELS"; jp: "日本語"
        note: "THE SMALL JP WORD BESIDE EACH LABEL."
    }
    Switch {
        key: "ui.motion"
        label: "MOTION"; jp: "動き"
        note: "OFF: TRANSITIONS LAND AT ONCE, LABELS DO NOT DECRYPT."
    }
    Switch {
        key: "ui.sounds"; def: false
        label: "SOUNDS"; jp: "音"
        note: "A TICK WHEN AN ORDER GOES IN, TWO LOW NOTES WHEN A DESTRUCTIVE ONE IS ARMED."
    }

    Item { width: 1; height: Theme.pad }
    Section { label: "TYPE"; jp: "書体" }

    Face {
        key: "ui.fontDisplay"; fallback: Theme.defaultDisplay
        label: "DISPLAY FONT"; jp: "表示"
        note: "LABELS AND HEADINGS.  A CONDENSED FACE KEEPS THE DENSITY."
    }
    Face {
        key: "ui.fontMono"; fallback: Theme.defaultMono
        label: "MONO FONT"; jp: "等幅"
        note: "NUMBERS AND CODE.  A NERD FONT CARRIES THE ICONS."
    }

    Text {
        text: "AN UNINSTALLED FONT IS IGNORED: THE DEFAULT STAYS UNTIL IT IS."
        color: Theme.faint
        font.family: Theme.fontDisplay
        font.pixelSize: Theme.szMicro
        font.letterSpacing: Theme.trkLabel
        font.capitalization: Theme.labelCase
    }
}
