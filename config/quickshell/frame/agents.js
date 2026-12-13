// What the island's agent card knows about running agent sessions, folded from
// the agent bus (agentbus.jsonl). Plain functions and no QML, so
// frame/selftest.sh can run this file under node.
//
// Also folded here: each session's recent tool calls and the files it touched,
// which the island ignores and qs-agentbay (../agentbay) draws.

var QUIET_MS = 300000;      // RUN / THINKING with no event this long: presumed dead
var WAITING_MS = 900000;    // a session waiting on you is worth showing for longer
var FORGET_MS = 1800000;    // silent this long: drop it, its SessionEnd never came

var HISTORY = 40;           // tool calls kept per session
var FILE_TOOLS = ["Read", "Edit", "Write", "MultiEdit", "NotebookEdit", "apply_patch",   // claude, codex
                  "view_file", "view_file_outline", "code_action", "file_change"];            // agy

var KNOWN = ["SessionStart", "UserPromptSubmit", "PreToolUse", "PostToolUse",
             "Notification", "Stop", "tokens"];

// One line. A Bash command arrives with its newlines and a Text would draw them.
function flat(v) {
    return String(v || "").replace(/\s+/g, " ").trim();
}

// Fold one bus event into the session map, keyed cli:sess. Returns a NEW map
// when anything changed (a QML property only notices a new object) and the
// very same one when not, so callers can compare with ===.
function reduce(map, e, now) {
    if (!e || !e.cli || !e.sess) return map;
    const key = e.cli + ":" + e.sess;

    if (e.ev === "SessionEnd") {
        if (!(key in map)) return map;
        const gone = Object.assign({}, map);
        delete gone[key];
        return gone;
    }
    if (KNOWN.indexOf(e.ev) < 0) return map;

    const t = e.t || now;
    const s = Object.assign({ key: key, cli: e.cli, sess: e.sess, proj: "", state: "IDLE",
                              tool: "", arg: "", msg: "", prompt: "", reply: "", since: t, calls: 0, errs: 0,
                              ctx: 0, last: t, events: [], files: {} }, map[key] || {});
    s.last = t;
    if (e.cwd) s.proj = e.cwd.slice(e.cwd.lastIndexOf("/") + 1);

    switch (e.ev) {
    case "SessionStart":     s.state = "IDLE"; s.since = t; break;
    case "UserPromptSubmit": s.state = "THINKING"; s.tool = ""; s.arg = ""; s.msg = ""; s.since = t;
                             s.prompt = flat(e.msg); s.reply = ""; break;
    case "PreToolUse":       s.state = "RUN"; s.tool = e.tool || "?"; s.arg = flat(e.arg); s.since = t; break;
    case "PostToolUse":
        // `since` still holds the PreToolUse time: that gap is the call's length.
        // A CLI with no PreToolUse (agy) says so with its own ms, -1 = unknown.
        s.events = s.events.concat([{ tool: e.tool || "?", arg: flat(e.arg), err: !!e.err,
                                      ms: e.ms !== undefined ? e.ms : t - s.since, t: t }]).slice(-HISTORY);
        if (e.arg && FILE_TOOLS.indexOf(e.tool) >= 0) {
            s.files = Object.assign({}, s.files);
            s.files[e.arg] = (s.files[e.arg] || 0) + 1;
        }
        s.state = "THINKING"; s.tool = ""; s.arg = ""; s.calls++;
        if (e.err) s.errs++; s.since = t; break;
    case "Notification":
        // "Claude is waiting for your input" means the turn is over, not that
        // the agent is running, so only a permission wait counts as WAITING.
        // ponytail: this reads the message text because the bus does not carry
        // the hook's notification_type. Add that field to agentbus-claude if
        // the wording ever changes.
        if (/permission/i.test(e.msg || "")) { s.state = "WAITING"; s.msg = flat(e.msg); s.since = t; }
        break;
    case "Stop":             s.state = "IDLE"; s.tool = ""; s.arg = ""; s.reply = flat(e.msg); break;
    case "tokens":           s.ctx = e.ctx || 0; break;
    }

    const next = Object.assign({}, map);
    next[key] = s;
    for (const k in next) if (now - next[k].last > FORGET_MS) delete next[k];
    return next;
}

// The sessions worth showing right now, most recently active first.
function live(map, now) {
    return Object.keys(map).map(k => map[k]).filter(s =>
        s.state === "WAITING" ? now - s.last < WAITING_MS
        : s.state === "IDLE" ? false
        : now - s.last < QUIET_MS
    ).sort((a, b) => b.last - a.last);
}

// Same sessions in the same states: lets a periodic sweep skip a redundant
// assignment, which would rebuild the card for nothing.
function sig(list) {
    return list.map(s => s.key + ":" + s.state).join("|");
}
