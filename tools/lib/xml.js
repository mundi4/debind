// The one reading of our XML that every XML check shares: which files, and what tags are in them.
//
// **Every XML check reads through here, and none keeps its own walk or tag pattern.** Two readers
// with their own copies read the same file differently, so a file one check passes another misreads.
const path = require("path");
const { addonNames } = require("./addons");
const { filesUnder } = require("./files");

const xmlFilesUnder = (dir, withLibs = false) => filesUnder(dir, ".xml", withLibs);

/** Our XML: every addon folder's (`addons.js`), as `{ file, rel }` with `rel` using `/`. `withLibs`
 *  takes in the bundled libraries' XML too, which the game loads like ours. */
function ourXmlFiles(root, withLibs = false) {
    const out = [];
    for (const dir of addonNames(root)) {
        for (const file of xmlFilesUnder(path.join(root, dir), withLibs)) {
            out.push({ file, rel: path.relative(root, file).replace(/\\/g, "/") });
        }
    }
    return out;
}

// A tag, or something to step over whole: a comment, a CDATA section, a processing instruction.
// Matching those as alternatives, rather than blanking them first, keeps every index the file's own.
// CDATA matters although none of our XML has any today: a script body in one holds `a < b and c > 0`,
// which would otherwise read as a tag named `b`.
const TOKEN = /<!--[\s\S]*?-->|<!\[CDATA\[[\s\S]*?\]\]>|<\?[\s\S]*?\?>|<(\/?)([A-Za-z][\w.-]*)((?:[^>"']|"[^"]*"|'[^']*')*?)(\/?)>/g;
const ATTR = /([A-Za-z][\w.:-]*)\s*=\s*(?:"([^"]*)"|'([^']*)')/g;

/**
 * The tags of one file in document order: `{ name, closing, selfClosing, attrs, line }`, where
 * `attrs` is an array of `{ name, value, line }` so that an attribute written twice is still seen
 * twice, and `line` is 1-based.
 */
function tokenize(text) {
    const lineStarts = [0];
    for (let i = 0; i < text.length; i++) {
        if (text.charCodeAt(i) === 10) lineStarts.push(i + 1);
    }
    const lineAt = (index) => {
        let lo = 0;
        let hi = lineStarts.length - 1;
        while (lo < hi) {
            const mid = (lo + hi + 1) >> 1;
            if (lineStarts[mid] <= index) lo = mid;
            else hi = mid - 1;
        }
        return lo + 1;
    };

    const tags = [];
    TOKEN.lastIndex = 0;
    let m;
    while ((m = TOKEN.exec(text))) {
        if (m[2] === undefined) continue;
        const attrText = m[3] || "";
        const attrStart = m.index + 1 + m[1].length + m[2].length;
        const attrs = [];
        ATTR.lastIndex = 0;
        let a;
        while ((a = ATTR.exec(attrText))) {
            attrs.push({ name: a[1], value: a[2] !== undefined ? a[2] : a[3], line: lineAt(attrStart + a.index) });
        }
        tags.push({
            name: m[2],
            closing: m[1] === "/",
            selfClosing: m[4] === "/",
            attrs,
            line: lineAt(m.index),
        });
    }
    return tags;
}

/** The value of the first attribute `name` on a tag, or null. */
function attr(tag, name) {
    const found = tag.attrs.find((a) => a.name === name);
    return found ? found.value : null;
}

module.exports = { ourXmlFiles, xmlFilesUnder, tokenize, attr };
