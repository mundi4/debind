// Are the client's strings the headless specs read still the client's, and only the shim's to set?
//   node tools/check-shim-strings.js
//
// `tests/wow_shim.lua` and `tests/wow_frames.lua` define the client strings the addon reads
// (`_G.SLASH_CAST1 = "/cast";`), copied by hand from the client. Nothing tied a copy to its source,
// so they drifted with nobody noticing (found 2026-10-21): BINDING_NAME_TOGGLEGAMEMENU read
// "Game Menu" here and "Toggle Game Menu" in the client, and SLASH_PETATTACK1 named a command the
// client does not have, while the real SLASH_PET_ATTACK1 and SLASH_PET_FOLLOW1 were set by specs
// that never put them back. Each is held against `wow-reference/globalstrings/enUS.lua`, the
// client's own strings, and written out literally so it can be.
//
// **A spec that sets one fails this.** One that does keeps it for every spec after it (`resetWorld`
// puts back only what `install` defines), and holds its own copy nothing checks.
//
// Without `wow-reference` (CI, cloud sessions) this cannot run, and says so (exit 3, SKIP).

const fs = require("fs");
const path = require("path");

const repoRoot = path.resolve(__dirname, "..");
const SHIM = ["tests/wow_shim.lua", "tests/wow_frames.lua"];

const dump = path.join(require("./lib/reference"), "globalstrings", "enUS.lua");
if (!fs.existsSync(dump)) {
    console.log(`${dump} not found, so the shim's client strings were not checked (npm run globalstrings)`);
    process.exit(3);
}

// Carriage returns come off on the way in: `core.autocrlf` writes them on checkout.
const read = (f) => fs.readFileSync(f, "utf8").replace(/\r/g, "");

const client = new Map();
for (const match of read(dump).matchAll(/^([A-Za-z0-9_]+) = ("(?:[^"\\]|\\.)*");$/gm)) {
    client.set(match[1], match[2]);
}

const problems = [];
let count = 0;
for (const source of SHIM) {
    const text = read(path.join(repoRoot, source));
    for (const match of text.matchAll(/_G\.([A-Z][A-Z0-9_]+) = ("(?:[^"\\]|\\.)*");/g)) {
        const [, name, value] = match;
        count++;
        if (!client.has(name)) {
            problems.push(`${source}: ${name} is not one of the client's strings`);
        } else if (client.get(name) !== value) {
            problems.push(`${source}: ${name} is ${value} here and ${client.get(name)} in the client`);
        }
    }
}

const testsDir = path.join(repoRoot, "tests");
for (const file of fs.readdirSync(testsDir).filter((f) => f.endsWith(".lua")).sort()) {
    const source = `tests/${file}`;
    if (SHIM.includes(source)) continue;
    const text = read(path.join(testsDir, file));
    const sets = /(?:_G\.([A-Za-z0-9_]+)\s*=[^=]|_G\["([A-Za-z0-9_]+)"\]\s*=[^=]|rawset\(_G,\s*"([A-Za-z0-9_]+)")/g;
    for (const match of text.matchAll(sets)) {
        const name = match[1] || match[2] || match[3];
        if (client.has(name)) {
            problems.push(`${source}: sets the client's ${name}, which the shim holds (tests/wow_shim.lua)`);
        }
    }
}

for (const problem of problems) console.log(problem);
if (problems.length > 0) {
    console.log(`${problems.length} problems with the client strings the specs read.`);
    process.exit(1);
}
console.log(`All ${count} of the shim's client strings are the client's, and no spec sets one.`);
