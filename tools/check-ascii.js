// Is every file under the covered paths ASCII?
//   node tools/check-ascii.js
//
// **Every file but `.md` is ASCII only**: comments, strings and printed messages alike (owner,
// 2026-10-13). Printed messages have a reason of their own: a session reads a check's output through
// an English `grep`, and a failure line in another script never reaches it.
//
// **COVERED holds the paths already cleaned, and grows as more are.** Most of the repo still carries
// Korean comments, so the rule covers what has been brought into line; once that is everything, the
// list becomes the whole tree. A path added here has to be clean on the day it is added.
//
// Files come from git (`lib/files.js`), tracked or not yet added, so a new script is held to it before
// its first commit and anything `.gitignore` names (a throwaway under `.zzz/`, `tools/cache`) is not.
const fs = require("fs");
const path = require("path");
const { gitFiles } = require("./lib/files");

const root = path.join(__dirname, "..");

// A path ending in `/` covers everything under it.
const COVERED = [
    "tools/",
    "tests/run.lua",
    ".luacheckrc",
    ".pkgmeta",
    "package.json",
    ".claude/settings.json",
    ".github/workflows/",
    "DebindUI/",
];

// **Not held to the rule wherever they sit, whatever COVERED grows to.**
const EXEMPT_FILES = [
    // A locale's own strings: everything but enUS is a translation (`Locales/Camelot/` and the
    // generated help pages under `Locales/Help/` included).
    [/^Debind\/Locales\/(?:[^/]+\/)*(?!enUS\.lua$)[a-z]{2}[A-Z]{2}\.lua$/, "a translation"],
    // Other people's code.
    [/(^|\/)Libs\//, "a bundled library"],
    // Recordings `npm run goldens` writes, byte for byte, of what other files hold: their bytes are
    // those files' business, and a recording nobody edits cannot be made to pass by editing it.
    [/^tools\/snippet-golden\.txt$|^tests\/emit(-off)?(-shipped)?-golden\.txt$/, "a golden"],
];
// The client reads a TOC field per locale (`## Notes-koKR:`), so those lines are translations too.
const EXEMPT_LINE = /^##\s*(?:Title|Notes)-[a-z]{2}[A-Z]{2}\s*:/;

const covers = (c, f) => (c.endsWith("/") ? f.startsWith(c) : f === c);
const all = gitFiles(root);
const files = all
    .filter((f) => !f.endsWith(".md"))
    .filter((f) => COVERED.some((c) => covers(c, f)))
    .filter((f) => !EXEMPT_FILES.some(([re]) => re.test(f)));

const problems = [];
// An entry naming nothing would cover nothing without a word: a rename or a typo, and the rule quietly
// stops applying there.
for (const c of COVERED.filter((c) => !all.some((f) => covers(c, f)))) {
    problems.push(`tools/check-ascii.js: COVERED names ${c}, and no file is there`);
}
let read = 0;
for (const file of files) {
    const bytes = fs.readFileSync(path.join(root, file));
    if (bytes.includes(0)) continue; // binary
    read += 1;
    const lines = bytes.toString("utf8").split("\n");
    lines.forEach((line, i) => {
        if (EXEMPT_LINE.test(line)) return;
        const at = line.search(/[^\x00-\x7F]/);
        if (at >= 0) {
            const ch = line.codePointAt(at);
            problems.push(`${file}:${i + 1}: U+${ch.toString(16).toUpperCase().padStart(4, "0")} at column ${at + 1}`);
        }
    });
}

if (problems.length > 0) {
    for (const p of problems) console.log(p);
    console.log(`${problems.length} problems: lines outside ASCII in files that have to be ASCII only, or COVERED entries naming nothing.`);
    process.exit(1);
}
console.log(`All ${read} files under the covered paths are ASCII.`);
