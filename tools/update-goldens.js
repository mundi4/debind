// Writes all three goldens again, then shows which of them moved.
//   npm run goldens
//
//   tools/snippet-golden.txt          every snippet body as it bakes (`lib/snippet-golden.js`)
//   tests/emit-golden.txt             what one rebuild emits (`tests/emit_spec.lua`)
//   tests/emit-shipped-golden.txt     the same, in the shape a user gets (`--shipped`)
//
// **This is a writer, not a check, and checking never writes.** A golden is answered by writing it
// again and reading the diff. Writing all three at once must not hide one that moved without anybody
// meaning it to, so this ends with each file's `git diff --stat` against HEAD.
const { spawnSync } = require("child_process");
const fs = require("fs");
const path = require("path");
const { forEachSnippet } = require("./lib/snippets");
const { bakeLiveAll } = require("./lib/bake");
const { goldenPath, buildGolden } = require("./lib/snippet-golden");

const root = path.join(__dirname, "..");

const snippets = [];
forEachSnippet(path.join(root, "Debind"), (snippet) => snippets.push(snippet));
const bakes = bakeLiveAll(snippets.map((s) => s.body));
const unbaked = snippets.filter((_, i) => bakes[i].error !== undefined);
if (unbaked.length > 0) {
    for (const s of unbaked) {
        console.log(`${s.file}:${s.line} ${s.call}: ${bakes[snippets.indexOf(s)].error}`);
    }
    console.log(`${unbaked.length} snippet bodies could not be baked, so no golden was written. node tools/check-snippets.js says more.`);
    process.exit(1);
}
fs.writeFileSync(goldenPath, buildGolden(snippets.map((s, i) => ({ ...s, baked: bakes[i].baked }))), "utf8");
console.log(`Wrote ${path.relative(root, goldenPath)} (${snippets.length} bodies).`);

// `emit` is the one spec that writes a golden, so it is the only one run; every other spec is a
// check's business, not the writer's.
let failed = false;
for (const args of [["--only", "emit", "--update-golden"], ["--only", "emit", "--shipped", "--update-golden"]]) {
    const run = spawnSync("lua5.1", ["tests/run.lua", ...args], { cwd: root, encoding: "utf8" });
    const out = `${run.stdout || ""}${run.stderr || ""}`.trim();
    if (run.status !== 0) {
        // Printed whole: a golden written by a run that failed is not one to commit unread.
        failed = true;
        console.log(`lua5.1 tests/run.lua ${args.join(" ")} failed:\n${out}`);
    } else {
        console.log(`Wrote the emission golden (lua5.1 tests/run.lua ${args.join(" ")}).`);
    }
}

// Against HEAD, not the index: a golden written and staged on an earlier run would otherwise read as
// unmoved on this one, though it still differs from what is committed.
const files = ["tools/snippet-golden.txt", "tests/emit-golden.txt", "tests/emit-shipped-golden.txt"];
const diff = spawnSync("git", ["diff", "--stat", "HEAD", "--", ...files], { cwd: root, encoding: "utf8" });
// A diff that could not be taken says nothing moved; that is not the same as nothing having moved.
if (diff.error || diff.status !== 0) {
    console.log(`The goldens were written, and git could not say whether they moved: ${diff.error ? diff.error.message : diff.stderr.trim()}`);
    process.exit(1);
}
console.log(diff.stdout.trim()
    ? `Moved against HEAD - read each diff (git diff HEAD -- <file>) before committing:\n${diff.stdout.trimEnd()}`
    : "None of the three goldens moved.");
process.exit(failed ? 1 : 0);
