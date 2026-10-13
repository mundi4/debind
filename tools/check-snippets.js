// Every secure snippet body: does it compile, and did its baked bytes move?
//   node tools/check-snippets.js
//
// A snippet is Lua source, but **in the file it is a string**. luacheck does not look inside strings,
// and a body the restricted environment cannot compile fails quietly: the snippet never attaches,
// and the symptom is "that one key stopped working". It is the kind of fault only the game would
// show, so it is caught here.
//
// Two verdicts, kept apart because they mean different things:
//   wrong     a body does not compile under 5.1, uses syntax 5.1 lacks, holds a word the restricted
//             environment refuses, has a comment at the end of a line, or cannot be baked. Always a
//             bug.
//   changed   the baked bytes differ from `tools/snippet-golden.txt` (`lib/snippet-golden.js` says
//             what that guards). Not always a bug: a body changed on purpose moves it, and
//             `npm run goldens` writes it again for the diff to be read.
//
// Taking bodies out of the source is `lib/snippets.js`'s, baking is `lib/bake.js`'s. Every body is
// baked in one `lua5.1` process and compiled in one more.
const fs = require("fs");
const path = require("path");
const { blankNonCode, forEachSnippet } = require("./lib/snippets");
const { bakeLiveAll } = require("./lib/bake");
const { runLuaDriverRecords } = require("./lib/lua51");
const { goldenPath, buildGolden, normalize, firstDifference } = require("./lib/snippet-golden");

const root = path.join(__dirname, "..");
const srcDir = path.join(root, "Debind");

/** A stand-in per format specifier. Only the spot matters, so it is filled with something the syntax
 *  allows there. */
const FORMAT_FILL = { d: "0", i: "0", o: "0", x: "0", X: "0", q: '"S"', s: "_S" };

/**
 * Fills the spots substituted before the body runs:
 *   CONSTANTS.X  `BakeSnippet` puts the value in
 *   %d %q %s ..  bodies assembled through `format()`
 *
 * Only a specifier with its conversion character attached is touched, so the modulo the snippets use
 * (`t.groups % (a + b)`) is left alone.
 */
function fillPlaceholders(body) {
    return body
        .replace(/CONSTANTS\.[\w]+/g, '"C"')
        .replace(/%(?:\d+\$)?([dioxXqs])/g, (_, conv) => FORMAT_FILL[conv]);
}

// **The parser is the game's 5.1, so it already refuses every one of these.** What it says is
// `unexpected symbol near '&'`, which names the character and stops there. These lines are for the
// message: which version the syntax arrived in, and -- for the bit operators, the ones a hand
// reaches for -- that the restricted environment has no `bit` library, which is why the code
// around them fakes bits with modulo.
const LUA51_FORBIDDEN = [
    [/(^|[^\w.:])goto[\s(]/, "goto (5.2+)"],
    [/::\s*[A-Za-z_]\w*\s*::/, "a :: label :: (5.2+)"],
    [/\/\//, "integer division // (5.3+)"],
    [/<<|>>/, "bit shift << >> (5.3+)"],
    [/&/, "bitwise and & (5.3+). The restricted environment has no bit library - use modulo"],
    [/\|/, "bitwise or | (5.3+). As above"],
    [/~[^=]/, "bitwise not/xor ~ (5.3+). ~= exists in 5.1 too"],
];

// **What the restricted environment checks against the raw body.** `BuildRestrictedClosure`
// (`Blizzard_RestrictedAddOnEnvironment/RestrictedExecution.lua:58`) runs a plain `body:match`
// substring test -- the one Blizzard's own comment calls "overzealous but it keeps it simple".
// **A hit inside a comment, or inside a longer word, counts.**
//
// So the checks below read the **raw** body, not the one `blankNonCode` has been through.
// Stripping comments first would pass things the game rejects.
//
// A hit means that whole snippet never attaches, and if it is the bootstrap then globals like
// `ccframes` and `DirtyFlags` are never created -- which surfaces **much later, at an unrelated
// line**, as "attempt to index a nil value".
//
// This actually happened (2026-08-12). Wrapping the unit condition checks in a function tripped
// it, and after the function was gone **one word left in a comment** kept tripping it.
const RESTRICTED_FORBIDDEN = [
    [/function/, "`function` is refused even in a comment: the restricted environment matches the raw "
        + "body as a substring. Write it out at each call site, and keep the word out of comments too"],
    [/[{}]/, "braces are refused even in a comment. Make a table with `newtable()`"],
];

// `source` is whatever the stage handed over, and the raw stage is the one that makes
// RESTRICTED_FORBIDDEN mean what it says -- see the STAGES note below. Running it over the baked
// text as well costs nothing and covers the other direction: a substitution that *introduces* a
// forbidden token.
function lua51Violation(source) {
    const code = blankNonCode(source);
    for (const [re, why] of LUA51_FORBIDDEN) {
        if (re.test(code)) return why;
    }
    // Not through `blankNonCode`, deliberately. See the note above.
    for (const [re, why] of RESTRICTED_FORBIDDEN) {
        if (re.test(source)) return why;
    }
    return null;
}

// **A comment at the end of a line is refused in every body, and nothing else looks for it.**
//
// `StripSnippetComments` empties only lines that are whole comments, so `local a = 1 -- note`
// survives, and when the next piece is joined onto that line it lands inside the comment and
// vanishes. It still parses, so the checks above say nothing.
//
// **The golden cannot see it either.** It bakes every body, but the game bakes only some of them, so
// in one it does not, the golden shows the line stripped while the game gets the comment.
//
// Read on the raw body: once baked there is no comment left to see, and the rule is the same baked
// or not.
function trailingComment(body) {
    const starts = [];
    const masked = blankNonCode(body, starts);
    for (const at of starts) {
        const lineStart = masked.lastIndexOf("\n", at - 1) + 1;
        if (masked.slice(lineStart, at).trim() !== "") {
            return body.slice(0, at).split("\n").length;
        }
    }
    return null;
}

const snippets = [];
forEachSnippet(srcDir, (snippet) => snippets.push(snippet));
const bakes = bakeLiveAll(snippets.map((s) => s.body));

// **Both the raw body and the baked one are compiled.** Neither alone is enough.
//
// The baked one is what the game attaches. A probe whose value is `false` in the shipped branch
// loses its whole call (`SNIPPET_PROBES_LIVE` in `Snippets.lua`), so `local x = PROBE.Winner(i)`
// parses fine raw and bakes to `local x = `. Reading only the raw body misses that.
//
// Switching to the baked one alone, though, would loosen RESTRICTED_FORBIDDEN. The restricted
// environment matches the raw body as a substring, so one `function` inside a comment is enough,
// and stripping comments is the bake's first step: the baked body no longer holds the word.
const STAGES = [
    ["raw", (snippet) => ({ source: snippet.body })],
    ["baked", (snippet, bake) => (bake.error !== undefined ? { error: bake.error } : { source: bake.baked })],
];

// Indexed by snippet, so the report keeps source order although compiling happens in one batch after.
const wrong = [];
const sources = [];
const pending = [];
snippets.forEach((snippet, i) => {
    const where = `${snippet.file}:${snippet.line} ${snippet.call}${snippet.label ? ` (${snippet.label})` : ""}`;
    const trailing = trailingComment(snippet.body);
    if (trailing !== null) {
        wrong[i] = `${where}\n    line ${trailing} has a comment at its end. Refused in a snippet body: a piece`
            + ` joined onto that line lands inside the comment and vanishes. Put the comment on a line of its own`;
        return;
    }
    const stages = [];
    for (const [stage, prepare] of STAGES) {
        const prepared = prepare(snippet, bakes[i]);
        if (prepared.error !== undefined) {
            // The bake's asserts (`StripSnippetComments`, `substitute`) land here. In the game one
            // stops the addon from loading.
            stages.push({ stage, error: `could not be baked: ${prepared.error}` });
            break;
        }
        const source = fillPlaceholders(prepared.source);
        stages.push({ stage, source, compiled: sources.length });
        sources.push(source);
    }
    pending.push({ i, where, stages });
});

const compileErrors = runLuaDriverRecords(path.join(__dirname, "lib", "syntax.lua"), "--chunks", sources, sources.length);
for (const { i, where, stages } of pending) {
    for (const { stage, error, source, compiled } of stages) {
        // In stage order, first fault only: a body that does not compile raw says nothing useful baked.
        const violation = source !== undefined && lua51Violation(source);
        const why = error
            || (compileErrors[compiled] && `does not compile: line ${compileErrors[compiled].replace(/^b:/, "")}`)
            || (violation && `refused: ${violation}`);
        if (why) {
            wrong[i] = `${where}\n    [${stage}] ${why}`;
            break;
        }
    }
}
const wrongCount = wrong.filter(Boolean).length;

// **No golden is a failure, not a fresh start.** Writing one and passing would turn the check green
// the moment the file dropped out of a commit, went in a `git clean` or moved, and every run after
// would compare against bytes already wrong.
let changed = null;
if (bakes.some((b) => b.error !== undefined)) {
    changed = "not compared: a body that cannot be baked has no golden section (see above)";
} else if (!fs.existsSync(goldenPath)) {
    changed = `there is no golden at ${path.relative(root, goldenPath)}. Run \`npm run goldens\` and commit it`;
} else {
    const built = normalize(buildGolden(snippets.map((s, i) => ({ ...s, baked: bakes[i].baked }))));
    const golden = normalize(fs.readFileSync(goldenPath, "utf8"));
    if (built !== golden) {
        const d = firstDifference(golden, built);
        changed = "the baked bodies differ from the golden";
        if (d) {
            changed += `\n    ${d.head || "(no section head)"}, line ${d.line} of the golden`
                + `\n      golden: ${JSON.stringify(d.was)}\n      now:    ${JSON.stringify(d.now)}`;
        }
        changed += "\n    A body changed on purpose: run `npm run goldens` and read the diff."
            + "\n    In a commit that only adds a PROBE, this moving **is the bug**: the live branch is changing bodies.";
    }
}

for (const line of wrong.filter(Boolean)) console.log(`wrong: ${line}`);
if (changed) console.log(`changed: ${changed}`);
if (wrongCount > 0 || changed) {
    console.log(`${wrongCount} of ${snippets.length} snippet bodies wrong${changed ? "; the golden moved or could not be compared" : ""}.`);
    process.exit(1);
}
console.log(`All ${snippets.length} snippet bodies compile under 5.1 and bake to the golden.`);
