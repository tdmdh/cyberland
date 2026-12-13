const assert = require("assert");
eval(require("fs").readFileSync(__dirname + "/agents.js", "utf8"));

const T = 1_000_000_000_000;
const ev = (o) => Object.assign({ cli: "claude", sess: "s1", t: T }, o);
let m = {};
const frozen = m;

// a turn: prompt, two tools (one fails), stop
m = reduce(m, ev({ ev: "SessionStart", cwd: "/home/u/codebase/noname" }), T);
assert.equal(m["claude:s1"].proj, "noname");
assert.equal(live(m, T).length, 0, "a session that has not started a turn is not running");
m = reduce(m, ev({ ev: "UserPromptSubmit", msg: "fix\n the bar", t: T + 1000 }), T + 1000);
assert.equal(m["claude:s1"].prompt, "fix the bar");
assert.equal(m["claude:s1"].state, "THINKING");
m = reduce(m, ev({ ev: "PreToolUse", tool: "Bash", arg: "git status", t: T + 2000 }), T + 2000);
assert.deepEqual([m["claude:s1"].state, m["claude:s1"].tool, m["claude:s1"].arg], ["RUN", "Bash", "git status"]);
assert.equal(m["claude:s1"].since, T + 2000);
m = reduce(m, ev({ ev: "PostToolUse", tool: "Bash", err: true, t: T + 3000 }), T + 3000);
assert.deepEqual([m["claude:s1"].state, m["claude:s1"].calls, m["claude:s1"].errs, m["claude:s1"].tool],
                 ["THINKING", 1, 1, ""]);
assert.equal(live(m, T + 3000).length, 1);
m = reduce(m, ev({ ev: "tokens", ctx: 84000, t: T + 3500 }), T + 3500);
assert.equal(m["claude:s1"].ctx, 84000);
m = reduce(m, ev({ ev: "Stop", msg: "Fixed.", t: T + 4000 }), T + 4000);
assert.deepEqual([m["claude:s1"].prompt, m["claude:s1"].reply], ["fix the bar", "Fixed."]);
assert.equal(live(m, T + 4000).length, 0, "Stop ends the run");

// history: the failed Bash call above, 1s long, and no file for it
assert.deepEqual(m["claude:s1"].events.map(x => [x.tool, x.err, x.ms]), [["Bash", true, 1000]]);
assert.deepEqual(m["claude:s1"].files, {});
let h = reduce({}, ev({ ev: "PreToolUse", tool: "Edit", arg: "/a/x.qml" }), T);
const before = h["claude:s1"];
h = reduce(h, ev({ ev: "PostToolUse", tool: "Edit", arg: "/a/x.qml", t: T + 250 }), T + 250);
h = reduce(h, ev({ ev: "PostToolUse", tool: "Edit", arg: "/a/x.qml", t: T + 300 }), T + 300);
assert.equal(h["claude:s1"].files["/a/x.qml"], 2);
assert.equal(h["claude:s1"].events[0].ms, 250);
assert.equal(before.events.length, 0, "an old map's session is never mutated");
for (let i = 0; i < HISTORY + 5; i++) h = reduce(h, ev({ ev: "PostToolUse", tool: "Read", arg: "f" + i }), T);
assert.equal(h["claude:s1"].events.length, HISTORY, "history is capped");

// agy: no PreToolUse, so its calls carry ms -1 and its file tools still count
let g = reduce({}, { cli: "agy", sess: "a1", t: T, ev: "UserPromptSubmit", cwd: "/w/proj" }, T);
g = reduce(g, { cli: "agy", sess: "a1", t: T + 900, ev: "PostToolUse", tool: "view_file", arg: "/w/proj/a.txt", ms: -1 }, T + 900);
assert.equal(g["agy:a1"].events[0].ms, -1);
assert.equal(g["agy:a1"].files["/w/proj/a.txt"], 1);
assert.equal(g["agy:a1"].proj, "proj");

// idle notification is not "running"; a permission wait is
m = reduce(m, ev({ ev: "Notification", msg: "Claude is waiting for your input", t: T + 5000 }), T + 5000);
assert.equal(live(m, T + 5000).length, 0, "waiting for input means the turn is over");
m = reduce(m, ev({ ev: "Notification", msg: "Claude needs your permission to use Bash", t: T + 6000 }), T + 6000);
assert.equal(m["claude:s1"].state, "WAITING");
assert.equal(m["claude:s1"].reply, "Fixed.", "a notification keeps the last reply");
assert.equal(live(m, T + 6000).length, 1);

// staleness: a silent RUN goes quiet, a WAITING one is kept longer
let r = reduce({}, ev({ ev: "PreToolUse", tool: "Read", arg: "x" }), T);
assert.equal(live(r, T + QUIET_MS - 1).length, 1);
assert.equal(live(r, T + QUIET_MS + 1).length, 0, "presumed dead");
let w = reduce({}, ev({ ev: "Notification", msg: "needs your permission" }), T);
assert.equal(live(w, T + QUIET_MS + 1).length, 1, "waiting outlasts quiet");
assert.equal(live(w, T + WAITING_MS + 1).length, 0);

// forgetting, ending, ordering
let f = reduce({}, ev({ ev: "PreToolUse", sess: "old", tool: "Read", arg: "x" }), T);
f = reduce(f, ev({ ev: "PreToolUse", sess: "new", tool: "Read", arg: "y", t: T + FORGET_MS + 5 }), T + FORGET_MS + 5);
assert.ok(!("claude:old" in f) && ("claude:new" in f), "long-silent sessions are dropped");
let two = reduce({}, ev({ ev: "PreToolUse", sess: "a", tool: "Read", arg: "1", t: T }), T);
two = reduce(two, ev({ ev: "PreToolUse", sess: "b", tool: "Read", arg: "2", t: T + 10 }), T + 10);
assert.deepEqual(live(two, T + 20).map(s => s.sess), ["b", "a"], "most recent first");
two = reduce(two, ev({ ev: "SessionEnd", sess: "b", t: T + 30 }), T + 30);
assert.deepEqual(live(two, T + 40).map(s => s.sess), ["a"]);

// no-ops return the very same map; the input is never mutated
assert.strictEqual(reduce(m, { ev: "PreToolUse" }, T), m, "no cli/sess");
assert.strictEqual(reduce(m, ev({ ev: "SomethingNew" }), T), m, "unknown event");
assert.strictEqual(reduce(m, ev({ ev: "SessionEnd", sess: "nobody" }), T), m, "ending an unknown session");
assert.deepEqual(frozen, {}, "input map mutated");

// sig ignores everything but who is live and in what state
const a = live(reduce({}, ev({ ev: "PreToolUse", tool: "Read", arg: "1" }), T), T);
const b = live(reduce({}, ev({ ev: "PreToolUse", tool: "Edit", arg: "2" }), T), T);
assert.equal(sig(a), sig(b));

// a multi-line command is one line by the time a Text sees it
const ml = reduce({}, ev({ ev: "PreToolUse", tool: "Bash", arg: "  S=/tmp/x\n\techo  hi\n grim  " }), T);
assert.equal(ml["claude:s1"].arg, "S=/tmp/x echo hi grim");
assert.equal(flat(undefined), "");
const wn = reduce({}, ev({ ev: "Notification", msg: "Claude needs your permission\nto use Bash" }), T);
assert.equal(wn["claude:s1"].msg, "Claude needs your permission to use Bash");
console.log("agents.js ok");
