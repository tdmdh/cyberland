# cyberland

A Hyprland desktop built around [Quickshell](https://quickshell.org). No Waybar,
no rofi, no swaync, no GTK dialogs: every surface you see, from the top bar to
the polkit prompt to the settings app, is QML drawn in one design language and
coloured by a palette regenerated from the wallpaper.

[Watch the full showcase video](https://portfolio-five-jade-37.vercel.app/cyberland) · [Download 1080p demo clip](docs/demo.mp4)

![Cyberland live walkthrough](docs/demo.webp)

### Gallery

| | |
|---|---|
| ![Cyberdeck](docs/screenshots/cyberdeck.jpg) | ![Boot briefing](docs/screenshots/brief.jpg) |
| **Cyberdeck** — Expanding Blade Bay (`Super + R`) | **Boot Briefing** — 7-day velocity, Cortex summary & intel radar (`Super + A`) |
| ![Control panel](docs/screenshots/control-panel.jpg) | ![Palette studio](docs/screenshots/palette.jpg) |
| **Control** — audio, network, Bluetooth, session (`Super + C`) | **Palette Studio** — wallpaper picker & live contrast tokens (`Super + W`) |
| ![Settings and Reactor](docs/screenshots/apps-settings-reactor.jpg) | ![Specter and Almanac](docs/screenshots/apps-specter-almanac.jpg) |
| **Settings & Reactor** — live compositor schematic & process field | **Specter & Almanac** — PipeWire patchbay & activity heatmaps |
| ![Sensors](docs/screenshots/sensors.jpg) | ![Lock screen](docs/screenshots/lockscreen.jpg) |
| **Sensors** — GPU, per-core thermals, NVMe & Ollama (`Super + H`) | **Lock screen** (`Super + L`) |

## What is in here

| | |
|---|---|
| **Compositor** | Hyprland 0.56+, configured in **Lua** rather than hyprlang, scrolling layout |
| **Shell** | Quickshell 0.3: the island, a column HUD, notifications, polkit agent, lock, idle, and a deck of 17 modal panels including a Spotlight-style launcher and boot briefing |
| **Apps** | Thirteen standalone Qt apps in the same design: Settings, Depot, Dead Drop, Almanac, Agent Bay, Comms, Music, Reactor, Specter, Folio, Shard, Plot, Cortex |
| **Design** | Two switchable skins over one wallpaper palette: **Cyber 26** (sharp reticles, Barlow/Caskaydia) and **Modern Cyber** (matte monolith slabs, grain, Geist/Anurati, glow-on-live) |
| **Theming** | wallust generates a palette from the wallpaper, a Python clamp step snaps it into the design system, then every app reloads |
| **Terminal** | kitty, with ghostty configured alongside (any terminal works, see [Settings](#settings)) |
| **Files** | superfile |
| **Shell (dev profile)** | zsh + oh-my-zsh + starship, fzf, zoxide, lsd |
| **Editor (dev profile)** | Neovim |

## Install

Arch only. Needs `yay` or `paru`.

```sh
git clone https://github.com/tdmdh/cyberland ~/cyberland
cd ~/cyberland
./install.sh
```

It asks which profile you want:

- **desktop** installs the compositor, the shell, the theming pipeline, the
  fonts, and builds the apps.
- **full** adds zsh, Neovim and the CLI tools.

Configs are **symlinked**, so edits you make land back in the repo with no sync
step. Anything already in the way is moved to `~/.dotfiles-backup/<timestamp>/`
rather than overwritten, and re-running the script is safe.

```sh
./install.sh desktop              # non-interactive
./install.sh full --no-packages   # link only, skip pacman and fonts
./install.sh desktop --no-apps    # skip building the apps
./test.sh                         # run the installer against a throwaway HOME
```

### The apps

The standalone apps are small C++ hosts that load their QML from
`config/quickshell/<app>/` at runtime, so editing an app's QML needs no rebuild.
`install.sh` builds them; they need `cmake` and Qt 6.9+ with `qt6-webengine`
(Music embeds a browser engine, and the build links it for every app). To
rebuild by hand, after a Qt upgrade or a change to `apphost/`:

```sh
cmake -B ~/.cache/qs-apps -S ~/.config/quickshell/apphost -DCMAKE_INSTALL_PREFIX=$HOME/.local
cmake --build ~/.cache/qs-apps && cmake --install ~/.cache/qs-apps
```

That installs `~/.local/bin/qs-<app>` and a launcher entry for each, so they
show up in the `Super + Space` search. They are ordinary windows: they tile
like any other app and close with `Super + Q`.

### First run

1. Put some images in `~/Pictures/wallpapers` (or point Settings at another folder).
2. Log out, pick Hyprland at your display manager, log back in.
3. Open **Settings** from the launcher. **About** lists every program the
   desktop leans on and marks the missing ones; **Apps** is where you set your
   terminal, file manager and browser.
4. `Super + W` opens the wallpaper and theme studio. Picking a wallpaper
   regenerates the palette across every app.
5. `Super + /` lists every keybind.

## The shell

### The island

One dynamic island at the top centre carries everything that used to be a bar.
It morphs smoothly with spring physics between modes by priority, and expands
downward on click or `qs -c frame ipc call expand toggle`:

![Dynamic Island — Agent mode, Focus countdown, and expanded drawer](docs/screenshots/dynamic-island.jpg)

| Mode | When |
|---|---|
| **approve** | an agent is waiting on you to allow or deny something (`Super + Ctrl + Y` / `N`) |
| **osd** | volume or brightness just changed |
| **track** | the track just changed, with synced lyrics from [LRCLIB](https://lrclib.net) when it has them |
| **agent** | a coding agent is running a tool (see [Agents](#agents)) |
| **focus** | a focus session is counting down (`Super + Ctrl + T`) |
| **compute** | CPU or GPU is under heavy load |
| **resting** | clock, workspace and the status rail |

The rail on the right (disk, mouse battery, mic, screen cast, recording, build
status) is on screen in every mode, so a hot mic is never hidden by music.

### The deck

Every modal panel lives in one Quickshell process, so switching panels morphs
one chassis instead of starting a new window. `bin/qs-panel <id>` toggles one.

| Key | Panel |
|---|---|
| `Super + Space` | **launcher**: apps, windows, files, settings toggles, calculator (qalc), shell commands |
| `Super + C` | **control**: audio, network, Bluetooth, notifications, session |
| `Super + Ctrl + M` | **music**: the playing track as a record sleeve, with a live cava stage and lyrics |
| `Super + S` | **spectrum**: per-app volume and the output device |
| `Super + W` | **palette**: wallpaper browser and the palette it produces |
| `Super + O` | **expose**: every workspace, with live thumbnails |
| `Super + R` | **dev**: cyberdeck blade bay for projects under `~/codebase` with a `dev.sh`, live port LEDs and clickable windows |
| `Super + A` | **brief**: full-screen boot briefing (workspace velocity, neural summary, intel radar) |
| `Super + G` | **forge**: git status and diffs across your repositories |
| `Super + N` | **nodemap**: Docker containers as a graph of shared networks |
| `Super + Shift + P` | **radar**: listening sockets, and running apps with a clean shut down |
| `Super + H` | **sensor**: temperatures, fans, GPU, and loaded local models (Ollama) |
| `Super + V` | **clip**: clipboard history (cliphist) |
| `Super + T` | **todo** |
| `Super + Y` | **cyberpad**: a scratchpad that can run its buffer in a terminal |
| `Super + Shift + N` | **notify**: notification history |
| `Super + /` | **keys**: the keybind cheatsheet, read live from Hyprland |

### Always running

| Module | Does |
|---|---|
| `frame` | the island, and the hairline frame the windows sit inside |
| `hud` | a tape of the scrolling layout's columns, shown when you move between them |
| `notify` | the notification server and its popups |
| `auth` | the polkit agent, and sudo's password prompt for terminals you are not looking at |
| `lock`, `idle` | the lock screen, and the chain idle screen -> lock -> display off |

Each can be turned off at login, or restarted, from **Settings -> Modules**.

### The apps

| App | Does | Needs |
|---|---|---|
| **Settings** | everything in [Settings](#settings) | |
| **Depot** | pacman and AUR updates, installed packages, search, cleanup; root actions ask on the polkit card | `yay` |
| **Dead Drop** | an offline notepad for secrets, one gpg file (AES256), locks itself when idle | `gpg` |
| **Almanac** | a year of heatmaps of what the machine knows per day: commits, shell, focus, uptime, updates | |
| **Agent Bay** | every running coding-agent session at full size: tools, files, context, approvals | see [Agents](#agents) |
| **Comms** | WhatsApp and Discord in one inbox, through a local Matrix server | see [Comms](#comms) |
| **Music** | Apple Music in this desktop's interface | an Apple Music subscription, `google-chrome` (for its Widevine module) |
| **Reactor** | every process and systemd unit as one field: CPU/memory heat, ports, journals, signals | |
| **Specter** | PipeWire audio graph, node patchbay, routing, stream levels and mixer | `pipewire` |
| **Folio** | GPU-rendered PDF reader and technical document codex with dark mode, spread view, outline and search | `qt6-webengine` (Qt6PdfQuick) |
| **Shard** | visual foundry for creating, importing and exporting `dev.sh` shards for the cyberdeck | |
| **Plot** | publication-ready 2D and 3D scientific plots from formulas or through Cortex | `veusz` |
| **Cortex** | local agent timeline, sessions, memory and reminders | optional `cortex` backend |

## Settings

**Settings** (`qs-settings`) is the one place to change the desktop. Every
module reads `~/.config/quickshell/settings.json` live, so a change lands at
once, without restarting anything.

| Page | Settings |
|---|---|
| **Appearance** | wallpaper folder, wallpaper, and a readout of the palette it produced |
| **Interface** | design (`cyber26` / `modern`), 24-hour clock, Japanese micro-labels, motion, UI sounds, display and mono fonts |
| **Windows** | gaps, border, inactive opacity, dimming, blur |
| **Apps** | terminal, how to run a command in it, file manager, browser |
| **Notifications** | how long popups stay up, how much history is kept |
| **Idle** | when the idle screen, the lock and display off come in |
| **Modules** | which shell modules run, which start at login, restart |
| **About** | versions, config paths, and which of the programs the desktop uses are installed |

`settings.json` is plain JSON and safe to edit by hand. A key that is missing
uses the default, so an empty file is a stock desktop:

| Key | Default | |
|---|---|---|
| `wallpaper.dir` | `~/Pictures/wallpapers` | |
| `ui.design` | `cyber26` | `cyber26` or `modern` (Modern Cyber, the Monolith) |
| `ui.clock24` | `true` | |
| `ui.jp` | `true` | the JP word beside each label |
| `ui.motion` | `true` | `false` makes transitions land at once |
| `ui.sounds` | `false` | subtle UI confirmation and arm cues via `pw-play` |
| `ui.fontDisplay` | `Barlow Semi Condensed` (`Geist` in `modern`) | ignored unless installed |
| `ui.fontMono` | `CaskaydiaCove Nerd Font` (`Geist Mono` in `modern`) | ignored unless installed |
| `apps.terminal` | `kitty` | |
| `apps.terminalExec` | `kitty` | prefix that runs a command: `foot`, `alacritty -e`, `wezterm start --` |
| `apps.fileManager` | `kitty --class superfile -e spf` | |
| `apps.browser` | `xdg-open "https://"` | |
| `notify.seconds` | `6` | an app's own timeout wins; critical never times out |
| `notify.history` | `60` | |
| `idle.ambient` / `idle.lock` / `idle.dpms` | `300` / `600` / `900` | seconds |
| `hypr.*` | see `config/hypr/theme.lua` | `gaps_in`, `border`, `inactive_opacity`, `dim_inactive`, `dim_strength`, `blur` |
| `modules.<name>` | `true` | `false` skips that module at login |

Hyprland cannot read JSON, so Settings mirrors the keys it needs (`hypr.*`,
`apps.*`, `modules.*`) into `~/.config/hypr/settings.lua` and reloads Hyprland.
Don't edit that file; it is regenerated. `theme.lua` loads it under `pcall`, so
a broken or missing one falls back to the defaults instead of taking the
config down.

## The theming pipeline

Setting a wallpaper repaints everything:

```
wallpaper ──> swww
          └─> wallust run ──> raw palette (kmeans, 16 colors)
                          └─> hypr/bin/tokyo-palette
                              │   clamps hue into the design system's band,
                              │   because wallust has no hue filter
                              └─> hypr/wallust/tokyo.lua    (Hyprland borders)
                                  quickshell/qml_color.json (the whole UI)
                                  kitty, ghostty, superfile, cava, starship, zsh
```

`tokyo-palette` runs as a wallust hook, before the Hyprland reload, so nothing
ever reads a half-updated palette. Every consumer has a hardcoded fallback, so
a missing palette file degrades to the shipped default instead of breaking.
Alert red and warn amber never come from the wallpaper: on this desktop,
colour only ever means something is wrong.

## Optional integrations

Everything below is off until you set it up, and the desktop works without it.

### Agents

The island and Agent Bay show what coding agents are doing, from a bus at
`$XDG_RUNTIME_DIR/agentbus.jsonl`. Two hooks write to it:

- **Claude Code**: register `hypr/bin/agentbus-claude` for `SessionStart`,
  `UserPromptSubmit`, `PreToolUse`, `PostToolUse`, `Notification`, `Stop` and
  `SessionEnd` in `~/.claude/settings.json`. The hook always exits 0, so it can
  never block a tool call.
- **Antigravity**: register `hypr/bin/agentbus-agy` in
  `~/.gemini/config/hooks.json`, with the event name as its argument.

Anything that wants an approval from you can queue one on the island with
`hypr/bin/qs-approve`.

### Comms

Comms is only the client. It talks the plain Matrix client-server API to a
homeserver on `127.0.0.1`, and the networks come in through
[mautrix](https://docs.mau.fi/bridges/) bridges. Neither is installed by
`install.sh`: you need a local homeserver (Comms is built against
[continuwuity](https://continuwuity.org)) and `mautrix-whatsapp` and/or
`mautrix-discord`, running and registered as appservices. Once they are up,
the **Links** page in Comms pairs each network. A new bridge is one more entry
in `networks` in `quickshell/chat/Main.qml`.

### Instant replay

`Super + Ctrl + R` arms [gpu-screen-recorder](https://git.dec05eba.com/gpu-screen-recorder/about/)
to keep the last 30 seconds in memory; clips land in `~/Videos/clips`. It is
off until you arm it, because armed it costs GPU time.

## Keys

`Super + /` opens the full cheatsheet. The deck panels are listed
[above](#the-deck); the rest worth knowing first:

| | |
|---|---|
| `Super + Return` | terminal |
| `Super + E` | file manager |
| `Super + B` | browser |
| `Super + Q` | close window |
| `Super + L` | lock |
| `Super + Shift + S` | screenshot a region (`Print` too) |
| `Super + Shift + C` | pick a colour to the clipboard |
| `Super + Escape` | drop-down scratchpad |
| `Super + Ctrl + T` | start or stop a 25-minute focus session |

The layout is **scrolling**, not dwindle: windows live in columns you pan
across rather than a tree you subdivide.

## Layout

```
config/            symlinked into ~/.config/
  hypr/
    hyprland.lua     entry point
    conf/            monitors, look and feel, animations, input, binds, rules, autostart
    theme.lua        fonts, gaps, colours, apps; reads settings.lua from Settings
    bin/             helpers: telemetry probes, depot, qs-do, set-wallpaper, qs-panel, agent bus hooks
    src/fileindex/   Go file indexer behind the launcher, built by install.sh
  quickshell/
    common/          Theme, Prefs, Sys, Sfx singletons, and the shared components
    frame/ hud/ notify/ auth/ lock/ idle/    the always-on modules
    deck/views/      the 17 panels; rank.js is the launcher's ranking
    apphost/         the C++ host and Quickshell shim the apps run on
    settings/ depot/ deaddrop/ almanac/ agentbay/ chat/ music/
    reactor/ specter/ folio/ shard/ plot/ cortex/    the 13 standalone apps
    settings.json    your settings, written by Settings; git ignores it
  wallust/         palette templates
home/.zshrc        symlinked into ~/
```

Each module directory carries a `common -> ../common` symlink, because
Quickshell does not allow `..` in QML imports. A new module needs
`ln -sfn ../common <name>/common`.

## Tests

```sh
./test.sh                                       # the installer, against a throwaway HOME
~/.config/quickshell/apphost/selftest.sh        # every app loads clean and runs its own checks
~/.config/quickshell/frame/selftest.sh          # the island's state reducers
~/.config/quickshell/deck/selftest.sh           # the launcher's ranking
```

The app selftest runs each app offscreen with `--selftest`, and any output at
all counts as a failure. Comms sends a text and an image into a room on the
local server with no bridge, so nothing leaves the machine; Music is skipped
while it is open, because it holds the Apple session.

## Multi-monitor

`conf/monitors.lua` ships a catch-all only, and it asks for the panel's
`preferred` mode rather than `highres`. Plenty of 1440p monitors advertise a
downscaled 4K mode over HDMI, and taking it at scale 1 makes everything
microscopic. Your own layout goes in `conf/monitors_local.lua`, which git
ignores so a display arrangement never travels with the repo. The installer
seeds it from the `.example`.

```sh
hyprctl monitors          # find your outputs
$EDITOR ~/.config/hypr/conf/monitors_local.lua
hyprctl reload
```

## Notes

- The palette files under `config/hypr/wallust/` and `config/quickshell/qml_color.json`
  are generated. They are committed as defaults so a fresh install looks right
  before you set a wallpaper, which means they show as modified after every
  wallpaper change. Commit them or check them out, either is fine.
- `bin/devprobe` and `bin/forgeprobe` scan `~/codebase` for projects. Point
  `DEV_ROOT` elsewhere if yours live somewhere else.
- The shell replaces swaync, hypridle and hyprpolkitagent rather than wrapping
  them. If any of them is installed and enabled, disable it: two notification
  servers race for one D-Bus name, and whichever loses gets nothing.
  `install.sh` warns about any it finds enabled.

## License

[MIT](LICENSE)
