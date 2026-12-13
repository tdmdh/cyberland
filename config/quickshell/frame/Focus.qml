// Focus session: a countdown the island shows as its "focus" mode.
//
// The readout is whole minutes off a minute-precision clock, so the island
// redraws once a minute and costs nothing in between. The end itself is a
// one-shot Timer, exact to the second.
//
//   qs -c frame ipc call focus start 25 | stop | toggle | remaining
//   SUPER+CTRL+T toggles a 25-minute session (conf/binds.lua)
import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: focus

    property double endAt: 0        // epoch ms; 0 = no session
    property int    total: 0        // minutes the session was started with
    readonly property bool on: endAt > 0

    SystemClock { id: clk; precision: SystemClock.Minutes }
    // Ceil: at 24m10s left it reads 25, and it reads 0 only once it is over.
    // clk.date is floored to the minute, so it is only the re-evaluation
    // trigger; the time itself is Date.now().
    readonly property int left: on ? (clk.date, Math.max(0, Math.ceil((endAt - Date.now()) / 60000))) : 0
    readonly property bool closing: on && left <= 5

    signal done()

    function start(minutes: int): void {
        const m = Math.max(1, Math.min(600, minutes));
        focus.total = m;
        focus.endAt = Date.now() + m * 60000;
        endTimer.interval = m * 60000;
        endTimer.restart();
    }
    function stop(): void {
        endTimer.stop();
        // For qs-almanac's FOCUS track: when it ended, and the minutes it ran.
        if (focus.on) {
            const ran = Math.round((Date.now() - (focus.endAt - focus.total * 60000)) / 60000);
            if (ran > 0) Quickshell.execDetached(["sh", "-c",
                'mkdir -p "$HOME/.local/share/almanac" && echo "$(date +%s) $1" >> "$HOME/.local/share/almanac/focus.log"',
                "sh", "" + ran]);
        }
        focus.endAt = 0;
    }

    Timer {
        id: endTimer
        onTriggered: { focus.stop(); focus.done(); }
    }

    IpcHandler {
        target: "focus"
        function start(minutes: int): void { focus.start(minutes); }
        function stop(): void { focus.stop(); }
        function toggle(): void { if (focus.on) focus.stop(); else focus.start(25); }
        function remaining(): int { return focus.left; }
    }
}
