// Runs luacheck, fetching the pinned release binary once if it is not there yet.
//   node tools/luacheck.js              lint every addon folder and `tools`
//   node tools/luacheck.js <args...>    run luacheck with exactly these arguments
//
// The version is pinned so that every machine, CI included, reports the same warnings.
//
// **Syntax is not this file's job.** luacheck's parser accepts 5.2+ syntax whatever `std` says, so a
// 5.1 compile is `check-syntax.js`, which also owns the byte order mark check.

const fs = require("fs");
const path = require("path");
const { spawnSync } = require("child_process");
const { addonNames } = require("./lib/addons");

const VERSION = "1.2.0";
const repoRoot = path.resolve(__dirname, "..");
const binDir = path.join(__dirname, "bin");

function binaryName() {
    if (process.platform === "win32") return "luacheck.exe";
    if (process.platform === "linux") return "luacheck";
    return null; // the release has no macOS binary
}

const name = binaryName();
if (!name) {
    console.error(
        `The luacheck release has no binary for ${process.platform}.\n` +
        `Install it with \`luarocks install luacheck\` (${VERSION}) and run it directly.`
    );
    process.exit(1);
}

const binPath = path.join(binDir, name);

// Downloaded under another name and renamed only once complete: a cut download left at `binPath`
// would be trusted by the `existsSync` above on every run after it.
if (!fs.existsSync(binPath)) {
    const url = `https://github.com/lunarmodules/luacheck/releases/download/v${VERSION}/${name}`;
    const partial = `${binPath}.partial`;
    console.log(`Downloading luacheck ${VERSION}...`);
    fs.mkdirSync(binDir, { recursive: true });

    const dl = spawnSync("curl", ["-fsSL", url, "-o", partial], { stdio: "inherit" });
    if (dl.status !== 0) {
        fs.rmSync(partial, { force: true });
        console.error(`Download failed: ${url}`);
        process.exit(1);
    }
    if (process.platform !== "win32") fs.chmodSync(partial, 0o755);
    fs.renameSync(partial, binPath);
}

// The folders are named rather than linting `.`, so lint covers the same addon folders as every other
// check (`lib/addons.js`) and a new addon is linted without anybody listing it. Linting `.` would
// instead cover whatever `.luacheckrc`'s `exclude_files` failed to exclude, a list kept by hand.
const args = process.argv.length > 2
    ? process.argv.slice(2)
    : ["-q", ...addonNames(repoRoot), "tools"];

const run = spawnSync(binPath, args, { cwd: repoRoot, stdio: "inherit" });
if (run.error) {
    console.error(`luacheck could not be started: ${run.error.message}`);
    process.exit(1);
}
// luacheck's non-zero codes rank how bad it was. Every one is a failure here, and none may reach the
// runner as 3, which is the checks' code for "could not run".
process.exit(run.status === 0 ? 0 : 1);
