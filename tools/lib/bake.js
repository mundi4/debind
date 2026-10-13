// Bakes a snippet body into the form the game receives.
//
// Three tools need this. `check-snippets.js` parses the bytes a shipped build gets and holds them to
// the golden; `update-goldens.js` writes that golden; `check-state-eval.js` reads a baked body back
// to see that the press path measures each state the way the poll path does. They have to bake
// identically or one of them is guarding a body that never exists.
//
// Every stage comes out of `Snippets.lua` itself, run by `bake.lua`. Rewriting the rules in
// JavaScript would be a second copy that can drift, and a drifted copy silently guards something
// other than what gets baked.
const path = require("path");
const { runLuaDriver, runLuaDriverRecords } = require("./lua51");

const driver = path.join(__dirname, "bake.lua");

/**
 * Comment stripping, then probe substitution, for a whole list in one `lua5.1` process: `{ baked }`
 * or `{ error }` per body. **`CONSTANTS.*` is not substituted**: those values come only from a
 * really loaded `Constants`, and neither caller cares about them. The checks fill that spot with
 * something the syntax allows, and the golden records the token as it stands.
 *
 * A probe whose value is `false` in the shipped branch **loses its whole call**. That is where a
 * `local x = PROBE.Winner(i)` that was fine in the source becomes `local x = `, so only a body that
 * comes through here can be said to compile in the game.
 */
function bakeLiveAll(bodies) {
    const out = runLuaDriverRecords(driver, "live-batch", bodies, bodies.length * 2);
    const results = [];
    for (let i = 0; i < out.length; i += 2) {
        results.push(out[i] === "ok" ? { baked: out[i + 1] } : { error: out[i + 1] });
    }
    return results;
}

/** What the game actually receives: `BakeSnippet` itself, `CONSTANTS.*` turned into values. */
function bakeShipped(body) {
    return runLuaDriver(driver, "shipped", body);
}

/**
 * Reads one of `Constants`' string tables out as it stands.
 *
 * Folded onto tab and newline and fetched in one go. What is read here is single-line expressions,
 * so there is no fold to land inside a value.
 */
function constantStringTable(name) {
    const dump = runLuaDriver(driver, "constants", name);

    const out = {};
    if (dump.length === 0) return out;
    for (const row of dump.split("\n")) {
        const at = row.indexOf("\t");
        out[row.slice(0, at)] = row.slice(at + 1);
    }
    return out;
}

module.exports = { bakeLiveAll, bakeShipped, constantStringTable };
