// Is an option that needs a reload also being applied without one?
//   node tools/check-reload-options.js
//
// A row of `OPTIONS` in `Options.lua` with `after = RELOAD` is read once at login. Its box carries
// `REQUIRES_RELOAD`, and that is a promise: nothing about the answer changes until the client comes
// back. `ApplyOptions` in `UpdateBindings.lua` is the one place an answer is carried across to a live
// frame, so one of those options named in there says the two halves disagree.
//
// Why this exists: `blizzframes` was read both ways for a release and **went different ways depending
// on which way the box moved**. Ticking one (leave the frame alone) could not take back a frame
// already wired, so it really did need the reload; unticking it reached `UpdateBlizzardFrames` and
// registered on the spot. One tooltip promised the same thing for both, and nothing anywhere raised
// -- the reader who unticked simply saw it work, and the reader who ticked saw nothing happen.
//
// The check is one direction only. An option that asks for no reload and is applied at once is the
// ordinary case and most of the file; what cannot stand is being in both places.

const fs = require("fs");
const path = require("path");

const repoRoot = path.resolve(__dirname, "..");
// Carriage returns come off on the way in. `core.autocrlf` writes them on checkout, and the body
// match below anchors on line ends -- so with them left in, the check quietly found no body at all
// and failed on a working tree that was fine.
const read = (f) => fs.readFileSync(path.join(repoRoot, f), "utf8").replace(/\r/g, "");

function fail(message) {
    process.stderr.write(`  ${message}\n`);
    process.exit(1);
}

const table = read("Debind/Options.lua").match(/\nlocal OPTIONS = \{\n([\s\S]*?)\n\};\n/);
if (!table) {
    fail("Could not read OPTIONS out of Options.lua.");
}
const rows = table[1].split("\n").filter((line) => line.trim() !== "");
const reloads = [];
for (const row of rows) {
    const name = row.match(/^\s*\{ name = "([^"]+)", path = \{ "([^"]+)"/);
    if (!name || !/\},$/.test(row)) {
        fail(`A row of OPTIONS is not on one line, or opens with something else than its name and path: ${row.trim()}`);
    }
    if (/\bafter = RELOAD\b/.test(row)) {
        // The name a reader of the option uses, and the field it is stored under.
        reloads.push([name[1], name[2]]);
    }
}
if (reloads.length === 0) {
    fail("No row of OPTIONS asks for a reload.");
}

// The function body, from its header to the next top-level `end`. Column zero is what closes it:
// everything inside is indented, so the first `end` at the left margin is the last line of it.
const bodyMatch = read("Debind/UpdateBindings.lua")
    .match(/function DebindPrivate\.ApplyOptions\([^)]*\)\n([\s\S]*?)\nend\n/);
if (!bodyMatch) {
    fail("Could not read the body of ApplyOptions out of UpdateBindings.lua.");
}
// Comments do not apply anything, and one of them is allowed to explain why a name is not here.
const body = bodyMatch[1].replace(/^[ \t]*--.*$/gm, "");

for (const names of reloads) {
    const found = names.find((name) => body.includes(`"${name}"`));
    if (found) {
        fail(`\`${names[0]}\` asks for a reload in OPTIONS and ApplyOptions names "${found}":` +
            " it promises a reload and applies the change on the spot as well.");
    }
}

process.stdout.write(
    `None of the ${reloads.length} options that need a reload (${reloads.map(([name]) => name).join(", ")}) is in ApplyOptions.\n`
);
