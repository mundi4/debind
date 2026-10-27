// Runs the checks named on the command line, every one of them, and ends with one summary line.
//   npm run check -- <name> [<name>...]
//   npm run check -- --all          every name but templates
//   npm run check -- --release      every name
//
// **Which names fit which change is the `testing` skill's table, and only there.** A name added to
// NAMES goes into that table in the same change.
//
// **No name is an error, not "everything".** The session that made the change is the one that knows
// a `Solver.lua` edit touched comments alone, so it names what to run; a default would run the slow
// specs for that edit, or skip something for another.
//
// The names are grouped by cost, not by topic: being able to skip a check is worth something only
// when it is expensive. `static` is a dozen file reads that together take about a second, so they are
// never chosen one by one.
//
// **Every named check runs, whatever fails before it**, and in NAMES order whatever order they were
// given in. No check writes anything another one reads, so the order changes no result; it is fixed
// so two runs print alike. A check that started writing what another reads would break that, and
// would have to say so here.
//
// Exit codes, the same for every part: 0 passed, 1 failed, 3 could not run (`SKIP`: an input the
// environment may legitimately lack, such as `wow-reference` in CI). A `SKIP` does not fail the run;
// it always shows in the summary line. **The one exception is `templates` under `--release`**: a
// release is the moment that check exists for, so a release that could not reach Blizzard's source
// fails and is re-run, rather than shipping unchecked. Every other skip stays
// a skip there too, since CI never has `wow-reference` and the attribute rule would stop every tag.
//
// **`--all` and `--release` run the specs with `tests/run.lua --all`**, not as `specs` plus the slow
// names one by one. The slow list lives in `tests/run.lua`, and a slow spec added there would
// otherwise be run by no name and nowhere, CI included, while every run passed. `judgment` and
// `solver` are for naming one slow spec when the change reaches it.
//
// **The two passes of a spec name run at the same time; everything else runs one after another.**
// The passes are nearly all of a run's time, and they cannot touch each other: each is its own
// `tests/run.lua` process loading its own addon, and the runner never passes `--update-golden`, the
// one flag that makes it write. The other parts stay in sequence, so their lines appear as they
// finish and a check that one day writes what another reads fails the same way every run rather
// than now and then.

const { spawn } = require("child_process");
const fs = require("fs");
const path = require("path");

const root = path.join(__dirname, "..");
const node = (script, ...args) => [process.execPath, [path.join("tools", script), ...args]];
const lua = (...args) => ["lua5.1", ["tests/run.lua", ...args]];

// [name, parts, inAll, swept]. A part is [label, command]. A name with one part prints as the name
// alone. `swept` names are covered by `specs` under `--all` (see above) and are not run on their own.
const NAMES = [
    ["static", [
        ["syntax", node("check-syntax.js")],
        ["xml", node("check-xml.js")],
        ["help", node("build-help.js", "--check")],
        ["locales", node("check-locales.js")],
        ["export-fields", node("check-export-fields.js")],
        ["dbver", node("check-dbver.js")],
        ["reload-options", node("check-reload-options.js")],
        ["kit", node("check-kit-files.js")],
        ["shim-strings", node("check-shim-strings.js")],
        ["shell-methods", node("check-shell-methods.js")],
        ["ascii", node("check-ascii.js")],
        ["pkgmeta", node("check-pkgmeta.js")],
    ], true],
    ["lint", [["lint", node("luacheck.js")], ["model", node("check-model.js")]], true],
    ["snippets", [
        ["bodies", node("check-snippets.js")],
        ["state-eval", node("check-state-eval.js")],
    ], true],
    ["specs", [["plain", lua()], ["shipped", lua("--shipped")]], true],
    ["judgment", [["plain", lua("--only", "judgment")], ["shipped", lua("--only", "judgment", "--shipped")]], true, true],
    ["solver", [["plain", lua("--only", "solver")], ["shipped", lua("--only", "solver", "--shipped")]], true, true],
    ["templates", [["templates", node("check-templates.js")]], false],
];
const SWEPT_SPECS = [["plain", lua("--all")], ["shipped", lua("--all", "--shipped")]];
// A release judges templates against Blizzard's source as it is now, not a cache up to a week old: a
// patch inside that week is exactly what this check exists to catch before a tag.
const RELEASE_TEMPLATES = [["templates", node("check-templates.js", "--refresh")]];
const CONCURRENT = new Set(["specs", "judgment", "solver"]);

function refuse(message) {
    console.log(`error: ${message}, nothing was checked. Names and when to use each: the testing skill.`);
    process.exit(2);
}

const args = process.argv.slice(2);
const wanted = new Set();
for (const arg of args) {
    if (arg === "--all") NAMES.filter(([, , inAll]) => inAll).forEach(([name]) => wanted.add(name));
    else if (arg === "--release") NAMES.forEach(([name]) => wanted.add(name));
    else if (NAMES.some(([name]) => name === arg)) wanted.add(arg);
    else refuse(`no check named ${arg}`);
}
if (wanted.size === 0) refuse("no check named");
const release = args.includes("--release");
const sweep = release || args.includes("--all");
if (sweep) NAMES.filter(([, , , swept]) => swept).forEach(([name]) => wanted.delete(name));

// The whole output of every part, passing or not, so a session that reads only the last line still
// has somewhere to read the rest. Named by start time, so two sessions in one worktree keep their own.
const cacheDir = path.join(__dirname, "cache");
fs.mkdirSync(cacheDir, { recursive: true });
const logPath = path.join(cacheDir, `check-${new Date().toISOString().replace(/[:.]/g, "-")}.log`);
const KEEP_LOGS = 20;
for (const old of fs.readdirSync(cacheDir).filter((f) => /^check-.*\.log$/.test(f)).sort().reverse().slice(KEEP_LOGS - 1)) {
    fs.rmSync(path.join(cacheDir, old), { force: true });
}
// A part's output file outlives its run only when that run was killed. Only old ones go: a recent one
// may be another session's run in this same worktree, still writing.
for (const stray of fs.readdirSync(cacheDir).filter((f) => /^check-.*\.log\.\d+\.part$/.test(f))) {
    const full = path.join(cacheDir, stray);
    try {
        if (Date.now() - fs.statSync(full).mtimeMs > 3600 * 1000) fs.rmSync(full, { force: true });
    } catch {
        // Gone already, or held open by a live run: either way not this run's to remove.
    }
}
const log = fs.openSync(logPath, "w");

let partSeq = 0;
/** Starts one part. Both streams go into one file of its own, so their lines keep the order they
 *  were written in; resolves with its exit status and output once it ends. */
function start(cmd, cmdArgs) {
    const partPath = `${logPath}.${partSeq++}.part`;
    const fd = fs.openSync(partPath, "w");
    const started = Date.now();
    return new Promise((resolve) => {
        // Once only: a command that cannot start emits 'error' and then 'close', and closing the file
        // twice would throw, or close one the other concurrent part has since been given.
        let finished = false;
        const finish = (status, error) => {
            if (finished) return;
            finished = true;
            fs.closeSync(fd);
            let output = fs.readFileSync(partPath, "utf8").replace(/\r\n/g, "\n").trimEnd();
            fs.rmSync(partPath, { force: true });
            if (error) output += `${output ? "\n" : ""}could not start ${cmd}: ${error.message}`;
            resolve({ status, output, seconds: ((Date.now() - started) / 1000).toFixed(1) });
        };
        const child = spawn(cmd, cmdArgs, { cwd: root, stdio: ["ignore", fd, fd] });
        child.on("error", (error) => finish(null, error));
        child.on("close", (status) => finish(status));
    });
}

async function main() {
    const counts = { ok: [], FAIL: [], SKIP: [] };
    for (const [name, namedParts] of NAMES.filter(([n]) => wanted.has(n))) {
        const parts = sweep && name === "specs" ? SWEPT_SPECS
            : release && name === "templates" ? RELEASE_TEMPLATES
            : namedParts;
        // Started together for a concurrent name, one by one otherwise; reported in order either way.
        const pending = CONCURRENT.has(name) ? parts.map(([, [cmd, cmdArgs]]) => start(cmd, cmdArgs)) : null;
        for (const [i, [label, [cmd, cmdArgs]]] of parts.entries()) {
            const id = parts.length === 1 ? name : `${name}/${label}`;
            const run = await (pending ? pending[i] : start(cmd, cmdArgs));
            let { output } = run;

            let verdict = run.status === 0 ? "ok" : run.status === 3 ? "SKIP" : "FAIL";
            if (verdict === "SKIP" && release && name === "templates") {
                verdict = "FAIL";
                output += "\n--release does not accept a skipped templates check: re-run the release once"
                    + " Blizzard's source can be reached.";
            }
            counts[verdict].push(id);
            fs.writeSync(log, `===== ${verdict} ${id} (${run.seconds}s): ${[cmd, ...cmdArgs].join(" ")}\n${output}\n\n`);

            const head = `${verdict.padEnd(6)}${id.padEnd(24)}${run.seconds.padStart(5)}s`;
            if (verdict === "FAIL") {
                console.log(head);
                console.log(output.split("\n").map((l) => `  ${l}`).join("\n"));
            } else {
                // The part's last line: for a skip, what could not run (that is exit 3's contract);
                // for a pass, its count ("All 55 snippet bodies ..."). A count that stops rising when
                // something was added is the only sign that a check stopped seeing it.
                console.log(`${head}   ${output.split("\n").filter(Boolean).pop() || "(nothing printed)"}`);
            }
        }
    }
    fs.closeSync(log);

    const list = (ids) => (ids.length ? ` (${ids.join(", ")})` : "");
    console.log(`check: ${counts.ok.length} ok, ${counts.FAIL.length} FAIL${list(counts.FAIL)}, `
        + `${counts.SKIP.length} SKIP${list(counts.SKIP)}. Log: ${path.relative(root, logPath).replace(/\\/g, "/")}`);
    process.exit(counts.FAIL.length > 0 ? 1 : 0);
}

// The runner's own fault is a failure with its cause, never a silent exit: every way out of here is
// one of the `process.exit` calls above.
main().catch((err) => {
    console.log(`check: the runner itself failed: ${err.stack || err}`);
    process.exit(1);
});
