// Takes the secure snippet bodies out of the source. `check-snippets.js` and `update-goldens.js`
// have to see the same bodies, so it lives here.
//
// **No list of anchors is kept by hand.** Bodies are collected by the shape of the call: with a
// list, a new snippet whose registration was forgotten drops out of every check without a word,
// which is exactly the failure these tools exist to stop.
const fs = require("fs");
const path = require("path");
const { filesUnder } = require("./files");

// The calls that take a snippet body as an argument.
//
// **A body passed through a call not named here is silently out of every check.** Bringing in
// `InstallSnippet` really did take the count from 46 to 43, and the three that went were the click
// wrappers, the hottest path in this repo. When the count drops, suspect this first.
const CALLS = /\b(SecureHandlerExecute|SecureHandlerWrapScript|SetAttribute|InstallSnippet)\s*\(/g;

// `local X_SNIPPET = ... [[body]] ... or ""`. The idiom for a snippet split into pieces (the part
// that goes in only in a DEBUG build), so references are resolved and the joined form is read too.
const SNIPPET_LOCAL = /\blocal\s+([A-Za-z_][\w]*_SNIPPET)\s*=/g;

// **Not every piece is DEBUG-only.** A piece pulled out so two bodies can share it always goes in.
// Counting those as "missing from a build" records a shape that never exists, and the lines taken out
// of it leave every check: pulling a piece out becomes a way out of the checks.
//
// What decides is **whether the declaration is gated on DEBUG**: the condition in front, not the
// `or ""` behind, since the condition is the real gate. Whether a build lacks the piece is set by
// that condition, not by what it falls back to.
const DEBUG_GATED = /\bDEBUG\b/;

/** The long string that opens at position i, or null. */
function readLongString(src, i) {
    if (src[i] !== "[") return null;
    let j = i + 1;
    while (src[j] === "=") j++;
    if (src[j] !== "[") return null;
    const level = j - i - 1;
    let body = j + 1;
    // One newline right after the opening bracket is not part of the string (Lua's rule).
    if (src[body] === "\r") body++;
    if (src[body] === "\n") body++;
    const close = "]" + "=".repeat(level) + "]";
    const end = src.indexOf(close, body);
    if (end < 0) return null;
    return { body: src.slice(body, end), next: end + close.length };
}

/**
 * Collects the bodies in a call's arguments, scanning from its opening parenthesis to the matching
 * close. A small scanner that steps over comments, quoted strings and nested parentheses: a regex
 * cannot tell a parenthesis inside a long string from a real one.
 *
 * **One argument is one body.** Pieces joined with `..` become one body, and the comma between
 * arguments ends it. `SecureHandlerWrapScript` takes a preBody and a postBody, and gluing them would
 * check a source that never exists.
 */
function collectBodies(src, openParen, snippetLocals) {
    const bodies = [];
    let parts = [];
    let depth = 1;
    let i = openParen + 1;

    const flush = () => {
        if (parts.length) bodies.push(parts);
        parts = [];
    };

    while (i < src.length && depth > 0) {
        const two = src.substr(i, 2);

        if (two === "--") {
            const long = readLongString(src, i + 2);
            if (long) { i = long.next; continue; }
            const nl = src.indexOf("\n", i);
            i = nl < 0 ? src.length : nl + 1;
            continue;
        }

        const long = readLongString(src, i);
        if (long) {
            parts.push({ literal: long.body });
            i = long.next;
            continue;
        }

        const c = src[i];
        if (c === '"' || c === "'") {
            i++;
            while (i < src.length && src[i] !== c) {
                i += src[i] === "\\" ? 2 : 1;
            }
            i++;
            continue;
        }

        if (c === "(") { depth++; i++; continue; }
        if (c === ")") { depth--; i++; continue; }
        if (c === "," && depth === 1) { flush(); i++; continue; }

        const ident = /^[A-Za-z_][\w]*/.exec(src.slice(i));
        if (ident) {
            if (snippetLocals.has(ident[0])) parts.push({ ref: ident[0] });
            i += ident[0].length;
            continue;
        }

        i++;
    }

    flush();
    return bodies;
}

/**
 * Blanks comments and string contents to spaces, keeping every other position and every newline, so
 * a position found in the result is the same position in the source.
 *
 * Two readers need that: finding calls, where a `SecureHandlerWrapScript(...)` written in a comment is
 * no call, and the 5.1 token check, where a colour code in a message (`"|cffff6666"`) is no bitwise or.
 *
 * `commentStarts`, when given an array, collects the index each comment opens at. That is the one
 * thing the mask alone cannot answer afterwards: a blanked run could have been a comment or a
 * string, and telling a trailing comment from a `"--"` inside a literal needs to know which.
 */
function blankNonCode(src, commentStarts) {
    const out = Array.from(src);
    const blank = (from, to) => {
        for (let k = from; k < to && k < out.length; k++) {
            if (out[k] !== "\n" && out[k] !== "\r") out[k] = " ";
        }
    };

    let i = 0;
    while (i < src.length) {
        if (src.substr(i, 2) === "--") {
            if (commentStarts) commentStarts.push(i);
            const long = readLongString(src, i + 2);
            const end = long ? long.next : (src.indexOf("\n", i) < 0 ? src.length : src.indexOf("\n", i));
            blank(i, end);
            i = end;
            continue;
        }
        const long = readLongString(src, i);
        if (long) { blank(i, long.next); i = long.next; continue; }
        const c = src[i];
        if (c === '"' || c === "'") {
            const start = i;
            i++;
            while (i < src.length && src[i] !== c) i += src[i] === "\\" ? 2 : 1;
            i++;
            blank(start, i);
            continue;
        }
        i++;
    }
    return out.join("");
}

/**
 * Collects the `local X_SNIPPET = [[body]]` pieces by name. An argument carrying one of those
 * names is only a name, so this is what turns it back into a body -- and it is also where a tool
 * that wants one piece on its own gets it.
 *
 * `code` is the same-length mask `blankNonCode` produces. Pass it if you already have one.
 */
function collectSnippetLocals(src, code) {
    code = code || blankNonCode(src);

    const snippetLocals = new Map();
    SNIPPET_LOCAL.lastIndex = 0;
    let m;
    while ((m = SNIPPET_LOCAL.exec(code))) {
        const long = (() => {
            for (let i = m.index + m[0].length; i < src.length; i++) {
                const s = readLongString(src, i);
                if (s) return { ...s, start: i };
                if (src[i] === "\n" && src.slice(m.index, i).includes(";")) return null;
            }
            return null;
        })();
        if (long) {
            // **A piece can be made of other pieces.** The body baked at a click is one: the
            // composition loop is a copy it shares with `UpdateMacroTexts`, and the log only
            // joins it in a DEBUG build. While only the first long string was taken, such a
            // declaration left here **cut off at its head** -- and it failing loudly, because the
            // cut left an `if` unclosed, was luck. Had it closed, the checks would have passed
            // while looking at a body the game never runs.
            const parts = [{ literal: long.body }];
            let i = long.next;
            for (;;) {
                while (/\s/.test(src[i])) i++;
                if (src.substr(i, 2) !== "..") break;
                i += 2;
                while (/\s/.test(src[i])) i++;

                const nested = readLongString(src, i);
                if (nested) {
                    parts.push({ literal: nested.body });
                    i = nested.next;
                    continue;
                }
                // Only a piece already collected counts. Declaration order is resolution order,
                // so a name declared later is not visible here -- and it is nil in Lua too.
                const ident = /^[A-Za-z_][\w]*/.exec(src.slice(i));
                if (ident && snippetLocals.has(ident[0])) {
                    parts.push({ ref: ident[0] });
                    i += ident[0].length;
                    continue;
                }
                break;
            }

            // The gate is written in front of the body, between `local X_SNIPPET =` and the bracket.
            const head = src.slice(m.index, long.start);
            const gated = DEBUG_GATED.test(head);

            // **A gated declaration and a declaration holding a gated piece are not the same.**
            // The first disappears whole in a release build; the second **stays, shorter**, with
            // only that spot emptied. One flag for both records the second as absent.
            const hasGatedPart = parts.some(
                (p) => p.ref !== undefined
                    && (snippetLocals.get(p.ref).gated || snippetLocals.get(p.ref).hasGatedPart));

            const pick = (p, off) => {
                if (p.ref === undefined) return p.literal;
                const ref = snippetLocals.get(p.ref);
                if (!off) return ref.body;
                return ref.gated ? "" : ref.bodyOff;
            };

            snippetLocals.set(m[1], {
                body: parts.map((p) => pick(p, false)).join(""),
                bodyOff: parts.map((p) => pick(p, true)).join(""),
                gated,
                hasGatedPart,
            });
        }
    }
    return snippetLocals;
}

/**
 * Every Lua file under `srcDir`, as a path relative to it with `/` separators, sorted.
 *
 * **Recursive, because a file in a subfolder used to drop out of every snippet check in silence.**
 * A top-level file's path is its bare name, so the golden's keys for those did not move. `Libs` is
 * other people's code and holds no snippet of ours.
 */
function luaFilesUnder(srcDir) {
    // Sorted after the paths are made relative with `/`: that order is the golden's, and a sort of
    // the absolute paths would put `\` where `/` stood and reorder its sections.
    return filesUnder(srcDir, ".lua")
        .map((full) => path.relative(srcDir, full).replace(/\\/g, "/"))
        .sort();
}

/**
 * Hands over every snippet body under `Debind/`, in order, as `{ file, line, call, label, body }`.
 *
 * `label` names the DEBUG branch. A body with a gated piece in it is handed over **both ways**: in a
 * release build that spot is an empty string and the seams fall elsewhere, so a fault can exist in
 * one of the two only.
 */
function forEachSnippet(srcDir, cb) {
    for (const file of luaFilesUnder(srcDir)) {
        const src = fs.readFileSync(path.join(srcDir, file), "utf8");
        // Positions in the mask are positions in the source.
        const code = blankNonCode(src);
        // The pieces first, so a call naming one can be resolved.
        const snippetLocals = collectSnippetLocals(src, code);

        let m;
        CALLS.lastIndex = 0;
        while ((m = CALLS.exec(code))) {
            const openParen = m.index + m[0].length - 1;
            const line = src.slice(0, m.index).split("\n").length;

            for (const parts of collectBodies(src, openParen, snippetLocals)) {
                // **An argument that is nothing but a piece's name is a body.** This used to
                // require at least one literal, which was true of every call on the day it was
                // written and stopped being true the moment a body was assembled entirely out of
                // pieces: six of them left every check at once, and the only sign was the count.
                // That is the exact failure this file's header exists for.
                if (!parts.length) continue;

                // Two shapes exist only when some piece is gated. One that always goes in reads the
                // same in both.
                const resolve = (p) => (p.ref ? snippetLocals.get(p.ref).body : p.literal);
                // **A piece has two shapes for either of two reasons**: its own declaration is
                // gated under DEBUG and it drops out whole, or it holds one that is and only
                // that spot empties. Treating the second as the first records the release shape
                // as missing entirely.
                const twoShapes = (p) => p.ref !== undefined
                    && (snippetLocals.get(p.ref).gated || snippetLocals.get(p.ref).hasGatedPart);
                const resolveOff = (p) => {
                    if (p.ref === undefined) return p.literal;
                    const ref = snippetLocals.get(p.ref);
                    return ref.gated ? "" : ref.bodyOff;
                };
                const variants = parts.some(twoShapes)
                    ? [["DEBUG=on", resolve], ["DEBUG=off", resolveOff]]
                    : [["", resolve]];

                for (const [label, pick] of variants) {
                    cb({ file, line, call: m[1], label, body: parts.map(pick).join("") });
                }
            }
        }
    }
}

module.exports = {
    readLongString, blankNonCode, collectBodies, collectSnippetLocals, forEachSnippet,
    CALLS, SNIPPET_LOCAL,
};
