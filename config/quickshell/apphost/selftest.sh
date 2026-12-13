#!/bin/sh
# Selftest for the qs-* apps (settings, deaddrop, almanac, agentbay, chat, depot, music, reactor, plot, cortex).
#
# The apps draw with common/ unchanged; shim/ stands in for the slice of
# Quickshell that common/ uses. If common/ starts using more, nothing in
# Quickshell breaks -- only these apps do, and only at load. So the load is
# the test: every app with --selftest, offscreen, where each runs its own
# checks and quits, and any output at all is a failure (QML logs go to
# journald, not stderr, unless forced).
#   run: ~/.config/quickshell/apphost/selftest.sh
set -e
cd "$(dirname "$0")"
QS=$(cd .. && pwd)
fail() { echo "FAIL: $1" >&2; exit 1; }
APPS="settings deaddrop almanac agentbay chat depot music reactor plot cortex"

# 0. Installed, current, and findable from the Cyber search.
for app in $APPS; do
    BIN=$HOME/.local/bin/qs-$app
    [ -x "$BIN" ] || fail "qs-$app not installed -- see the build line at the top of CMakeLists.txt"
    for f in main.cpp shim/*.h; do
        [ "$BIN" -nt "$f" ] || fail "$f is newer than qs-$app -- rebuild and install"
    done
    grep -q "^Exec=$BIN\$" "$HOME/.local/share/applications/qs-$app.desktop" \
        || fail "qs-$app launcher entry missing or stale: the Cyber search will not find it"
done

# 1. Every app loads clean and passes its own --selftest. qs-chat also sends a
# text and this image into its own unbridged test room (see chat/Main.qml).
H=$(mktemp -d); trap 'rm -rf "$H"' EXIT
python3 -c "from PIL import Image; Image.new('RGB', (12, 9), (40, 90, 160)).save('$H/selftest-probe.png')"
export QS_CHAT_SELFTEST_FILE="$H/selftest-probe.png"
for app in $APPS; do
    [ "$app" = music ] && continue   # step 1b
    OUT=$(QT_FORCE_STDERR_LOGGING=1 QT_QPA_PLATFORM=offscreen timeout 40 "$HOME/.local/bin/qs-$app" --selftest 2>&1) \
        || fail "qs-$app exited non-zero: $OUT"
    [ -z "$OUT" ] || fail "qs-$app printed something:
$OUT"
done

# 1b. music: walks library, a playlist, a search and an artist against Apple
# for real, so it needs the network and a signed-in session, and it cannot
# share that session with a running qs-music. Offscreen, Chromium reports it
# has no GPU; those three lines are the only output allowed.
if pgrep -x qs-music >/dev/null; then
    echo "qs-music: skipped (it is open, and holds the Apple session)"
else
    OUT=$(QT_FORCE_STDERR_LOGGING=1 QT_QPA_PLATFORM=offscreen timeout 60 "$HOME/.local/bin/qs-music" --selftest 2>&1 \
          | grep -v -e 'createPlatformVulkanInstance' -e 'QVulkanInstance: Failed' -e 'GPUInfo not initialized') \
        || true
    [ -z "$OUT" ] || fail "qs-music printed something (signed out? see Main.qml's selftest):
$OUT"
fi

# 2. settings: hypr/theme.lua survives whatever settings.lua holds -- missing,
# broken, erroring, not a table -- and a saved `false` stays false.
mkdir -p "$H/.config/hypr"
probe() { HOME=$H lua -e "local t = dofile('$HOME/.config/hypr/theme.lua')
                          io.write(tostring(t.gaps_in), ' ', tostring(t.blur))"; }
[ "$(probe)" = "4 true" ] || fail "theme.lua defaults wrong without settings.lua"
echo 'return { gaps_in = 9, blur = false }' > "$H/.config/hypr/settings.lua"
[ "$(probe)" = "9 false" ] || fail "theme.lua ignores settings.lua (or turns false into the default)"
for bad in 'return { gaps_in = ' 'error("boom")' 'return 5'; do
    echo "$bad" > "$H/.config/hypr/settings.lua"
    [ "$(probe)" = "4 true" ] || fail "theme.lua breaks on settings.lua: $bad"
done

# 2b. settings: what Main.qml's luaFor writes from a hostile settings.json
# (a string where a number goes, NaN, unknown keys, quotes, a newline) is a
# table theme.lua reads back as meant, apps and modules included.
qs_lua() { QT_FORCE_STDERR_LOGGING=1 QT_QPA_PLATFORM=offscreen timeout 40 \
           "$HOME/.local/bin/qs-settings" --selftest --print-lua 2>&1 | sed 's/^qml: //'; }
qs_lua > "$H/.config/hypr/settings.lua"
GOT=$(HOME=$H lua -e "local t = dofile('$HOME/.config/hypr/theme.lua')
      io.write(t.gaps_in, ' ', tostring(t.blur), ' ', t.border, ' ', t.apps.terminal, '|', t.apps.browser,
               ' ', tostring(t.modules.hud), ' ', tostring(t.modules.deck), ' ', tostring(t.modules.idle))") \
    || fail "theme.lua cannot load what qs-settings writes"
[ "$GOT" = '9 false 1 foot "a\b"]]--|xdg-open "https://" false true nil' ] \
    || fail "settings.lua round trip: $GOT"

# 3. almanac: the scanner's parsers and week arithmetic.
"$HOME/.config/hypr/bin/almanac-scan" --selftest >/dev/null || fail "almanac-scan selftest"

# 3b. chat: what an attachment's message says about its file.
"$HOME/.config/hypr/bin/qs-chat-upload" --selftest >/dev/null || fail "qs-chat-upload selftest"

# 3c. depot: the pacman / AUR output parsers, and package-name checking.
"$HOME/.config/hypr/bin/depot" --selftest >/dev/null || fail "depot selftest"

# reactor (qs-reactor's helper) and qs-do (every app's remote): their parsers,
# the refusals (a signal to someone else's process, a malformed unit name),
# and a real listener taking orders through a throwaway pipe.
"$HOME/.config/hypr/bin/reactor" --selftest >/dev/null || fail "reactor selftest"
timeout 20 "$HOME/.config/hypr/bin/qs-do" --selftest >/dev/null || fail "qs-do selftest"
# plot (qs-plot's engine): the expression allowlist, maths-or-words, and
# numeric sameness.
"$HOME/.config/hypr/bin/plot" --selftest >/dev/null || fail "plot selftest"

# 4. agentbay: the reducer it shares with the island.
node "$QS/frame/agents.test.js" >/dev/null || fail "frame/agents.js reducer"

# 5. deaddrop: the whole vault round trip, through the app's own functions,
# against a throwaway vault and keyring: create, write, lock, refuse a wrong
# passphrase, open, read back. Then the file itself: owner-only, and not
# plaintext.
mkdir -m 700 "$H/gnupg"
OUT=$(GNUPGHOME="$H/gnupg" QS_DEADDROP_VAULT="$H/drop/vault.gpg" QT_FORCE_STDERR_LOGGING=1 \
      QT_QPA_PLATFORM=offscreen timeout 30 "$HOME/.local/bin/qs-deaddrop" --selftest 2>&1) \
    || fail "qs-deaddrop round trip exited non-zero: $OUT"
gpgconf --homedir "$H/gnupg" --kill gpg-agent 2>/dev/null || true
[ -z "$OUT" ] || fail "qs-deaddrop round trip:
$OUT"
[ "$(stat -c %a "$H/drop" "$H/drop/vault.gpg" | tr '\n' ' ')" = "700 600 " ] || fail "vault is readable by others"
grep -q s3cret "$H/drop/vault.gpg" && fail "vault holds plaintext"

echo "qs apps selftest: ok"
