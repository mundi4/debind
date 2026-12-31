// Does every file of the in-game kit load, and does every name it takes off `Kit` exist?
//   node tools/check-kit-files.js
//
// The kit is `!!DebindBench/Kit/`: `Harness.lua`, `Runner.lua` and the cases under `Cases/`. They
// share the bench's private table: the harness puts its helpers on `Bench.Kit` and every other file
// takes them off it with `local X = Kit.X`. Two mistakes there raise nothing outside the game, since
// nothing headless runs a case:
//
//   * a file under `Cases/` missing from `!!DebindBench.toc` is never loaded, and its cases drop out
//     of the kit's window without a word;
//   * a name read off `Kit` that no file put there is a nil local, and the one case that calls it
//     dies at the press.
//
// So both are asked here. A name has to be put on `Kit` by the file reading it or by one the TOC
// loads before it, because most of the reads happen while the file loads.
//
// A third is a rule rather than a mistake that raises: a case reads what a key answers through
// `Kit.KeyAnswer`, which holds it to the keys the case declared, never through `GetBindingAction` or
// `GetBindingByKey` itself, and no kit file but the harness names them.
// A key nothing checked answers with whatever the tester or another addon put there, and the case's
// verdict then depends on whose client it runs on (`Harness.lua`, `TEST_KEYS`).
//
// So is a fourth: only `Cases/Client.lua` marks a case `oncePerBuild`. A pass of one is kept until the
// game's build changes, so on a case with our code in its path it would go on reading as passed after a
// change of ours broke it. No check can tell what a case's path holds; one file for them all makes the
// question come up where a case is written.

const fs = require("fs");
const path = require("path");

const benchRoot = path.resolve(__dirname, "..", "!!DebindBench");
const casesDir = path.join(benchRoot, "Kit", "Cases");

const tocLines = fs.readFileSync(path.join(benchRoot, "!!DebindBench.toc"), "utf8").split(/\r?\n/);
const kitFiles = tocLines
    .map((line) => line.trim().replace(/\\/g, "/"))
    .filter((line) => line !== "" && !line.startsWith("#") && line.startsWith("Kit/"));

const problems = [];

for (const file of fs.readdirSync(casesDir)) {
    if (file.endsWith(".lua") && !kitFiles.includes(`Kit/Cases/${file}`)) {
        problems.push(`Kit/Cases/${file} is not in !!DebindBench.toc, so its cases never reach the kit.`);
    }
}

// Comments and long strings carry `Kit.` in prose and in snippet bodies; neither is a read. Their
// line breaks stay, so a line number below is the file's own.
const keepLines = (s) => s.replace(/[^\n]/g, "");
const stripComments = (text) => text
    .replace(/--\[(=*)\[[\s\S]*?\]\1\]/g, keepLines)
    .replace(/\[(=*)\[[\s\S]*?\]\1\]/g, (s) => "\"\"" + keepLines(s))
    .replace(/--[^\n]*/g, "");

const defined = new Set();
for (const file of kitFiles) {
    const full = path.join(benchRoot, file);
    if (!fs.existsSync(full)) {
        problems.push(`!!DebindBench.toc lists ${file}, and there is no such file.`);
        continue;
    }
    const code = stripComments(fs.readFileSync(full, "utf8"));

    // **The name, not only a call**: a local alias or `_G["GetBindingAction"]` reads the same. Every kit
    // file but the harness, whose `KeysFree`, `CastChordsFree` and `KeyAnswer` are the reads.
    if (file !== "Kit/Harness.lua") {
        for (const m of code.matchAll(/\b(GetBindingAction|GetBindingByKey)\b/g)) {
            const line = code.slice(0, m.index).split("\n").length;
            problems.push(`${file}:${line}: names ${m[1]}; a case reads a key through Kit.KeyAnswer, which holds it to the keys it declared.`);
        }
    }

    if (file !== "Kit/Cases/Client.lua" && file.startsWith("Kit/Cases/")) {
        for (const m of code.matchAll(/\boncePerBuild\b/g)) {
            const line = code.slice(0, m.index).split("\n").length;
            problems.push(`${file}:${line}: marks a case oncePerBuild; only Kit/Cases/Client.lua does, for the cases with none of our code in their path.`);
        }
    }

    const here = new Set();
    for (const m of code.matchAll(/^[ \t]*(?:function[ \t]+Kit\.(\w+)|Kit\.(\w+)[ \t]*=[^=])/gm)) {
        here.add(m[1] || m[2]);
    }
    for (const m of code.matchAll(/\bKit\.(\w+)/g)) {
        const name = m[1];
        if (!defined.has(name) && !here.has(name)) {
            const line = code.slice(0, m.index).split("\n").length;
            problems.push(`${file}:${line}: reads Kit.${name}, which neither this file nor one the TOC loads before it puts there.`);
        }
    }
    for (const name of here) {
        defined.add(name);
    }
}

if (problems.length > 0) {
    for (const p of problems) {
        process.stderr.write(p + "\n");
    }
    process.exit(1);
}
console.log(`All ${kitFiles.length} kit files are in the TOC, every name read off Kit was put there first, no case reads a key past Kit.KeyAnswer, and only Client.lua keeps a pass for the build.`);
