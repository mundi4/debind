// Does anything under `DebindUI/Model/` reach a global beyond Lua 5.1 and the few named below?
//   node tools/check-model.js
//
// `Model/` holds what may not touch a frame: it works out what the window shows, and the specs load
// it as it is. A `CreateFrame` or a widget global there would still pass every spec, since the
// shim answers those too, so this asks the files themselves. It asks for globals in general rather
// than a list of frame ones: no list of the client's widget globals stays complete, and Debind's
// own table is reached through the addon table, not a global.
//
// luacheck with no config, so `.luacheckrc`'s game globals and ignores do not apply, and only the
// global warnings (`11x`).
const { spawnSync } = require("child_process");
const path = require("path");

// Each with why the model may read it.
const ALLOWED = {
    debugstack: "in DEBUG the store adds where a queued command failed and where it was sent from to the error it raises again (`Store.lua`)",
};

const run = spawnSync(process.execPath, [
    path.join(__dirname, "luacheck.js"),
    "-q",
    "DebindUI/Model",
    "--no-config",
    "--std", "lua51",
    "--only", "11",
    "--read-globals", ...Object.keys(ALLOWED),
], { cwd: path.join(__dirname, ".."), stdio: "inherit" });
process.exit(run.status === 0 ? 0 : 1);
