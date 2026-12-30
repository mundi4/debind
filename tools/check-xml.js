// Our XML, held to five rules. Every one of them is a mistake the game reports at most as one line in
// its log, or not at all.
//   node tools/check-xml.js
//
// The files and the tag reading are `lib/xml.js`'s, shared with `check-templates.js`. Each file is
// read once and every rule runs over the same tags.
//
//   tags         every tag is closed, in order, and no comment holds `--`. A stray tag makes the
//                parser drop the **whole file**, saying so only in the game's log.
//   attributes   every attribute name is one the client knows, read off Blizzard's own XML in
//                `wow-reference`. An unknown one costs a log line and nothing else: the frame loads,
//                and what the attribute was meant to do is just missing. That is how
//                `propagateMouseClicks`, a name guessed off the Lua `SetPropagateMouseClicks`, shipped
//                (2026-09-10). Without `wow-reference` (CI, cloud sessions) this rule cannot run, and
//                the check exits 3 rather than 0 once the others pass: a rule that did not run must
//                not read as one that passed.
//   methods      `<OnClick method="Foo"/>` reaches a real function on the element's **own** mixin. A
//                mixin on the parent does not count, and a miss leaves a button that does nothing,
//                with one "Unknown method" line in the log. That shipped once and took someone
//                clicking the button to find.
//   clicks       an element whose own mixin defines OnClick has an `<OnClick>` script and writes out
//                `registerForClicks=`. A missing script leaves the function uncalled, and a button
//                that says nothing gets the left button's release only, so a right click reaches
//                nothing. The headless specs cannot see either, since they never read the XML.
//   anchors      `relativeKey="$parent.X"` does not point at a sibling declared later. Frames are
//                built top down, so the key is still nil when the anchor is read and the anchor is
//                dropped without a word: the frame floats, attached to nothing. Code comments had to
//                warn about it three times (`OverviewTab`, the set-keys toggle, `SelectionCount`),
//                and it still happened twice more in one file of the import batch rows.

const fs = require("fs");
const path = require("path");
const { ourXmlFiles, xmlFilesUnder, tokenize, attr } = require("./lib/xml");
const { filesUnder } = require("./lib/files");
const { addonNames } = require("./lib/addons");

const root = path.join(__dirname, "..");
// **`tags` and `attributes` read the bundled libraries' XML too**: the game loads it like ours, and a
// library file that does not parse is dropped just the same. `methods` and `anchors` stay on ours,
// since those are rules about how we write XML, not about whether it loads.
const read = ({ file, rel }) => {
    const text = fs.readFileSync(file, "utf8");
    return { rel, text, tags: tokenize(text) };
};
const withLibs = ourXmlFiles(root, true).map(read);
const files = withLibs.filter(({ rel }) => !/(^|\/)Libs\//.test(rel));

// **An empty list is not a pass.** Rename a folder and the rules would print zero findings over
// zero files and exit 0, which is the one answer a check must never give.
if (files.length === 0) {
    console.log("Found no XML to check. lib/addons.js found no addon folder with XML in it.");
    process.exit(1);
}

const problems = [];
const summaries = [];
const skipped = [];

// ---------------------------------------------------------------------------------------------------
// tags
// ---------------------------------------------------------------------------------------------------
{
    for (const { rel, text, tags } of withLibs) {
        const stack = [];
        let bad = null;
        for (const tag of tags) {
            if (tag.selfClosing) continue;
            if (!tag.closing) {
                stack.push(tag);
                continue;
            }
            const open = stack.pop();
            if (!open) {
                bad = `${rel}:${tag.line}: </${tag.name}> closes nothing`;
            } else if (open.name !== tag.name) {
                bad = `${rel}:${tag.line}: </${tag.name}> closes <${open.name}> (line ${open.line})`;
            }
            if (bad) break;
        }
        // **`--` inside a comment is illegal in XML.** Every tag can match and the parser still
        // rejects the whole file as "not well-formed". Writing ` -- ` mid-sentence out of Lua habit
        // walks straight into it, which is how it first got here.
        if (!bad) {
            const COMMENT = /<!--([\s\S]*?)-->/g;
            let c;
            while ((c = COMMENT.exec(text))) {
                if (c[1].includes("--")) {
                    const line = text.slice(0, c.index).split("\n").length;
                    bad = `${rel}:${line}: a comment holds \`--\`, which XML does not allow; the whole file fails to load`;
                    break;
                }
            }
        }
        if (!bad && stack.length > 0) {
            bad = `${rel}: ${stack.length} tags never closed - ${stack.map((t) => `<${t.name}> (line ${t.line})`).join(", ")}`;
        }
        if (bad) problems.push(`tags: ${bad}`);
    }
    summaries.push(`tags: ${withLibs.length} files`);
}

// ---------------------------------------------------------------------------------------------------
// attributes
// ---------------------------------------------------------------------------------------------------
{
    // Mainline only: what we ship goes there, and a name that exists in one client and not the other
    // is still a name we must not write.
    const reference = path.join(require("./lib/reference"), "wow-ui-source", "mainline");
    if (!fs.existsSync(reference)) {
        skipped.push(`attributes: ${reference} not found, so attribute names were not checked (npm run ui-source)`);
    } else {
        const known = new Set();
        for (const file of xmlFilesUnder(reference, true)) {
            for (const tag of tokenize(fs.readFileSync(file, "utf8"))) {
                for (const a of tag.attrs) known.add(a.name);
            }
        }
        let counted = 0;
        for (const { rel, tags } of withLibs) {
            for (const tag of tags) {
                for (const a of tag.attrs) {
                    counted += 1;
                    if (!known.has(a.name)) {
                        problems.push(`attributes: ${rel}:${a.line}: the client knows no XML attribute named ${a.name}`);
                    }
                }
            }
        }
        summaries.push(`attributes: ${counted} attributes`);
    }
}

// ---------------------------------------------------------------------------------------------------
// methods
// ---------------------------------------------------------------------------------------------------
{
    // Mixins we cannot verify, since their definitions are not ours to read: only "the element has
    // a mixin at all" is asked of them, and writing one here leaves "this one is unverified" visible.
    // When adding one, leave a line saying whose it is.
    const EXTERNAL_MIXINS = {
        // Blizzard's (`Blizzard_HelpPlate.lua`). The balloon of our help plate wears it whole, the way their
        // `HelpPlateTooltip` does; `DebindUI/Frames/HelpPlate.lua` says why the frame is ours.
        HelpPlateTooltipMixin: true,
        // Blizzard's (`Blizzard_SettingControls.lua`). What a row of the client's settings window shows its
        // tooltip with; the rows of our settings screen wear it (`DebindUI/Frames/Settings.xml`).
        DefaultTooltipMixin: true,
    };

    const methodsByMixin = {};
    for (const dir of addonNames(root)) {
        for (const file of filesUnder(path.join(root, dir), ".lua", true)) {
            const re = /function\s+([A-Za-z_][\w]*)\s*[:.]\s*([A-Za-z_][\w]*)\s*\(/g;
            const text = fs.readFileSync(file, "utf8");
            let m;
            while ((m = re.exec(text))) {
                (methodsByMixin[m[1]] = methodsByMixin[m[1]] || new Set()).add(m[2]);
            }
        }
    }

    // The mixin and inherits of every named template, all collected first, since following
    // `inherits` upward can land in any file.
    const templates = {};
    for (const { tags } of files) {
        for (const tag of tags) {
            const name = !tag.closing && attr(tag, "name");
            if (name) templates[name] = { mixin: attr(tag, "mixin"), inherits: attr(tag, "inherits") };
        }
    }

    /** Every mixin an element carries. `inherits` is followed through our own templates only: a
     *  Blizzard one has no definition here, which counts as no mixin unless EXTERNAL_MIXINS says. */
    function resolveMixins(mixinAttr, inheritsAttr, seen = new Set()) {
        const out = [];
        if (mixinAttr) {
            for (const name of mixinAttr.split(",")) out.push(name.trim());
        }
        for (const parentName of (inheritsAttr || "").split(",")) {
            const key = parentName.trim();
            if (!key || seen.has(key)) continue;
            seen.add(key);
            const parent = templates[key];
            if (parent) out.push(...resolveMixins(parent.mixin, parent.inherits, seen));
        }
        return out;
    }

    // Counted where a lookup actually happens, so a walk that stopped checking cannot report a
    // healthy number. A re-count of `method="` over the files could not see that, and it also
    // counted a commented-out one the walk rightly skips.
    let resolved = 0;
    for (const { rel, tags } of files) {
        // The open elements. Under `<Scripts>`, the element just outside it is the one whose mixin
        // the method is looked up on.
        const stack = [];
        for (const tag of tags) {
            if (tag.closing) {
                stack.pop();
                continue;
            }
            if (!/^On[A-Z]/.test(tag.name)) {
                if (!tag.selfClosing) {
                    stack.push({ name: tag.name, mixin: attr(tag, "mixin"), inherits: attr(tag, "inherits") });
                }
                continue;
            }

            // A script element such as `<OnClick .../>`. **Read the owner before pushing, and push
            // whenever this one has a body.** `<OnLoad>body</OnLoad>` is a pair like any other: left
            // off the stack while its close still pops, every element after it sits one rung too low,
            // the stack underflows, and every later `method=` in the file is skipped without a word.
            const method = attr(tag, "method");
            const owner = stack[stack.length - 2];
            if (!tag.selfClosing) stack.push({ name: tag.name });
            if (!method || !owner) continue;
            resolved += 1;

            const mixins = resolveMixins(owner.mixin, owner.inherits);
            if (mixins.length === 0) {
                problems.push(
                    `methods: ${rel}:${tag.line}: <${tag.name} method="${method}"/>, and <${owner.name}> has no mixin.\n` +
                    `    method= looks only on the element's own mixin; the parent's methods are not seen.\n` +
                    `    Attach it with SetScript in Lua, or give this element a mixin=.`);
                continue;
            }
            if (!mixins.some((name) => methodsByMixin[name] || EXTERNAL_MIXINS[name])) {
                problems.push(
                    `methods: ${rel}:${tag.line}: no Lua defines <${owner.name}>'s mixins (${mixins.join(", ")}).\n` +
                    `    If they are not ours, name them in EXTERNAL_MIXINS in tools/check-xml.js.`);
                continue;
            }
            const found = mixins.some((name) =>
                EXTERNAL_MIXINS[name] || (methodsByMixin[name] && methodsByMixin[name].has(method)));
            if (!found) {
                problems.push(
                    `methods: ${rel}:${tag.line}: <${tag.name} method="${method}"/>, and ${mixins.join(", ")} has no such function.\n` +
                    `    The game prints "Unknown method" at load and attaches no script.`);
            }
        }
    }
    summaries.push(`methods: ${resolved} method= lookups`);

    // clicks: an element whose own mixin defines OnClick wires it, and says which buttons reach it.
    // Which buttons the Lua tests cannot be read off it, so the attribute is required written out and
    // the choice stands in the XML. Counted where an element is checked.
    let clickElements = 0;
    const takesClicks = (mixinAttr) =>
        (mixinAttr || "").split(",").some((name) => methodsByMixin[name.trim()] && methodsByMixin[name.trim()].has("OnClick"));
    for (const { rel, tags } of files) {
        const stack = [];
        const check = (el) => {
            if (!el.takesClicks) return;
            clickElements += 1;
            if (!el.hasOnClick) {
                problems.push(
                    `clicks: ${rel}:${el.line}: <${el.name}>'s mixin defines OnClick, and the element has no <OnClick> script.\n` +
                    `    Nothing calls it, and no error says so.`);
            }
            if (!el.registerForClicks) {
                problems.push(
                    `clicks: ${rel}:${el.line}: <${el.name}>'s mixin defines OnClick, and the element has no registerForClicks=.\n` +
                    `    A button gets the left button's release alone by default; write which buttons it takes.`);
            }
        };
        for (const tag of tags) {
            if (tag.closing) {
                const el = stack.pop();
                if (el && el.takesClicks) check(el);
                continue;
            }
            if (tag.name === "OnClick") {
                // The open elements end in `<Scripts>`, and the element just outside it owns the script.
                const owner = stack[stack.length - 2];
                if (owner) owner.hasOnClick = true;
            }
            const el = {
                name: tag.name,
                line: tag.line,
                takesClicks: takesClicks(attr(tag, "mixin")),
                registerForClicks: attr(tag, "registerForClicks") !== null,
                hasOnClick: false,
            };
            if (tag.selfClosing) check(el);
            else stack.push(el);
        }
    }
    summaries.push(`clicks: ${clickElements} elements with an OnClick on their mixin`);
}

// ---------------------------------------------------------------------------------------------------
// anchors
// ---------------------------------------------------------------------------------------------------
{
    // **Tags that only group, never frames.** `$parent` does not count them: a texture's parent is the
    // frame holding its `<Layer>`, not the `<Layer>`. Leaving them out once let the very accident this
    // rule was written for pass (an anchor inside `<Layers>` pointing at a key in `<Frames>`): with
    // `<Layer>` taken as the container there were no siblings to compare.
    const WRAPPERS = new Set(["Anchors", "Layers", "Layer", "Frames", "Animations", "Scripts",
        "KeyValues", "Attributes", "ButtonText", "Frame.Attributes"]);

    const frameAbove = (node) => {
        let cur = node && node.parent;
        while (cur && WRAPPERS.has(cur.name)) cur = cur.parent;
        return cur;
    };
    const walk = (node, visit) => {
        visit(node);
        for (const child of node.children) walk(child, visit);
    };

    for (const { rel, tags } of files) {
        // The tree, numbered in document order. Frames are built top down, so "declared earlier" is
        // "comes first in the document", which holds however many wrappers sit in between.
        const doc = { name: "#doc", attrs: [], children: [], parent: null };
        let node = doc;
        let ordinal = 0;
        for (const tag of tags) {
            if (tag.closing) {
                if (node.parent) node = node.parent;
                continue;
            }
            const child = { ...tag, children: [], parent: node, ordinal: ordinal++ };
            node.children.push(child);
            if (!tag.selfClosing) node = child;
        }

        walk(doc, (anchor) => {
            if (anchor.name !== "Anchor") return;
            const key = attr(anchor, "relativeKey");
            if (!key || !key.startsWith("$parent")) return;
            const parts = key.split(".");
            let hops = 0;
            while (parts[hops] === "$parent") hops += 1;
            const wanted = parts[hops];
            if (!wanted) return;

            // The frame owning this anchor, and `hops` frames above it the one that should hold the key.
            const owner = frameAbove(anchor);
            if (!owner) return;
            let container = owner;
            for (let i = 0; i < hops; i += 1) container = frameAbove(container);
            // Out past the document: a parent this file cannot see (a virtual template's root, a
            // top-level frame). Not judged.
            if (!container || container.name === "#doc" || !frameAbove(container)) return;

            // The keys hanging off that container, **not inside nested frames**: a `parentKey` there
            // belongs to that frame.
            let declared = null;
            (function collect(n) {
                for (const child of n.children) {
                    if (!declared && attr(child, "parentKey") === wanted) declared = child;
                    if (WRAPPERS.has(child.name)) collect(child);
                }
            })(container);

            // **Not here means not judged.** An inherited template may supply the key, and that is not
            // a question this file can answer. The one thing caught is "here, and later".
            if (!declared || declared.ordinal < owner.ordinal) return;
            const ownerKey = attr(owner, "parentKey") || attr(owner, "name") || owner.name;
            problems.push(`anchors: ${rel}:${anchor.line}: ${ownerKey} anchors to $parent.${wanted}, declared later`
                + ` at line ${declared.line}, so the anchor is dropped without a word`);
        });
    }
    summaries.push(`anchors: ${files.length} files`);
}

for (const problem of problems) console.log(problem);
for (const line of summaries) console.log(line);
if (problems.length > 0) {
    // A rule that did not run is said here too: this failure is not a verdict on it.
    for (const line of skipped) console.log(line);
    console.log(`${problems.length} XML problems in ${withLibs.length} files.`);
    process.exit(1);
}
if (skipped.length > 0) {
    // Last, so it is the line the runner shows as the reason.
    console.log(skipped.join("; "));
    process.exit(3);
}
console.log(`All ${withLibs.length} XML files pass every rule.`);
