// The snippet golden: every body as it bakes, recorded in `tools/snippet-golden.txt`. Compared by
// `check-snippets.js`, written by `update-goldens.js`; both build it here so they cannot disagree on
// its shape.
//
// **What it guards.** Injection for testing (`PROBE.*`) attaches where a body is baked, and the claim
// that it costs a shipped build nothing is not one to verify by eye: a snippet is a string, and a
// wrong one only shows as one key quietly not working. So the baked bytes are recorded whole. A body
// changed on purpose moves the golden, which is answered by writing it again and reading the diff;
// what this stops is a golden that moved without anybody meaning it to.
const path = require("path");

const goldenPath = path.join(__dirname, "..", "snippet-golden.txt");

/**
 * `entries` in `forEachSnippet` order, each `{ file, call, label, baked }`.
 *
 * A section is keyed by its order within the file, not its line number: one line added above would
 * shift every key and bury a real change in noise. Trailing blank lines are kept: a comment line
 * bakes to an empty one, so trimming would shorten only the bodies that end in a comment and shift
 * everything after them. The `###` heads keep the sections readable anyway.
 */
function buildGolden(entries) {
    const out = [];
    const seen = new Map();
    for (const { file, call, label, baked } of entries) {
        const n = (seen.get(file) || 0) + 1;
        seen.set(file, n);
        out.push(`### ${file} #${n} ${call}${label ? ` (${label})` : ""}`, baked.replace(/\r\n/g, "\n"), "");
    }
    return out.join("\n");
}

/**
 * Line endings are not compared. With `core.autocrlf` on, git checks a file this tool wrote with LF
 * out again as CRLF, and the comparison then differs from the first line although no body changed
 * by a byte. That happened: passing on the file just written, failing after one `git reset`.
 * `.gitattributes` marks the golden `-text` as well, but a copy converted before that stays converted.
 */
function normalize(text) {
    return text.replace(/\r\n/g, "\n");
}

/** The first line where two goldens part, with the section head above it. The whole diff is git's. */
function firstDifference(a, b) {
    const la = a.split("\n");
    const lb = b.split("\n");
    for (let i = 0; i < Math.max(la.length, lb.length); i++) {
        if (la[i] !== lb[i]) {
            let head = "";
            for (let k = i; k >= 0; k--) {
                if (la[k] && la[k].startsWith("### ")) { head = la[k]; break; }
            }
            return { line: i + 1, head, was: la[i], now: lb[i] };
        }
    }
    return null;
}

module.exports = { goldenPath, buildGolden, normalize, firstDifference };
