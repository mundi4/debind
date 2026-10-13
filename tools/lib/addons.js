// Which folders are addons: a top-level folder, not starting with `.`, holding a `.toc` named after
// it. Read rather than listed, since the set changes; every hand-kept list of these went stale the
// day an addon was added or renamed. `npm run link` and every check that walks our files ask here.
//
// **A throwaway addon belongs inside `.zzz/`.** It is not top-level there, so nothing links it and no
// check reads it, and the packager prunes dot folders, so it never ships.
const fs = require("fs");
const path = require("path");

function addonNames(root) {
    return fs
        .readdirSync(root, { withFileTypes: true })
        .filter((e) => e.isDirectory() && !e.name.startsWith("."))
        .map((e) => e.name)
        .filter((n) => fs.existsSync(path.join(root, n, `${n}.toc`)))
        .sort();
}

module.exports = { addonNames };
