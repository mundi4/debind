// **The press measures a state through the API exactly where `Constants.MEASURED_BY` says the
// state is a call**, and parses every other one in the record's `expr`. The loop measures each kind
// the way that table says, so a press that measured one another way would read the world one way
// while the loop reads it another, and nothing in a run of the game says so. The loop's bodies are
// generated, and `judgment_spec.lua` sweeps the keys they bind.
//
// So this checks the baked `EVAL_SNIPPET` holds the `STATE_EVAL_EXPRESSIONS` form of every state
// called and of no other.
const fs = require("fs");
const path = require("path");
const { collectSnippetLocals } = require("./lib/snippets");
const { bakeShipped, constantStringTable } = require("./lib/bake");

const srcDir = path.join(__dirname, "..", "Debind");

// Named rather than searched for. A rename fails here by name, which is the loud half of the
// trade; a search would quietly find nothing and report green.
const FILE = "SecureBindings.lua";
const LOCAL = "EVAL_SNIPPET";
const TABLE = "STATE_EVAL_EXPRESSIONS";
const METHODS = "MEASURED_BY";

function fail(message, hint) {
    console.log(message);
    if (hint) console.log(hint);
    process.exit(1);
}

const src = fs.readFileSync(path.join(srcDir, FILE), "utf8");
const entry = collectSnippetLocals(src).get(LOCAL);

if (!entry) {
    fail(`Found no \`local ${LOCAL} = [[...]]\` in ${FILE}.`,
        "If it was renamed, rename LOCAL in this file too. `tools/lib/snippets.js` uses the name to find\n"
        + "the body as well, so the snippet check is missing it too.");
}

const expressions = constantStringTable(TABLE);
const states = Object.keys(expressions).sort();

// An empty table would let everything below pass without measuring anything.
if (states.length === 0) {
    fail(`Constants.${TABLE} is empty, and this check would pass having looked at nothing.`);
}

const methods = constantStringTable(METHODS);
const unknown = states.filter((state) => !methods[state]);
if (unknown.length > 0) {
    fail(`States with no line in Constants.${METHODS}: ${unknown.join(", ")}`);
}

const baked = bakeShipped(entry.body);
const wrong = states.filter((state) => baked.includes(expressions[state]) !== (methods[state] === "call"));

if (wrong.length === 0) {
    const calls = states.filter((state) => methods[state] === "call");
    console.log(`${LOCAL} measures ${calls.length} of ${states.length} states through the API (${calls.join(", ")}) and no others.`);
    process.exit(0);
}

console.log(`${LOCAL} measures differently from Constants.${METHODS}:`);
for (const state of wrong) {
    console.log(`  ${state} (${methods[state]}): ${expressions[state]}`);
}
console.log("");
console.log("The press and the loop measure a kind the same way. Measured another way, the key the loop binds parts from the press's answer.");
process.exit(1);
