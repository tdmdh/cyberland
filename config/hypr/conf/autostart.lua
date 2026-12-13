-- https://wiki.hypr.land/Configuring/Advanced-and-Cool/Environment-variables/

hl.env("XCURSOR_SIZE",   theme.cursor_size)
hl.env("HYPRCURSOR_SIZE", theme.cursor_size)

-- https://wiki.hypr.land/Configuring/Basics/Autostart/
-- A Quickshell module, unless qs-settings' MODULES page turned it off.
local function qs(name)
    if theme.modules[name] ~= false then hl.exec_cmd("qs -d -c " .. name) end
end

hl.on("hyprland.start", function()
    -- swww restores the last wallpaper on its own when the daemon comes up.
    hl.exec_cmd("swww-daemon")
    -- The persistent frame: hairline, corner brackets and the four corner
    -- clusters. Draws only inside gaps_out, on the Bottom layer, so it never
    -- overlaps a window and a fullscreen window hides it entirely.
    qs("frame")
    -- Scrolling-layout position HUD; shows itself only when it has something
    -- to say (more than one column) and fades back out.
    qs("hud")
    -- Reactive OSD: disabled in favor of Smart Cyber Island morph
    -- hl.exec_cmd("qs -d -c osd")
    -- Deck: every modal panel in one host; bin/qs-panel lists the ids.
    qs("deck")
    -- The boot briefing (deck/views/BriefView.qml), once the deck answers
    -- IPC. The first open of a boot has Cortex write a fresh one.
    if theme.modules.deck ~= false then
        hl.exec_cmd("sh -c 'for i in $(seq 40); do qs -c deck ipc call deck open brief 2>/dev/null && exit; sleep 0.5; done'")
    end
    -- Clipboard persistent daemon & watchers
    hl.exec_cmd("wl-paste --type text --watch cliphist store")
    hl.exec_cmd("wl-paste --type image --watch cliphist store")
    hl.exec_cmd("wl-clip-persist --clipboard regular")
    -- Automount removable media.
    hl.exec_cmd("udiskie --automount --notify --no-tray")
    -- Notifications: server, popups and history, replacing swaync.
    qs("notify")
    -- Polkit agent. Nothing was answering polkit before this: polkitd runs,
    -- but no agent was registered, so anything needing a privileged action
    -- hung with no prompt. Replaces hyprpolkitagent, which draws a dialog
    -- with none of this desktop's chrome.
    qs("auth")
    -- Idle chain. Two processes on purpose: a layer-shell surface and a
    -- WlSessionLock cannot share one Wayland client (the compositor drops the
    -- connection when the lock engages), so `idle` owns the ambient screen and
    -- `lock` owns the session lock. `lock` must be up before `idle` can use it.
    qs("lock")
    qs("idle")
    -- Ollama and the cortex daemon run as systemd user services
    -- (ollama.service, cortex.service); launching them here too made duplicates.
end)

-- https://wiki.hypr.land/Configuring/Advanced-and-Cool/Permissions/
-- Needs a full Hyprland restart, not applied on the fly.
-- hl.config({ ecosystem = { enforce_permissions = true } })
-- hl.permission("/usr/(bin|local/bin)/grim", "screencopy", "allow")
-- hl.permission("/usr/(lib|libexec|lib64)/xdg-desktop-portal-hyprland", "screencopy", "allow")
-- hl.permission("/usr/(bin|local/bin)/hyprpm", "plugin", "allow")
