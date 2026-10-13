// Does every Blizzard template our XML inherits still exist?
//   node tools/check-templates.js              use the cache while it is fresh
//   node tools/check-templates.js --refresh    download regardless
//
// Issue #8 is why: `GlowBorderTemplate` had disappeared, and nobody knew until after a release.
// Inheriting a template that is gone breaks in the game and nowhere else.
//
// **Only before a release** (`--release`), never in `--all`. Deciding needs github.com, so a shaky
// network would turn a build red for nothing in the code; and what breaks this check is Blizzard
// shipping a patch, not a commit of ours.
//
// The source is the `live` branch of Gethe/wow-ui-source. What we ship goes to live, so live is
// what it is judged against.
//
// **Not the local `wow-reference/wow-ui-source/mainline/`, even though it is a checkout of that same
// branch.** That one is whatever build somebody pinned it to, and a checkout sitting a patch
// ahead answers "does this template exist" for a client the reader is not on.

const fs = require("fs");
const path = require("path");
const https = require("https");
const zlib = require("zlib");
const { ourXmlFiles, tokenize, attr } = require("./lib/xml");

const BRANCH = process.env.WOW_UI_BRANCH || "live";
const REPO = "Gethe/wow-ui-source";

const repoRoot = path.resolve(__dirname, "..");
const cacheDir = path.join(__dirname, "cache");
const cachePath = path.join(cacheDir, `blizzard-templates-${BRANCH}.json`);

// **How long the cache lives.** A cache nobody deletes lives forever, and then the question "did
// Blizzard drop a template this patch" keeps passing against the first snapshot ever taken: better
// slow than a check that quietly lies. Patches mostly land on Tuesdays, so a week sees at least one.
const CACHE_MAX_AGE_DAYS = Number(process.env.WOW_UI_CACHE_DAYS || 7);

// Connection-level errors: the source could not be reached, or the connection to it broke. A
// certificate or TLS failure belongs here too; it is a fact about the network in between (a proxy, a
// clock), not about our XML.
const UNREACHABLE = new Set(["ENOTFOUND", "EAI_AGAIN", "EAI_FAIL", "ETIMEDOUT", "ECONNRESET",
    "ECONNREFUSED", "ECONNABORTED", "EPIPE", "ENETDOWN", "ENETUNREACH", "EHOSTUNREACH", "EHOSTDOWN",
    "EPROTO", "ERR_STREAM_PREMATURE_CLOSE"]);
const isTlsFailure = (err) => typeof err.code === "string" && /CERT|TLS|SSL|SELF_SIGNED/.test(err.code);

// Names that are neither ours nor in Blizzard's XML and are fine anyway. When adding one, leave a
// line saying why it is fine.
const ALLOWED_MISSING = {
    // (none)
};

/** Template names declared `virtual="true"`, and font object names, which are inherited by name
 *  without `virtual`. */
function collectDefined(xml, into) {
    for (const tag of tokenize(xml)) {
        if (tag.closing) continue;
        const name = attr(tag, "name");
        if (!name) continue;
        if (attr(tag, "virtual") === "true" || tag.name === "Font" || tag.name === "FontFamily") {
            into.add(name);
        }
    }
}

/** The names `inherits="A, B"` points at, each with the files that point at it. */
function collectReferenced(xml, into, file) {
    for (const tag of tokenize(xml)) {
        const inherits = !tag.closing && attr(tag, "inherits");
        if (!inherits) continue;
        for (const name of inherits.split(",")) {
            const trimmed = name.trim();
            if (trimmed) {
                if (!into.has(trimmed)) into.set(trimmed, new Set());
                into.get(trimmed).add(file);
            }
        }
    }
}

/** Calls `onFile` with each `.xml` in a tar stream. Unpacked whole it is hundreds of MB, so it is
 *  read as it flows. */
function readTarXml(stream, onFile) {
    return new Promise((resolve, reject) => {
        let buf = Buffer.alloc(0);
        let mode = "header";
        let remaining = 0;
        let pad = 0;
        let wanted = false;
        let chunks = null;
        let name = "";

        const str = (b, off, len) => {
            const end = b.indexOf(0, off);
            return b.toString("utf8", off, end >= 0 && end < off + len ? end : off + len);
        };

        stream.on("data", (chunk) => {
            buf = buf.length ? Buffer.concat([buf, chunk]) : chunk;
            let off = 0;
            for (;;) {
                if (mode === "header") {
                    if (buf.length - off < 512) break;
                    const h = buf.subarray(off, off + 512);
                    off += 512;
                    if (h[0] === 0) continue; // the zero blocks that end an archive
                    const entry = str(h, 0, 100);
                    const prefix = str(h, 345, 155);
                    remaining = parseInt(str(h, 124, 12).trim() || "0", 8) || 0;
                    pad = (512 - (remaining % 512)) % 512;
                    name = prefix ? `${prefix}/${entry}` : entry;
                    wanted = String.fromCharCode(h[156]) === "0" && name.toLowerCase().endsWith(".xml");
                    chunks = wanted ? [] : null;
                    mode = "data";
                } else {
                    if (remaining > 0) {
                        const take = Math.min(remaining, buf.length - off);
                        if (take === 0) break;
                        if (wanted) chunks.push(Buffer.from(buf.subarray(off, off + take)));
                        off += take;
                        remaining -= take;
                    }
                    if (remaining === 0) {
                        if (buf.length - off < pad) break;
                        off += pad;
                        if (wanted) onFile(name, Buffer.concat(chunks).toString("utf8"));
                        chunks = null;
                        mode = "header";
                    }
                }
            }
            buf = buf.subarray(off);
        });
        stream.on("end", resolve);
        stream.on("error", reject);
    });
}

// No byte for this long and the source counts as unreachable. Without it a stalled transfer holds the
// check, and the release job running it, until something outside kills them.
const IDLE_TIMEOUT_MS = 60000;

function get(url) {
    return new Promise((resolve, reject) => {
        const req = https.get(url, { headers: { "User-Agent": "debind-check-templates" } }, (res) => {
            if (res.statusCode >= 300 && res.statusCode < 400 && res.headers.location) {
                res.resume();
                resolve(get(res.headers.location));
            } else if (res.statusCode !== 200) {
                res.resume();
                reject(Object.assign(new Error(`${url} -> HTTP ${res.statusCode}`), { status: res.statusCode }));
            } else {
                resolve(res);
            }
        });
        req.on("error", reject);
        // The socket's idle time, so it also covers a body that stops arriving halfway.
        req.setTimeout(IDLE_TIMEOUT_MS, () => req.destroy(Object.assign(
            new Error(`nothing received for ${IDLE_TIMEOUT_MS / 1000} s`), { code: "ETIMEDOUT" })));
    });
}

async function downloadBlizzardTemplates() {
    const url = `https://codeload.github.com/${REPO}/tar.gz/refs/heads/${BRANCH}`;
    console.log(`Downloading ${REPO}@${BRANCH}...`);
    const res = await get(url);
    const defined = new Set();
    let files = 0;
    // `pipe` forwards data and not errors: a connection failing mid-transfer fails `res` alone, so it
    // is handed to the stream the walk listens on.
    const gunzip = zlib.createGunzip();
    res.on("error", (err) => gunzip.destroy(err));
    await readTarXml(res.pipe(gunzip), (_, xml) => {
        files++;
        collectDefined(xml, defined);
    });
    console.log(`  ${defined.size} templates in ${files} XML files`);
    return [...defined].sort();
}

/** The cache's age in days; a cache that is missing or unreadable counts as too old. */
function cacheAgeDays() {
    try {
        return (Date.now() - fs.statSync(cachePath).mtimeMs) / 86400000;
    } catch {
        return Infinity;
    }
}

async function blizzardTemplates() {
    const refresh = process.argv.includes("--refresh");
    const age = cacheAgeDays();
    // Progress goes to stdout. On stderr, PowerShell wraps a native command's output in an
    // ErrorRecord, and every passing run would show as a red block.
    if (!refresh && age <= CACHE_MAX_AGE_DAYS) {
        console.log(`Using the cache (${age < 1 ? "from today" : `${Math.floor(age)} days old`}); --refresh downloads again.`);
        return new Set(JSON.parse(fs.readFileSync(cachePath, "utf8")).names);
    }
    if (age !== Infinity) {
        console.log(`The cache is ${Math.floor(age)} days old (at most ${CACHE_MAX_AGE_DAYS}); downloading again.`);
    }
    // Exit 3 is "could not run", and it is only for a source that could not be reached: a connection
    // that failed, or GitHub answering that it is busy. That is a fact about the network, not about
    // our XML. Any other failure is this check's own (a branch that does not exist, a tar it misreads)
    // and fails, since a skip would hide it on every run. A stale cache is not used in place of a
    // download, because a cache that old is the thing being refused.
    let names;
    try {
        names = await downloadBlizzardTemplates();
    } catch (err) {
        const unreachable = UNREACHABLE.has(err.code) || isTlsFailure(err) || err.status === 429 || err.status >= 500;
        console.log(`Blizzard's UI source could not be downloaded (${err.message}), so nothing was checked.`);
        process.exit(unreachable ? 3 : 1);
    }
    fs.mkdirSync(cacheDir, { recursive: true });
    fs.writeFileSync(cachePath, JSON.stringify({ branch: BRANCH, names }, null, 0));
    return new Set(names);
}

async function main() {
    const ours = new Set();
    const referenced = new Map();
    for (const { file, rel } of ourXmlFiles(repoRoot)) {
        const xml = fs.readFileSync(file, "utf8");
        collectDefined(xml, ours);
        collectReferenced(xml, referenced, rel);
    }

    const blizzard = await blizzardTemplates();
    const missing = [];
    for (const [name, files] of referenced) {
        if (ours.has(name) || blizzard.has(name) || name in ALLOWED_MISSING) continue;
        missing.push([name, [...files]]);
    }

    const external = [...referenced.keys()].filter((n) => !ours.has(n)).length;
    console.log(`${referenced.size} names inherited: ${referenced.size - external} ours, ${external} Blizzard's`);

    if (missing.length) {
        console.log(`\n${missing.length} templates not in Blizzard's source (${REPO}@${BRANCH}):`);
        for (const [name, files] of missing.sort()) {
            console.log(`  ${name}  <- ${files.join(", ")}`);
        }
        console.log(`\nRenamed or removed. It breaks only in the game, which is why it is stopped here.`);
        process.exit(1);
    }
    console.log("Every inherited template exists.");
    process.exit(0);
}

// Node exits 0 when nothing is left to wait on, even with a promise still unsettled. Every verdict
// here is an explicit exit, so reaching this means the check lost track of its download: a failure.
process.on("beforeExit", () => {
    console.log("The check ended without a verdict: the download neither finished nor failed.");
    process.exit(1);
});

main().catch((err) => {
    console.log(err.message);
    process.exit(1);
});
