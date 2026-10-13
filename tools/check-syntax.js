// Does every Lua file we own compile under Lua 5.1?
//   node tools/check-syntax.js
//
// **luacheck is not this check.** Its parser accepts `goto`, `//` and the bitwise operators whatever
// `std` says, and the game is 5.1, so a file using them passes lint and fails at login with one
// `LUA_WARNING` line. The folders lint skips (`exclude_files`) get no other reader before the game.
// So every file is compiled here by the real 5.1, the same binary the snippet checks use.
//
// **A byte order mark is reported by name before compiling.** The game loads such a file and only
// the reference implementation refuses it, on line 1, with a message nobody would connect to a mark.
// That cost a red CI on the v3.3 tag: two files had carried one since the rename. An editor writing
// one back is a keystroke, so it is a check rather than a fixed file.
//
// What is ours: every addon folder (`lib/addons.js`), plus `tests` and `tools`. `Libs` is other
// people's code.
const fs = require("fs");
const path = require("path");
const { addonNames } = require("./lib/addons");
const { filesUnder } = require("./lib/files");
const { runLuaDriverRecords } = require("./lib/lua51");

const root = path.join(__dirname, "..");

const files = [...addonNames(root), "tests", "tools"]
    .flatMap((dir) => filesUnder(path.join(root, dir), ".lua"))
    .map((full) => path.relative(root, full).replace(/\\/g, "/"));

// Nothing found is not a pass: it would print "all 0 compile" the day the folders moved.
if (files.length === 0) {
    console.log("Found no Lua file to compile. lib/addons.js found no addon folder.");
    process.exit(1);
}

const marked = [];
const plain = [];
for (const file of files) {
    const bytes = fs.readFileSync(path.join(root, file));
    if (bytes.length >= 3 && bytes[0] === 0xef && bytes[1] === 0xbb && bytes[2] === 0xbf) {
        marked.push(file);
    } else {
        plain.push({ file, bytes });
    }
}

// Read here and sent as content, byte for byte: lua5.1 cannot be trusted to open a path
// (`lua51.js` says why). Each error comes back as `b:<line>: <message>`.
const answers = runLuaDriverRecords(path.join(__dirname, "lib", "syntax.lua"), "--chunks",
    plain.map((p) => p.bytes), plain.length);
const errors = plain
    .map(({ file }, i) => (answers[i] ? `${file}${answers[i].replace(/^b/, "")}` : null))
    .filter(Boolean);

for (const file of marked) {
    console.log(`${file}: starts with a byte order mark, which lua5.1 refuses on line 1. Save it without one.`);
}
for (const line of errors) {
    console.log(line);
}
if (marked.length > 0 || errors.length > 0) {
    console.log(`${marked.length + errors.length} of ${files.length} Lua files do not compile under 5.1.`);
    process.exit(1);
}
console.log(`All ${files.length} Lua files compile under 5.1.`);
