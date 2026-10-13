// The camelot probe's record, for the tools that make Debind/ClassSpells_Camelot.lua.
//
// Without a path given, the newest !!DebindBench.lua under the camelot client's WTF that holds the
// probe's global is read (`WOW_ROOT` as `npm run link` takes it). **Newest, not fullest**: the probe
// makes its global at every camelot login, so the check leaves out only an account whose record was
// forgotten, and an account played last with little recorded is the one read. Pass the path to read
// another. It is read by the same Lua the game uses rather than by a parser of our own.
const fs = require("fs");
const path = require("path");
const { execFileSync } = require("child_process");

const WOW_ROOT = process.env.WOW_ROOT || "C:\\Games\\World of Warcraft";
const CLIENT = "_classic_beta_";
const FILE = "!!DebindBench.lua";
const GLOBAL = "DebindBench_camelotProbe";

function die(msg) {
    console.error(msg);
    process.exit(1);
}

function findRecord() {
    const accounts = path.join(WOW_ROOT, CLIENT, "WTF", "Account");
    if (!fs.existsSync(accounts)) {
        die(`No ${accounts}   (pass the file's path, or set WOW_ROOT)`);
    }
    const holds = new RegExp(`^${GLOBAL} = `, "m");
    const found = fs.readdirSync(accounts)
        .map((a) => path.join(accounts, a, "SavedVariables", FILE))
        .filter((f) => fs.existsSync(f))
        .map((f) => ({ f, at: fs.statSync(f).mtimeMs }))
        .sort((a, b) => b.at - a.at)
        .find(({ f }) => holds.test(fs.readFileSync(f, "utf8")));
    if (!found) {
        die(`No ${FILE} holding ${GLOBAL} under ${accounts}`);
    }
    return found.f;
}

/**
 * The lines `script` prints with `file` loaded and the probe's record in the local `probe`. A
 * script that exits 2 has said on stderr what is missing from the record.
 *
 * **`maxBuffer` well past the default 1 MB**: the record only grows, every trainer and spellbook
 * the probe reads added to it, and the fetch step's dump of them passed that on 2026-10-13
 * (1,203,449 bytes), where the call dies with `ENOBUFS` and nothing else.
 */
function readLines(file, script) {
    let text;
    // A file without the record is the wrong file, not an empty record: read as empty, the fetch
    // step would rewrite the spell list from wowhead alone and say nothing.
    const head = `dofile(${JSON.stringify(file)})
local probe = ${GLOBAL} and ${GLOBAL}.records
if type(probe) ~= "table" then
    io.stderr:write(${JSON.stringify(file)} .. " holds no ${GLOBAL}.records\\n")
    os.exit(2)
end
`;
    try {
        text = execFileSync("lua5.1", ["-e", head + script], { encoding: "utf8", maxBuffer: 256 * 1024 * 1024 });
    } catch (err) {
        die((err.stderr || err.message).trim());
    }
    return text.trim().split(/\r?\n/).filter((l) => l !== "");
}

module.exports = { die, findRecord, readLines };
