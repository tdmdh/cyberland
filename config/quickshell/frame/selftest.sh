#!/bin/sh
# Selftest for the frame module (Smart Dynamic Cyber Island).
#
# Asserts the module loads clean, that the island's animation gating holds, and
# that the approval card answers a Claude Code permission request end to end,
# and that the hover cards behave (the parts of them a script can reach).
#
# The gating matters because of one measured fact: on this island, zero running
# animations costs 0.00% CPU and *any* running animation costs 1-2%, near enough
# regardless of how many. An animation on a row faded to opacity 0 draws nothing
# and still bills full price, so the `running:` gates are the only thing keeping
# idle modes free -- and nothing about the UI looks wrong when one goes missing.
#   run: ~/.config/quickshell/frame/selftest.sh
set -e

QS=~/.config/quickshell
fail() { echo "FAIL: $1" >&2; exit 1; }

# 1. Every infinite animation in the island is gated on something.
UNGATED=$(grep -B3 'loops: Animation.Infinite' "$QS/frame/shell.qml" \
          | grep -c 'running: true' || true)
[ "$UNGATED" = "0" ] || fail "$UNGATED infinite animation(s) hardcoded running: true"

grep -q 'running: pip.running' "$QS/common/Pip.qml" || fail "Pip lost its running gate"
grep -q '^Pip 1.0 Pip.qml$'     "$QS/common/qmldir" || fail "Pip not registered in qmldir"
grep -q '^Readout 1.0 Readout.qml$' "$QS/common/qmldir" || fail "Readout not registered in qmldir"

# 1b. The island is the only part of the frame that takes input. An empty mask
# here is silent: the island simply stops responding and still looks right.
grep -q 'mask: Region { item: hoverZone }' "$QS/frame/shell.qml" \
  || fail "island input mask is gone -- hover and click are dead"

# 1c. Resting is the all-day mode. Anything looping in it holds the compositor
# at full rate forever -- 8% GPU against 33% when one 4px square breathed.
# Transient modes may animate; this one may not.
RESTING=$(sed -n '/6. RESTING STATE/,/7. THRESHOLD SENTINELS/p' "$QS/frame/shell.qml")
echo "$RESTING" | grep -q 'Animation.Infinite' \
  && fail "resting mode animates again -- that is ~25 points of GPU, all day"

# 1d. The workspace segment is on screen in every mode, resting included, so
# the same rule holds for it.
WS=$(sed -n '/0. WORKSPACE SEGMENT/,/1. OSD MODE/p' "$QS/frame/shell.qml")
[ -n "$WS" ] || fail "workspace segment markers missing -- check 1d is not checking anything"
echo "$WS" | grep -q 'Animation.Infinite' \
  && fail "workspace segment animates -- it is on screen all day"

# 1e. Every chip that can stay lit for hours -- disk, mouse, compute through a
# whole gaming session -- is a still Bead. Pip blinks forever; none may return.
grep -q 'Pip {' "$QS/frame/shell.qml" && fail "a blinking Pip is back in the island"

# 1f. Focus mode can hold the island for hours: as still as resting.
FOCUS=$(sed -n '/4b. FOCUS MODE/,/5. COMPUTE MODE/p' "$QS/frame/shell.qml")
[ -n "$FOCUS" ] || fail "focus mode markers missing -- check 1f is not checking anything"
echo "$FOCUS" | grep -qE 'Animation\.Infinite|Timer \{' && fail "focus mode ticks -- it is on screen for hours"

# 2. The module actually loads -- catches a broken Pip wiring or QML syntax.
# If frame is already up, reload it in place and read that reload's log:
# launching a second instance stacked two islands on the desktop.
# A reload that fails leaves Quickshell running the old island but no longer
# watching the file, so after fixing one, restart frame (kill it, qs -d -c frame).
running() {
    # pgrep -f would also match this script's own command line.
    for p in $(pgrep -x qs); do
        tr '\0' ' ' < "/proc/$p/cmdline" | grep -q -- '-c frame' && return 0
    done
    return 1
}
loads() { qs log -c frame -t 5000 2>&1 | grep -c 'Configuration Loaded'; }
LOG=$(mktemp)
if running; then
    before=$(loads)
    touch "$QS/frame/shell.qml"
    i=0
    until [ "$(loads)" -gt "$before" ] || [ $i -gt 20 ]; do i=$((i+1)); sleep 0.25; done
    qs log -c frame -t 400 2>&1 \
        | awk '/Reloading configuration/{buf=""} {buf=buf"\n"$0} END{print buf}' > "$LOG"
else
    qs -d -c frame >"$LOG" 2>&1
    sleep 3
fi
grep -q 'Configuration Loaded' "$LOG" || { cat "$LOG" >&2; fail "frame did not load"; }
grep -qiE 'error|warning|is not a type|Cannot assign' "$LOG" && { cat "$LOG" >&2; fail "QML diagnostics on load"; }

running || fail "frame daemon not running after launch"

# 3. Approval round trip: the real hook, the IPC door and the answer path. A
# fake permission request goes in through hypr/bin/qs-approve and the answer is
# given the way the keybind gives it. QS_APPROVE_FORCE stops the hook stepping
# aside because the asking terminal is focused -- which it usually is, here.
HOOK=~/.config/hypr/bin/qs-approve
BUS="${XDG_RUNTIME_DIR:-/tmp}/agentbus.jsonl"
pending() { qs -c frame ipc call island pending 2>/dev/null; }
# hook <request json> -> starts the hook in the background, waits for its card
start() {
    OUT=$(mktemp)
    printf '%s' "$1" | QS_APPROVE_FORCE=1 "$HOOK" > "$OUT" &
    HOOKPID=$!
    i=0; until [ "$(pending)" = "1" ] || [ $i -gt 30 ]; do i=$((i+1)); sleep 0.1; done
    [ "$(pending)" = "1" ] || { kill $HOOKPID 2>/dev/null; rm -f "$OUT"; fail "request never reached the island"; }
}
# round <request json> <allow|deny> -> the hook's stdout
round() {
    start "$1"
    sleep 0.6        # the card ignores answers for its first 400ms
    qs -c frame ipc call island "$2" >/dev/null
    wait $HOOKPID || true
    cat "$OUT"; rm -f "$OUT"
}
REQ='{"tool_name":"Bash","tool_input":{"command":"ls -la"},"session_id":"selftest"}'
round "$REQ" allow | grep -q '"behavior":"allow"' || fail "allow never reached Claude"
round "$REQ" deny  | grep -q '"behavior":"deny"'  || fail "deny never reached Claude"
# A subject starting with "-" used to fail the ipc call and skip the card.
round '{"tool_name":"Grep","tool_input":{"pattern":"-rn x"},"session_id":"selftest"}' allow \
    | grep -q '"behavior":"allow"' || fail "a subject starting with - never reached the card"
[ "$(pending)" = "0" ] || fail "a request is still queued after being answered"

# The hover preview: an Edit reaches the card as a diff.
start '{"tool_name":"Edit","tool_input":{"file_path":"/tmp/x","old_string":"old line","new_string":"new line"},"session_id":"selftest"}'
DETAIL=$(qs -c frame ipc call island detail 2>/dev/null)
sleep 0.6; qs -c frame ipc call island deny >/dev/null; wait $HOOKPID || true; rm -f "$OUT"
printf '%s' "$DETAIL" | grep -q '^- old line$' && printf '%s' "$DETAIL" | grep -q '^+ new line$' \
    || fail "an Edit's preview did not reach the card as a diff (got: $DETAIL)"

# The terminal answered first (or the session moved on): the card must retire
# and the hook must wake with nothing to say. SessionEnd afterwards keeps the
# fake session out of the agent view.
# Asserted on the hook exiting within 3s, NOT on the request leaving the queue:
# the hook's own 45s ceiling also empties the queue, so that check passes even
# when the retire never fires.
start "$REQ"
printf '{"t":%s000,"cli":"claude","sess":"selftest","ev":"Stop"}\n' "$(date +%s)" >> "$BUS"
i=0; while kill -0 $HOOKPID 2>/dev/null && [ $i -lt 30 ]; do i=$((i+1)); sleep 0.1; done
printf '{"t":%s000,"cli":"claude","sess":"selftest","ev":"SessionEnd"}\n' "$(date +%s)" >> "$BUS"
if kill -0 $HOOKPID 2>/dev/null; then
    kill $HOOKPID; wait $HOOKPID 2>/dev/null || true; rm -f "$OUT"
    fail "the hook was not woken when its request retired"
fi
wait $HOOKPID || true
[ "$(pending)" = "0" ] || fail "the card outlived its session"
[ -z "$(cat "$OUT")" ] || fail "a retired request still produced a decision"
rm -f "$OUT"

# Steps aside at once, printing nothing: a subject the card could not show
# whole, and a question that is not a permission.
LONG=$(printf 'x%.0s' $(seq 1 101))
for req in "{\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"$LONG\"},\"session_id\":\"selftest\"}" \
           '{"tool_name":"AskUserQuestion","tool_input":{"question":"which?"},"session_id":"selftest"}'; do
    out=$(printf '%s' "$req" | QS_APPROVE_FORCE=1 timeout 3 "$HOOK") || fail "hook did not step aside promptly"
    [ -z "$out" ] || fail "hook answered something it must leave to the terminal"
done
[ "$(pending)" = "0" ] || fail "a request the hook should have skipped reached the card"

# 4. Capture. What counts as "mic" and "cast" is a pair of plain functions in
# priv.js, checked here under node against the property shapes PipeWire really
# gives: a sink monitor read by cava or a recorder is not a mic, and a webcam is
# not a screen share.
node -e '
const assert = require("assert");
eval(require("fs").readFileSync(process.argv[1] + "/frame/priv.js", "utf8"));
assert.ok(isMic({ "media.class": "Stream/Input/Audio" }));
assert.ok(!isMic({ "media.class": "Stream/Input/Audio", "stream.capture.sink": "true" }));
assert.ok(!isMic({ "media.class": "Stream/Output/Audio" }));
assert.ok(!isMic({ "media.class": "Audio/Source" }));
assert.ok(!isMic(undefined) && !isMic({}));
assert.ok(isCast({ "media.class": "Video/Source", "node.name": "xdph-streaming-DP-1-1234" }));
assert.ok(!isCast({ "media.class": "Video/Source", "node.name": "v4l2_input.usb-cam" }));
assert.ok(!isCast({ "media.class": "Stream/Input/Video", "node.name": "xdph-streaming-x" }));
assert.ok(!isCast(undefined) && !isCast({}));
' "$QS" || fail "priv.js rules for mic / cast"

# The chip stays lit for as long as a call lasts, so it may not loop: one
# running animation holds the desktop at full composite rate for all of it.
CAP=$(sed -n '/7b. CAPTURE SENTINELS/,/7c. EXPANDED CARDS/p' "$QS/frame/shell.qml")
[ -n "$CAP" ] || fail "capture chip markers missing -- the check below would check nothing"
echo "$CAP" | grep -qE 'Animation\.Infinite|Pip \{' \
    && fail "capture chip animates -- it is on screen for a whole call"

qs -c frame ipc show 2>/dev/null | grep -q 'function replay(' || fail "capture IPC door is gone"

# 5. Hover cards. Hover itself cannot be driven from a script (nothing produces
# a pointer-enter on a layer surface), so the parts around it are checked.
#
# The session reducer behind the agent card, under node.
node "$QS/frame/agents.test.js" >/dev/null || fail "agents.js session reducer"

# The QML components, driven headless under Qt's own event delivery (every
# frame/test/tst_*.qml). The media card's controls are clicked for real: each
# calls the player, none falls through to the island's own click zone, and an
# unusable one stays inert. The block grid is checked for its footprint, its
# sweep, and above all its gate: an inactive one must never tick, or it wakes
# the compositor all day.
if [ -x /usr/lib/qt6/bin/qmltestrunner ]; then
    ( cd "$QS/frame/test" && QT_QPA_PLATFORM=offscreen timeout 90 \
        /usr/lib/qt6/bin/qmltestrunner -input . 2>&1 ) | grep -q ', 0 failed,' \
        || fail "a frame/test QtTest failed (run qmltestrunner -input . in frame/test for the detail)"
fi

# The cards are transient, but a loop that outlived the hover would hold the
# desktop at full composite rate, so they may not loop at all.
grep -q 'Animation.Infinite' "$QS/frame/MediaCard.qml" "$QS/frame/AgentCard.qml" \
    && fail "a card animates forever"
CARDS=$(sed -n '/7c. EXPANDED CARDS/,/8. HOVER \/ CLICK TARGET/p' "$QS/frame/shell.qml")
[ -n "$CARDS" ] || fail "expanded-card markers missing -- the check below would check nothing"
echo "$CARDS" | grep -q 'Animation.Infinite' && fail "the expanded cards animate forever"
qs -c frame ipc show 2>/dev/null | grep -q 'target expand' || fail "the expand IPC door is gone"

# Raise and lower. Open, the island is taller than the band it hangs from and has
# to draw over windows, which the Bottom layer cannot: it must be on Top (layer 2)
# while pinned and back on Bottom (layer 1) after. A phantom running agent makes
# it expandable; SessionEnd afterwards keeps it out of the agent view.
# Run this with the pointer off the island: hover holds it open.
layer() {
    hyprctl layers -j | jq -r '[.[] | .levels | to_entries[]
        | select(.value[]?.namespace == "quickshell") | .key] | unique | join(",")'
}
printf '{"t":%s000,"cli":"claude","sess":"selftest","ev":"PreToolUse","tool":"Read","arg":"x","cwd":"/tmp/selftest"}\n' "$(date +%s)" >> "$BUS"
sleep 0.4
qs -c frame ipc call expand toggle >/dev/null
sleep 1.2
UP=$(layer)
qs -c frame ipc call expand toggle >/dev/null
sleep 1.6
DOWN=$(layer)
printf '{"t":%s000,"cli":"claude","sess":"selftest","ev":"SessionEnd"}\n' "$(date +%s)" >> "$BUS"
[ "$UP" = "2" ] || fail "pinned open, the island is on layer '$UP', not Top (2): it would draw under windows"
[ "$DOWN" = "1" ] || fail "unpinned, the island is on layer '$DOWN', not back on Bottom (1) -- is the pointer on it?"

# Notifications. notify hands its live popups to the island through a runtime
# file; one arriving must open the island by itself and lift it to Overlay (3),
# over fullscreen windows. Dismissed the way the card dismisses, it settles.
NID=$(notify-send -p -a selftest "frame selftest" "notification round trip")
sleep 1.2
UP=$(layer)
qs -c notify ipc call notify dismiss "$NID" >/dev/null
sleep 1.6
DOWN=$(layer)
[ "$UP" = "3" ] || fail "a notification left the island on layer '$UP', not Overlay (3) -- is notify running?"
[ "$DOWN" = "1" ] || fail "dismissed, the island is on layer '$DOWN', not back on Bottom (1)"

# 6. Focus session over IPC: start, read back, stop.
qs -c frame ipc call focus start 3 >/dev/null
[ "$(qs -c frame ipc call focus remaining)" = "3" ] || fail "focus session did not start"
qs -c frame ipc call focus stop >/dev/null
[ "$(qs -c frame ipc call focus remaining)" = "0" ] || fail "focus session did not stop"

# 7. cava runs while music plays (the bars are live) and not otherwise. A fake
# MPRIS player stands in for real music.
FRAMEPID=""
for p in $(pgrep -x qs); do
    tr '\0' ' ' < "/proc/$p/cmdline" | grep -q -- '-c frame' && FRAMEPID=$p
done
cava_up() { pgrep -P "$FRAMEPID" -x cava >/dev/null; }
python3 "$QS/frame/test/fakeplayer.py" 20 >/dev/null 2>&1 &
FAKE=$!
sleep 2.5
cava_up; PLAYING=$?
kill $FAKE 2>/dev/null; wait $FAKE 2>/dev/null || true
[ "$PLAYING" = "0" ] || fail "cava is not running with music playing -- the bars stand still"

rm -f "$LOG"
echo "frame selftest: ok"
