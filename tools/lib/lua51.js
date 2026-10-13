// Runs one of the tools' Lua drivers under the lua5.1 binary.
//
// The tools that look at snippet bodies have to answer as the game does, and the game is 5.1: a
// parser that accepts 5.2 syntax passes a body that never compiles in the restricted environment,
// and a `tostring` that renders `2 ^ 2` as "4.0" bakes bytes no user receives. So they call into
// real 5.1 rather than an interpreter written in JavaScript.
//
// **Every path lua5.1 sees is relative to this folder, which it runs in.** On Windows Lua 5.1 opens
// a file name in the ANSI code page, and its arguments reach it converted to that page, so an absolute
// path through a folder whose name the page cannot spell (a user folder, a checkout) names nothing.
// That is also why the request and response files sit under `tools/cache` rather than the system
// temp folder, which is under the user's folder. What a driver reads goes in the request, as content,
// never as a path to open.
const fs = require("fs");
const path = require("path");
const { spawnSync } = require("child_process");

const cacheDir = path.join(__dirname, "..", "cache");
const relative = (p) => {
    const rel = path.relative(__dirname, p).replace(/\\/g, "/");
    return rel.includes("/") ? rel : `./${rel}`;
};

let seq = 0;

/**
 * Runs `driver` with one string and gives back the string it wrote.
 *
 * Both go through files rather than stdio: a pipe on Windows translates newlines, and what these
 * drivers carry is snippet bodies that a golden locks byte for byte.
 */
function runLuaDriver(driver, mode, input) {
    return runLuaDriverBytes(driver, mode, input).toString("utf8");
}

/**
 * Runs `driver` with a list (strings, or Buffers passed through byte for byte) and gives back the
 * list it wrote, in `records.lua`'s format. `expected` is how many records the answer must hold: an
 * answer cut short would otherwise read as "no error" for every request it left out.
 *
 * One process for a whole batch: a `lua5.1` start per snippet body was nearly all the snippet checks
 * cost. Measured 2026-10-13 on 55 bodies: 3.8 s with one start per body and stage, 0.27 s batched.
 */
function runLuaDriverRecords(driver, mode, list, expected) {
    const request = Buffer.concat(list.map((s) => {
        const bytes = Buffer.isBuffer(s) ? s : Buffer.from(s, "utf8");
        return Buffer.concat([Buffer.from(`${bytes.length}\n`), bytes]);
    }));
    const response = runLuaDriverBytes(driver, mode, request);
    const out = [];
    let i = 0;
    while (i < response.length) {
        // A response not in this format is the driver's bug, and it fails here, naming the driver:
        // read on without a newline or a length, the walk never ends.
        const nl = response.indexOf(10, i);
        const n = nl < 0 ? NaN : Number(response.toString("utf8", i, nl));
        if (!Number.isInteger(n) || n < 0 || nl + 1 + n > response.length) {
            throw new Error(`${path.basename(driver)} ${mode} wrote a response that is not a record list`
                + ` (at byte ${i}: ${JSON.stringify(response.toString("utf8", i, i + 40))})`);
        }
        out.push(response.toString("utf8", nl + 1, nl + 1 + n));
        i = nl + 1 + n;
    }
    if (out.length !== expected) {
        throw new Error(`${path.basename(driver)} ${mode} answered ${out.length} records for ${expected} expected`);
    }
    return out;
}

function runLuaDriverBytes(driver, mode, input) {
    fs.mkdirSync(cacheDir, { recursive: true });
    const dir = fs.mkdtempSync(path.join(cacheDir, "lua-"));
    const requestPath = path.join(dir, `in-${seq++}`);
    const responsePath = path.join(dir, `out-${seq++}`);
    try {
        fs.writeFileSync(requestPath, input);
        const run = spawnSync("lua5.1", [relative(driver), mode, relative(requestPath), relative(responsePath)], {
            encoding: "utf8",
            cwd: __dirname,
        });
        if (run.error && run.error.code === "ENOENT") {
            throw new Error(
                "lua5.1 is not on PATH. This check has to run under the same 5.1 as the game;\n"
                + "dev-setup.md says how to install it."
            );
        }
        if (run.error) throw run.error;
        if (run.status !== 0) {
            throw new Error(`${path.basename(driver)} ${mode} failed:\n${(run.stderr || "").trim()}`);
        }
        return fs.readFileSync(responsePath);
    } finally {
        fs.rmSync(dir, { recursive: true, force: true });
    }
}

module.exports = { runLuaDriver, runLuaDriverRecords };
