// Compare every locale file against enUS.
//   node tools/check-locales.js
//   node tools/check-locales.js --missing    (also list the untranslated keys)
//
// What it is here for is what goes wrong without a word on screen: a key left behind after enUS
// dropped it, a key written twice in one file, a placeholder that moved. That last one is the
// loud failure - `format()` raises where an argument is not there, and whoever wrote the
// translation has never opened that window in their own client.
//
// **A key a locale does not carry is not a failure.** locales.xml loads enUS first and each
// locale overwrites only what it translates, so an untranslated key comes out in English, which
// is a working answer - enUS is the one file that has to be complete. Their number is printed and
// nothing has to be registered to excuse it: the exemption list this file used to keep cost an
// edit for every new string and told nobody anything the count does not.
// writing-user-facing-text.md holds the rule.
//
// No network, unlike check-templates, so it can be run at any time.

const fs = require("fs");
const path = require("path");
const { addonNames } = require("./lib/addons");
const { filesUnder } = require("./lib/files");

const localesDir = path.join(__dirname, "..", "Debind", "Locales");
const BASE = "enUS";
const LIST_MISSING = process.argv.includes("--missing");

// **Keys whose translation rightly takes more placeholders than the base.** The caller already
// passes that argument and the base just does not use it - Lua's `format()` drops a surplus
// argument without raising. Only the other direction (an argument missing) raises, and that one is
// still caught.
//
// It is real because languages split here: English can point at what the tooltip title already said
// with "this spec", where Korean needs the name itself in that spot for the sentence to stand.
//
// The value is **every placeholder that locale may use**, and it is compared against instead of the
// base rather than waved through. When the base uses no placeholder there is nothing to line up
// against, and waving the key through would pass a `%d` written by mistake, which raises the moment
// a string goes in.
//
// The value is read exactly like a locale string, so **the order it is written in is the expected
// order.** This is where a language whose word order differs records it: no machine can tell a
// reversed translation from one that has to be reversed, so a person writes the latter down here and
// everything else is caught.
//
// When adding one, leave a line naming **the call site that passes the argument**.
const EXTRA_SPECS_OK = {
    // The picked count, then the total, the order the string is written for. Korean reads "8 picked
    // out of 24" total-first.
    EXPORT_SELECTED_COUNT: { koKR: "%2$d%1$d" },
};

// Anchored at the start of the line so a commented-out `-- L["X"]` is not counted.
const ASSIGN = /^L\["([^"]+)"\]\s*=\s*(.*)$/gm;

// **A key that matches can still raise when its placeholders do not.** Unlike a missing key this is
// not quiet: `format()` raises a Lua error where an argument is not there, and whoever translated it
// has never opened that screen in their own client. Comparing these by hand stopped when koKR came in
// whole (3.1).
const SPEC = /%(?:(\d+)\$)?[-+ #0]*\d*(?:\.\d+)?([sdfxXqcieg%])/g;

/** `%%` is a literal percent sign and takes no argument. */
function readSpecs(text) {
    const out = [];
    for (const m of text.matchAll(SPEC)) {
        if (m[2] !== "%") {
            out.push({ arg: m[1] ? Number(m[1]) : null, conv: m[2] });
        }
    }
    return out;
}

/**
 * Spells the placeholders out so they can be compared: **which argument, of which kind, in which
 * spot.** An unnumbered placeholder's argument is its position, which is how `format()` reads it.
 *
 * All this does is **make the numbers explicit**. Whether the order moved is for the comparison
 * against the base to say - some languages really do reorder (`EXTRA_SPECS_OK`), so right and wrong
 * are not decided here.
 *
 * **Two placeholders of one kind have to be numbered.** That is the one place this check would have
 * a hole: translate `"%s over %s"` with the two swapped and both sides read `%s%s`, `format()` does
 * not raise, and the screen shows the two values the wrong way round. Numbered, the swap is written
 * into the string and caught here.
 *
 * Kinds that differ (`%s` and `%d`) show a swap by themselves, so they need no number.
 */
function contract(specs) {
    const numbered = specs.filter((s) => s.arg !== null);
    if (numbered.length > 0 && numbered.length !== specs.length) {
        return { error: "numbered and unnumbered placeholders mixed in one string" };
    }

    if (numbered.length === 0) {
        for (const s of specs) {
            if (specs.filter((o) => o.conv === s.conv).length > 1) {
                return { error: `%${s.conv} appears more than once without numbers - write \`%1$${s.conv}\` and so on` };
            }
        }
    }

    const conv = new Map();
    for (const s of numbered) {
        const prev = conv.get(s.arg);
        if (prev !== undefined && prev !== s.conv) {
            return { error: `argument ${s.arg} is used as both %${prev} and %${s.conv}` };
        }
        conv.set(s.arg, s.conv);
    }

    return { sig: specs.map((s, i) => `%${s.arg ?? i + 1}$${s.conv}`).join("") };
}

// A locale's keys are its own file and, when there is one, the help pages generated for it
// (`tools/build-help.js`). They load one after the other into the same `L`, so a key set in both
// is a duplicate like any other.
function readKeys(locale) {
    return readFiles([path.join(localesDir, `${locale}.lua`), path.join(localesDir, "Help", `${locale}.lua`)]);
}

function readFiles(files) {
    const keys = new Set();
    const dupes = [];
    const contracts = new Map();
    for (const file of files.filter((f) => fs.existsSync(f))) {
        const src = fs.readFileSync(file, "utf8");
        for (const m of src.matchAll(ASSIGN)) {
            if (keys.has(m[1])) {
                dupes.push(m[1]);
            }
            keys.add(m[1]);
            contracts.set(m[1], contract(readSpecs(m[2])));
        }
    }
    return { keys, dupes, contracts };
}

// **A key the code asks for and enUS does not carry.** `L`'s metatable answers an unknown key
// with the key itself, so the failure is a screen reading `TYPE_SETSWITCH_NONE` where a sentence
// belongs: no error, no empty label, nothing a locale comparison can see. That is what shipped,
// and it is why this half exists at all.
//
// **Literal lookups only.** Plenty of keys are assembled (`"TYPE_" .. strupper(type)`,
// `LLL[answer.label]`), and those cannot be resolved by reading the source. Anything spelled out
// in the file is checked, which is most of them and was the one that got through.
//
// Whole-line Lua comments are dropped first: commented-out code names keys that were deliberately
// retired, and one of those would be reported forever.
const LOOKUP = /\bL{1,3}\["([A-Z0-9_]+)"\]/g;

function usedKeys(dir, into) {
    const files = [...filesUnder(dir, ".lua", true), ...filesUnder(dir, ".xml", true)]
        .filter((full) => !full.startsWith(localesDir + path.sep))
        .sort();
    for (const full of files) {
        const src = fs.readFileSync(full, "utf8");
        for (const line of src.split(/\r?\n/)) {
            if (/^\s*--/.test(line)) {
                continue;
            }
            for (const m of line.matchAll(LOOKUP)) {
                if (!into.has(m[1])) {
                    into.set(m[1], path.relative(path.join(__dirname, ".."), full));
                }
            }
        }
    }
    return into;
}

const files = fs.readdirSync(localesDir).filter((f) => f.endsWith(".lua"));
const base = readKeys(BASE);

let failed = false;

// Every addon and not only Debind: the companions have no locale file of their own and read this table.
const root = path.join(__dirname, "..");
const used = new Map();
for (const name of addonNames(root)) {
    usedKeys(path.join(root, name), used);
}
const unknown = [...used].filter(([key]) => !base.keys.has(key));
if (unknown.length > 0) {
    failed = true;
    console.log(`${BASE}: ${unknown.length} keys the code asks for and ${BASE} lacks (the screen shows the key's name)`);
    for (const [key, where] of unknown) {
        console.log(`  - ${key} (${where})`);
    }
}

if (base.dupes.length > 0) {
    failed = true;
    console.log(`${BASE}: ${base.dupes.length} duplicate keys - ${base.dupes.join(", ")}`);
}

// **The base's own placeholders have to be unambiguous first.** An original with two unnumbered `%s`
// raises nothing by itself, but it hands translators a template that looks safe to swap, and there
// is nothing to compare them against.
const baseBroken = [...base.contracts].filter(([, c]) => c.error);
if (baseBroken.length > 0) {
    failed = true;
    console.log(`${BASE}: ${baseBroken.length} keys with ambiguous placeholders`);
    for (const [k, c] of baseBroken) {
        console.log(`  - ${k}: ${c.error}`);
    }
}

for (const file of files) {
    const locale = path.basename(file, ".lua");
    if (locale === BASE) {
        continue;
    }

    const { keys, dupes, contracts } = readKeys(locale);

    // Ambiguous ones are cut first: a string without a contract has nothing to compare.
    const vague = [...contracts].filter(([, c]) => c.error);

    // **Order is compared too.** A reversed translation puts the two values in each other's spot
    // without an error. A language that has to reverse them is written into `EXTRA_SPECS_OK`, and
    // anything not written there is caught.
    const badSpecs = [...base.contracts]
        .filter(([k, c]) => keys.has(k) && !c.error && !contracts.get(k).error)
        .map(([k, c]) => {
            const extra = (EXTRA_SPECS_OK[k] || {})[locale];
            return [k, extra !== undefined ? contract(readSpecs(extra)).sig : c.sig, contracts.get(k).sig];
        })
        .filter(([, want, got]) => want !== got);

    // Not translated here yet. Reported, never failed - enUS stands in for every one of them.
    const absent = [...base.keys].filter((k) => !keys.has(k)).sort();
    // A key enUS does not carry is **what is left of a deleted string**. It never reaches the
    // screen, so it looks harmless, but the next person takes it for one still in use and edits it.
    const stale = [...keys].filter((k) => !base.keys.has(k)).sort();

    if (dupes.length > 0) {
        failed = true;
        console.log(`${locale}: ${dupes.length} duplicate keys - ${dupes.join(", ")}`);
    }
    if (stale.length > 0) {
        failed = true;
        console.log(`${locale}: ${stale.length} keys ${BASE} lacks (left over from deleted strings)`);
        for (const k of stale) {
            console.log(`  - ${k}`);
        }
    }
    if (vague.length > 0) {
        failed = true;
        console.log(`${locale}: ${vague.length} keys with ambiguous placeholders`);
        for (const [k, c] of vague) {
            console.log(`  - ${k}: ${c.error}`);
        }
    }
    if (badSpecs.length > 0) {
        failed = true;
        console.log(`${locale}: ${badSpecs.length} keys whose format specifiers do not match`);
        // The expected value is not always `${BASE}`'s: for a key in EXTRA_SPECS_OK it is the one
        // written there.
        for (const [k, want, got] of badSpecs) {
            console.log(`  - ${k}: expected [${want || "none"}], found [${got || "none"}]`);
        }
    }
    if (absent.length > 0) {
        const how = LIST_MISSING ? "" : " - list them with --missing";
        console.log(`${locale}: ${absent.length} keys not translated yet (shown in ${BASE} meanwhile)${how}`);
        if (LIST_MISSING) {
            for (const k of absent) {
                console.log(`  - ${k}`);
            }
        }
    }
    if (stale.length === 0 && dupes.length === 0 && vague.length === 0 && badSpecs.length === 0) {
        console.log(`${locale}: ${keys.size} translated keys, format specifiers matching ${BASE}.`);
    }
}

// **A game type's own file only overrides.** `Debind.toc` loads `Locales/Camelot/*.lua` after the
// locales, on that game type alone (the conditions on its line say how), so every key there has to be
// one enUS carries and take the placeholders enUS's callers pass.
const camelotDir = path.join(localesDir, "Camelot");
const camelotFiles = fs.existsSync(camelotDir)
    ? fs.readdirSync(camelotDir).filter((f) => f.endsWith(".lua")) : [];
for (const file of camelotFiles) {
    const name = `Camelot/${path.basename(file, ".lua")}`;
    const { keys, dupes, contracts } = readFiles([path.join(camelotDir, file)]);
    const stale = [...keys].filter((k) => !base.keys.has(k)).sort();
    const badSpecs = [...keys]
        .filter((k) => base.keys.has(k) && !contracts.get(k).error && !base.contracts.get(k).error
            && contracts.get(k).sig !== base.contracts.get(k).sig)
        .sort();
    const vague = [...contracts].filter(([, c]) => c.error);
    if (dupes.length > 0) {
        failed = true;
        console.log(`${name}: ${dupes.length} duplicate keys - ${dupes.join(", ")}`);
    }
    if (stale.length > 0) {
        failed = true;
        console.log(`${name}: ${stale.length} keys ${BASE} lacks (there is no original for them to override)`);
        for (const k of stale) {
            console.log(`  - ${k}`);
        }
    }
    if (vague.length > 0) {
        failed = true;
        console.log(`${name}: ${vague.length} keys with ambiguous placeholders`);
        for (const [k, c] of vague) {
            console.log(`  - ${k}: ${c.error}`);
        }
    }
    if (badSpecs.length > 0) {
        failed = true;
        console.log(`${name}: ${badSpecs.length} keys whose format specifiers do not match ${BASE}`);
        for (const k of badSpecs) {
            console.log(`  - ${k}: expected [${base.contracts.get(k).sig || "none"}], found [${contracts.get(k).sig || "none"}]`);
        }
    }
    if (stale.length === 0 && dupes.length === 0 && vague.length === 0 && badSpecs.length === 0) {
        console.log(`${name}: ${keys.size} overriding keys, all in ${BASE} with the same format specifiers.`);
    }
}

if (failed) {
    process.exitCode = 1;
} else {
    console.log(`Against ${BASE}'s ${base.keys.size} keys, every translated one matches.`);
}
