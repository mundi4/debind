// Does any core file read a stored option past the option table?
//   node tools/check-options.js
//
// `OPTIONS` in `Debind/Options.lua` is the one list of the options: `GetOption` answers from it, and
// the reset, the account backup, the check of a received one and the login snapshot walk it. An option
// read straight off `DebindPrivate.Options` works in the game all the same, and is then missing from
// every one of those with nothing said. So outside the files below the stored table is only handed on
// whole, never looked into.

const fs = require("fs");
const path = require("path");
const { filesUnder } = require("./lib/files");

const repoRoot = path.resolve(__dirname, "..");
const ADDONS = ["Debind", "DebindStorage", "DebindUI"];

// Each with why it looks into the table itself.
const ALLOWED = {
    "Debind/Options.lua": "holds the table",
    "Debind/Legacy.lua": "takes over the options of the addon under its old name, as stored data",
    "Debind/Migration.lua": "moves options stored in an older shape, whose fields no row names any more",
};

// What the other files may do with it: bind it, ask whether there is a profile yet, and hand it on.
const WHOLE = [
    /\bDebindPrivate\.Options\s*=(?!=)/g,
    /\bif \(DebindPrivate\.Options\) then/g,
    /\bCopyKnownOptions\(DebindPrivate\.Options\)/g,
];

const REFUSED = [
    [/\bDebindPrivate\.Options\b/, "reads `DebindPrivate.Options`"],
    [/\.options\s*[.[]/, "reads a field of a stored `options`"],
    [/\blocal\s+\w+\s*=\s*[\w.]*\.options\b/, "takes a stored `options` under a name of its own"],
    [/\boptionsAtLogin\b/, "reads `optionsAtLogin`"],
];

const problems = [];
const seen = new Set();
let count = 0;

for (const addon of ADDONS) {
    for (const file of filesUnder(path.join(repoRoot, addon), ".lua")) {
        const name = path.relative(repoRoot, file).split(path.sep).join("/");
        if (ALLOWED[name]) {
            seen.add(name);
            continue;
        }
        count++;
        // Comments go, line breaks stay, so a line number still points at the line.
        const source = fs.readFileSync(file, "utf8")
            .replace(/--\[(=*)\[[\s\S]*?\]\1\]/g, (body) => body.replace(/[^\n]/g, ""))
            .replace(/--.*$/gm, "");
        source.split("\n").forEach((line, index) => {
            const left = WHOLE.reduce((text, pattern) => text.replace(pattern, ""), line);
            for (const [pattern, what] of REFUSED) {
                if (pattern.test(left)) {
                    problems.push(`${name}:${index + 1} ${what}. Ask \`GetOption\` or \`OptionAtLogin\`,` +
                        " and give an option of its own a row in `OPTIONS`.");
                    break;
                }
            }
        });
    }
}

for (const name of Object.keys(ALLOWED)) {
    if (!seen.has(name)) {
        problems.push(`${name} is let through here and is not there any more.`);
    }
}

if (problems.length > 0) {
    for (const problem of problems) {
        process.stderr.write(`  ${problem}\n`);
    }
    process.exit(1);
}

process.stdout.write(`${count} files read no stored option past the option table.\n`);
