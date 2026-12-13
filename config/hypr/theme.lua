-- Shared values. Everything you'd want to tweak in one place.
-- Required as a global `theme` from hyprland.lua, so conf/* can just use it.

-- bin/tokyo-palette rewrites this after every wallpaper change: it takes
-- wallust's raw palette and clamps it into the Tokyo-tech design system, so
-- the accent tracks the wallpaper but never leaves the cyan band. A missing
-- file (never run) yields an empty table and the fallbacks below take over.
local wal = (loadfile(os.getenv("HOME") .. "/.config/hypr/wallust/tokyo.lua")
             or function() return {} end)()

-- qs-settings (~/.config/quickshell/settings) writes settings.lua from its
-- WINDOWS page. A missing or broken file must never take the config down
-- with it, so it is called under pcall and anything but a table is ignored.
local ok, user = pcall(loadfile(os.getenv("HOME") .. "/.config/hypr/settings.lua")
                       or function() return {} end)
if not ok or type(user) ~= "table" then user = {} end
-- `or` would turn a saved `false` back into the default.
local function pick(v, default) if v == nil then return default end return v end

-- settings.lua's tables, or empty ones.
local function tbl(t) if type(t) == "table" then return t end return {} end
local uapps = tbl(user.apps)

-- Hyprland wants rgb(RRGGBB); the palette is written as #RRGGBB for QML's sake.
local function rgb(hex) return "rgb(" .. (hex:gsub("^#", "")) .. ")" end

local accent   = wal.accentPrimary or "#80FAEB"
local dim      = wal.accentDim     or "#165A52"

return {
    apps = {
        -- From qs-settings' APPS page.
        terminal    = pick(uapps.terminal, "kitty"),
        fileManager = pick(uapps.fileManager, "kitty --class superfile -e spf"),
        browser     = pick(uapps.browser, 'xdg-open "https://"'),
        notifPanel  = "qs -c notify ipc call notify toggle",
        wallpapers  = "~/Pictures/wallpapers",
    },

    mainMod = "SUPER",

    -- Quickshell modules started at login: name -> false to skip one. From
    -- qs-settings' MODULES page; a module missing here starts.
    modules = tbl(user.modules),

    -- Condensed grotesque for labels, mono for anything numeric. The density
    -- reads as engineered rather than merely small because the two do
    -- different jobs: labels compress, digits hold their column width.
    -- Installed user-local at ~/.local/share/fonts/barlow-semi-condensed.
    fonts = {
        display = "Barlow Semi Condensed",
        ui      = "Inter Display",
        mono    = "CaskaydiaCove Nerd Font",
        jp      = "Noto Sans CJK JP",
    },

    -- The full clamped palette, for anything that wants more than a border.
    palette = wal,

    colors = {
        -- Single flat accent, not a gradient: the look is drawn, not lit.
        active_border   = rgb(accent),
        inactive_border = rgb(dim),
        shadow          = 0xee000000,
        glow            = rgb(accent),
        glow_inactive   = rgb(dim),
    },

    gaps_in   = pick(user.gaps_in, 4),
    -- The frame draws inside this margin. quickshell's `frame` module is a
    -- click-through overlay with no exclusive zone, so this gap is the only
    -- thing keeping windows off it -- shrink one and they collide.
    --
    -- Top is deep (44) to carry the Smart Dynamic Cyber Island.
    -- The sides and bottom now only carry a hairline (14) since bottom modules
    -- have been unified into the Island. `frame`'s bandBottom matches at 14.
    gaps_out  = { top = 44, right = 14, bottom = 14, left = 14 },
    border    = pick(user.border, 1),      -- hairline
    -- Every window's corner and the focused window's halo follow the quickshell
    -- design (qs-settings writes them): Cyber 26 square and unlit, Modern
    -- Cyber 20 and lit.
    rounding  = pick(user.rounding, 0),
    glow      = pick(user.glow, false),

    cursor_size = "24",

    -- conf/looknfeel.lua's decoration; set from qs-settings.
    inactive_opacity = pick(user.inactive_opacity, 0.94),
    dim_inactive     = pick(user.dim_inactive, true),
    dim_strength     = pick(user.dim_strength, 0.22),
    blur             = pick(user.blur, true),
}
