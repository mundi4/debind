// Is `DB_VERSION` in step with the migration ladder?
//   node tools/check-dbver.js
//
// A ladder in `Migration.lua` opens its steps with `dbver <= N`, and `MigrateDB` stops when the
// stored version is already `Constants.DB_VERSION`. So the highest step and the constant have to
// agree: the last step raises data to `N + 1`, and that is what `DB_VERSION` must be.
//
// **There is more than one ladder.** `MigrateLayer` walks a layer's actions; anything that is not
// an action lives elsewhere and needs its own, called from `MigrateDB` in the same pass. Being in
// order is a claim about **one** ladder -- each step standing on the shape the one before it
// produced -- so steps are grouped by the function they sit in before that is asked. Read as a
// single list, a second ladder's `dbver <= 5` looks like a step out of order.
//
// Why this exists: leaving `DB_VERSION` behind while the storage shape moves raises **nothing
// anywhere**. Every headless spec calls `MigrateLayer(layer, N)` directly and so never reads the
// constant; lint sees a number; the game boots. What happens instead is that `MigrateDB` returns at
// the door, the new `CleanUpDB` walks the un-migrated actions, and every field the new
// `KEYS_TO_SAVE` no longer names is deleted from the user's profile. `dbver` is then stamped
// forward on the next login and the migration never gets another chance.
//
// That is exactly what shipped in `2b8e87d` and cost a profile's conditions. One line would have
// caught it.

const fs = require("fs");
const path = require("path");

const repoRoot = path.resolve(__dirname, "..");
const read = (f) => fs.readFileSync(path.join(repoRoot, f), "utf8");

const constants = read("Debind/Constants.lua");
const declared = constants.match(/Constants\.DB_VERSION\s*=\s*(\d+)/);
if (!declared) {
    process.stderr.write("Could not read DB_VERSION out of Constants.lua.\n");
    process.exit(1);
}
const dbVersion = Number(declared[1]);

const migration = read("Debind/Migration.lua");

// Which function a step sits in, by the nearest `function` header above it. Lua has no block marker
// this can key on, and these migrations are declared at the top level, so the header line is what
// separates one ladder from the next.
const ladders = new Map();
const steps = [];
{
    // A step reads `if (dbver <= N and N < to) then`: `to` is where `MigrateDB` stops the ladder for
    // this version. The two numbers have to be the same one, which the backreference asks. A header
    // that does not match is counted below and reported, rather than dropping out of the count.
    const token = /^[ \t]*(?:local[ \t]+)?function[ \t]+([\w.:]+)|if[ \t]*\([ \t]*dbver[ \t]*<=[ \t]*(\d+)[ \t]+and[ \t]+\2[ \t]*<[ \t]*to[ \t]*\)[ \t]*then/gm;
    let where = "(top of file)";
    let m;
    while ((m = token.exec(migration)) !== null) {
        if (m[1] !== undefined) {
            where = m[1];
            continue;
        }
        const step = Number(m[2]);
        steps.push(step);
        if (!ladders.has(where)) {
            ladders.set(where, []);
        }
        ladders.get(where).push(step);
    }
}
if (steps.length === 0) {
    process.stderr.write("Read no migration step out of Migration.lua.\n");
    process.exit(1);
}

const problems = [];

const headers = (migration.match(/if[ \t]*\([ \t]*dbver[ \t]*<=/g) || []).length;
if (headers !== steps.length) {
    problems.push(
        `${headers} lines open with \`if (dbver <=\`, and ${steps.length} of them read as steps.` +
        ` A step has to read \`if (dbver <= N and N < to) then\`, with the same N twice.`
    );
}

const highest = Math.max(...steps);
if (highest + 1 !== dbVersion) {
    problems.push(
        `DB_VERSION is ${dbVersion}, and the highest step is \`dbver <= ${highest}\`.` +
        ` The last step raises data to ${highest + 1}, so that is what DB_VERSION has to be.`
    );
}

// A ladder is walked top to bottom in one pass, so each step has to stand on the shape the one
// before it produced. Out of order, an earlier step looks for a shape a later one already moved.
// Asked per ladder: two of them may carry the same number, and that is not a fault.
for (const [where, ladder] of ladders) {
    for (let i = 1; i < ladder.length; i++) {
        if (ladder[i] <= ladder[i - 1]) {
            problems.push(
                `${where}: steps out of order, \`dbver <= ${ladder[i]}\` after` +
                ` \`dbver <= ${ladder[i - 1]}\`. Each step stands on the shape the one before it produced.`
            );
        }
    }
}

if (problems.length > 0) {
    for (const problem of problems) {
        process.stderr.write(`  ${problem}\n`);
    }
    process.exit(1);
}

process.stdout.write(
    `DB_VERSION ${dbVersion} matches ${steps.length} steps across ${ladders.size} ladders ` +
    `(the highest is dbver <= ${highest}).\n`
);
