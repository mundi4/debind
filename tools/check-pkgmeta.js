// Is every top-level entry of the repo either shipped as an addon or kept out of the package?
//   node tools/check-pkgmeta.js
//
// **The packager ships by default.** `package-as` stages the whole checkout as the addon folder,
// `move-folders` pulls some folders out as addons of their own, and `ignore` drops others. Anything
// in neither goes into every user's zip **inside** the addon folder, where the game never loads it as
// an addon, and nothing turns red: a development addon or a root file nobody listed simply ships.
// The packager has no "ship only these" list to turn that around, so this is where it is caught,
// and the release workflow runs it before the packager does.
//
// The entries are git's (`lib/files.js`): tracked, or not added yet. **Not added yet counts**:
// `.pkgmeta` says to list a new root entry in the same change, and that change is checked before it
// is committed. What `.gitignore` names never ships and is left out, which is why a throwaway goes
// under `.zzz/`.
//
// Forward: every such top-level entry, file or folder, is a `move-folders` source, a top-level
// `ignore` entry, or on SHIPPED below. Names starting with `.` are pruned by the packager itself.
//
// Backward: every `ignore` entry and `move-folders` source names one of those entries or a
// gitignored path, and every name on SHIPPED exists, so no entry outlives what it was written for.
const { spawnSync } = require("child_process");
const fs = require("fs");
const path = require("path");
const { gitFiles } = require("./lib/files");

const root = path.join(__dirname, "..");

// Root files that ship inside the addon folder on purpose, each with why.
const SHIPPED = {
    "README.md": "kept inside the addon folder on purpose (the package-as note at the top of .pkgmeta)",
    "CHANGELOG.md": "the release notes: `manual-changelog` reads it, and it travels with the addon",
    "LICENSE": "the licence travels with the code it covers",
};

const lines = fs.readFileSync(path.join(root, ".pkgmeta"), "utf8").replace(/\r/g, "").split("\n");
const problems = [];

/** The entries of one top-level section, read line by line. A line it cannot read fails the check
 *  rather than being skipped: a skipped line is an entry silently treated as absent. */
function section(name, item) {
    const start = lines.findIndex((l) => l === `${name}:`);
    if (start < 0) {
        problems.push(`.pkgmeta has no \`${name}:\` section`);
        return [];
    }
    const out = [];
    for (let i = start + 1; i < lines.length && !/^\S/.test(lines[i]); i++) {
        const line = lines[i];
        if (/^\s*(#|$)/.test(line)) continue;
        const m = item.exec(line);
        if (m) out.push({ value: m[1].replace(/^"(.*)"$/, "$1"), line: i + 1 });
        else problems.push(`.pkgmeta:${i + 1}: cannot read this line of \`${name}:\` - ${line.trim()}`);
    }
    return out;
}

const packageAs = (lines.find((l) => /^package-as:/.test(l)) || "").replace(/^package-as:\s*/, "").trim();
const ignore = section("ignore", /^\s+-\s+(.+?)\s*$/);
// `Debind/DebindStorage: DebindStorage` - the source is the staged copy, under the package-as folder.
const moved = section("move-folders", /^\s+([^:#]+?):\s*\S.*$/).map((e) => ({
    ...e,
    value: e.value.startsWith(`${packageAs}/`) ? e.value.slice(packageAs.length + 1) : e.value,
}));

const tracked = gitFiles(root);
const topLevel = new Set(tracked.map((f) => f.split("/")[0]).filter((n) => !n.startsWith(".")));
const isTracked = (p) => tracked.some((f) => f === p || f.startsWith(`${p}/`));
const isIgnored = (p) => spawnSync("git", ["check-ignore", "-q", p], { cwd: root }).status === 0;

const accounted = new Set([
    ...moved.map((e) => e.value.split("/")[0]),
    ...ignore.filter((e) => !e.value.includes("/")).map((e) => e.value),
    ...Object.keys(SHIPPED),
]);
for (const name of [...topLevel].sort()) {
    if (!accounted.has(name)) {
        problems.push(`${name} is at the repo root and .pkgmeta neither ignores it nor moves it out, so it ships`
            + ` inside the ${packageAs} folder. Add it to \`ignore:\` (or \`move-folders:\` if it is an addon).`);
    }
}

for (const { value, line } of [...ignore, ...moved]) {
    if (!isTracked(value) && !isIgnored(value)) {
        problems.push(`.pkgmeta:${line}: ${value} names nothing tracked or gitignored`);
    }
}
for (const name of Object.keys(SHIPPED)) {
    if (!isTracked(name)) {
        problems.push(`tools/check-pkgmeta.js: SHIPPED names ${name}, which is not tracked any more`);
    }
}

if (problems.length > 0) {
    for (const p of problems) console.log(p);
    console.log(`${problems.length} problems with what the package takes in.`);
    process.exit(1);
}
console.log(`All ${topLevel.size} top-level entries are shipped as an addon, ignored, or shipped on purpose.`);
