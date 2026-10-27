// Does every widget type in the headless frame shell answer only what the client's type has?
//   node tools/check-shell-methods.js
//
// `tests/wow_frames.lua` stands in for the client's widgets, and a stand-in method the client does not
// have lets code pass headless that raises in the game: an EditBox stand-in once carried
// `SetMotionScriptsWhileDisabled`, the code called it, and the panel went down in the game. Each type's
// methods (`WIDGET_METHODS`, every table its chain reaches) are held against the client's own API
// documentation, `Blizzard_APIDocumentationGenerated`'s `Simple*API` files, for every client
// `wow-reference` holds. The shell is loaded by lua5.1 and its tables are read, not its text.
//
// Without `wow-reference` (CI, cloud sessions) this cannot run, and says so (exit 3, SKIP).

const fs = require("fs");
const path = require("path");
const { spawnSync } = require("child_process");

const repoRoot = path.resolve(__dirname, "..");
const reference = require("./lib/reference");
const CLIENTS = ["mainline", "forever"];

// The client's chain for each type the shell models, as the documentation files name its links.
// Every widget has the first four; a frame adds `Frame`, a region `Region`, and the type its own.
const SCRIPT_REGION = ["Object", "FrameScriptObject", "ScriptRegion", "ScriptRegionResizing"];
const FRAME = [...SCRIPT_REGION, "Frame"];
const REGION = [...SCRIPT_REGION, "Region"];
const CHAINS = {
    Frame: FRAME,
    Button: [...FRAME, "Button"],
    CheckButton: [...FRAME, "Button", "Checkbox"],
    EditBox: [...FRAME, "EditBox", "Font"],
    ScrollFrame: [...FRAME, "ScrollFrame"],
    Texture: [...REGION, "TextureBase", "Texture"],
    FontString: [...REGION, "FontString", "Font"],
};

const docDirs = CLIENTS
    .map((client) => [client, path.join(reference, "wow-ui-source", client, "Interface", "AddOns", "Blizzard_APIDocumentationGenerated")])
    .filter(([, dir]) => fs.existsSync(dir));
if (docDirs.length === 0) {
    console.log(`No Blizzard_APIDocumentationGenerated under ${path.join(reference, "wow-ui-source")}, so the shell's methods were not checked`);
    process.exit(3);
}

/** The functions one documentation file lists, by name. */
function documented(dir, link) {
    const file = path.join(dir, `Simple${link}APIDocumentation.lua`);
    if (!fs.existsSync(file)) {
        return null;
    }
    const text = fs.readFileSync(file, "utf8").replace(/\r/g, "");
    return new Set([...text.matchAll(/Name = "(\w+)",\n\s*Type = "Function"/g)].map((m) => m[1]));
}

const LIST = `
package.path = "tests/?.lua;" .. package.path
local frames = require("wow_frames")
for widgetType, methods in pairs(frames.WIDGET_METHODS) do
    local seen, tbl = {}, methods
    while tbl do
        for name, value in pairs(tbl) do
            if type(value) == "function" and not seen[name] then
                seen[name] = true
                print("method " .. widgetType .. " " .. name .. " " .. tostring(tbl):gsub("^table: ", ""))
            end
        end
        local meta = getmetatable(tbl)
        tbl = meta and meta.__index
    end
end
for intrinsic, widgetType in pairs(frames.INTRINSICS) do
    print("intrinsic " .. intrinsic .. " " .. widgetType)
end
`;
const run = spawnSync("lua5.1", ["-e", LIST], { cwd: repoRoot, encoding: "utf8" });
if (run.error || run.status !== 0) {
    console.log(`tests/wow_frames.lua could not be loaded: ${run.error ? run.error.message : run.stderr.trim()}`);
    process.exit(1);
}

// A method a shared table holds is reached by every type below it; it is checked for each of them and
// counted once, as the one definition it is.
const byType = new Map();
const definitions = new Set();
const intrinsics = [];
for (const line of run.stdout.split(/\r?\n/).filter(Boolean)) {
    const [kind, a, b, table] = line.split(" ");
    if (kind === "method") {
        if (!byType.has(a)) byType.set(a, []);
        byType.get(a).push(b);
        definitions.add(`${table} ${b}`);
    } else if (kind === "intrinsic") {
        intrinsics.push([a, b]);
    }
}

const problems = [];
for (const [widgetType, methods] of [...byType].sort(([a], [b]) => a.localeCompare(b))) {
    const chain = CHAINS[widgetType];
    if (!chain) {
        problems.push(`${widgetType}: a type in WIDGET_METHODS with no chain here (tools/check-shell-methods.js CHAINS)`);
        continue;
    }
    for (const [client, dir] of docDirs) {
        const has = new Set();
        for (const link of chain) {
            const names = documented(dir, link);
            if (!names) {
                problems.push(`${client}: no Simple${link}APIDocumentation.lua, which ${widgetType}'s chain names`);
                continue;
            }
            for (const name of names) has.add(name);
        }
        for (const method of methods.sort()) {
            if (!has.has(method)) {
                problems.push(`tests/wow_frames.lua: ${widgetType} answers ${method}, which the ${client} client's ${widgetType} does not have`);
            }
        }
    }
}
for (const [intrinsic, widgetType] of intrinsics) {
    if (!CHAINS[widgetType]) {
        problems.push(`tests/wow_frames.lua: the intrinsic ${intrinsic} is built on ${widgetType}, which has no chain here`);
    }
}

for (const problem of [...new Set(problems)]) console.log(problem);
if (problems.length > 0) {
    console.log(`${new Set(problems).size} problems: methods in the frame shell the client's widget does not have.`);
    process.exit(1);
}
console.log(`All ${definitions.size} methods the shell defines are the client's, for each of the ${byType.size} widget types that reach them (${docDirs.map(([c]) => c).join(", ")}).`);
