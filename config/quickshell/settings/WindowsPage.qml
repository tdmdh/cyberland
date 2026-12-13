// Hyprland's window look. Values go to the hypr section of settings.json;
// Main.qml mirrors them into ../hypr/settings.lua and reloads Hyprland.
import QtQuick
import "./common"

Column {
    id: page
    spacing: Theme.pad

    // Fallbacks match hypr/theme.lua's defaults.
    function v(k, d) { return Prefs.get("hypr." + k, d); }
    function put(k, x) { Prefs.set("hypr." + k, x); }

    Section { label: "WINDOWS"; jp: "窓"; heading: true }

    SettingRow {
        label: "GAPS"; jp: "間隔"
        note: "BETWEEN WINDOWS.  THE OUTER GAPS ARE FIXED: THE FRAME DRAWS IN THEM."
        Slider {
            from: 0; to: 20; stepSize: 1; unit: " PX"
            value: page.v("gaps_in", 4)
            onMoved: x => page.put("gaps_in", x)
        }
    }
    SettingRow {
        label: "BORDER"; jp: "枠"
        Slider {
            from: 0; to: 4; stepSize: 1; unit: " PX"
            value: page.v("border", 1)
            onMoved: x => page.put("border", x)
        }
    }
    SettingRow {
        label: "INACTIVE OPACITY"; jp: "透過"
        Slider {
            from: 0.5; to: 1; stepSize: 0.02; decimals: 2
            value: page.v("inactive_opacity", 0.94)
            onMoved: x => page.put("inactive_opacity", x)
        }
    }
    SettingRow {
        label: "DIM INACTIVE"; jp: "減光"
        note: "UNFOCUSED WINDOWS RECEDE."
        Toggle {
            checked: page.v("dim_inactive", true)
            onToggled: x => page.put("dim_inactive", x)
        }
    }
    SettingRow {
        label: "DIM STRENGTH"; jp: "濃度"
        opacity: page.v("dim_inactive", true) ? 1 : Theme.ghost
        Slider {
            from: 0; to: 0.6; stepSize: 0.02; decimals: 2
            value: page.v("dim_strength", 0.22)
            onMoved: x => page.put("dim_strength", x)
        }
    }
    SettingRow {
        label: "BLUR"; jp: "暈し"
        note: "BEHIND PANELS AND TRANSLUCENT WINDOWS."
        Toggle {
            checked: page.v("blur", true)
            onToggled: x => page.put("blur", x)
        }
    }
}
