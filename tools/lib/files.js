// The two ways a check finds files, kept in one place so they cannot drift apart.
const { execFileSync } = require("child_process");
const fs = require("fs");
const path = require("path");

/**
 * Every file git would put in the next commit: tracked, or not added yet, minus what `.gitignore`
 * names, as `/`-separated paths relative to `root`. A file still in the index but deleted on disk is
 * left out, since it is gone from that commit, and so is anything that is not a file: git lists an
 * untracked repository inside this one as its folder.
 *
 * `-z`, because without it git C-quotes a path holding a byte above 0x7F (`core.quotepath`), and a
 * quoted path names no file: a Korean file name would drop out of every check reading this.
 */
function gitFiles(root) {
    const isFile = (f) => {
        try {
            return fs.statSync(path.join(root, f)).isFile();
        } catch {
            return false;
        }
    };
    return execFileSync("git", ["ls-files", "-z", "--cached", "--others", "--exclude-standard"], { cwd: root, encoding: "utf8" })
        .split("\0")
        .filter(Boolean)
        .filter(isFile);
}

/** Every file ending in `ext` under `dir`, as absolute paths, sorted. Dot folders are skipped, and
 *  `Libs` too unless `withLibs`: in our folders that is other people's code. */
function filesUnder(dir, ext, withLibs = false, out = []) {
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
        if (entry.name.startsWith(".")) continue;
        const full = path.join(dir, entry.name);
        if (entry.isDirectory()) {
            if (withLibs || entry.name !== "Libs") filesUnder(full, ext, withLibs, out);
        } else if (entry.name.toLowerCase().endsWith(ext)) {
            out.push(full);
        }
    }
    return out.sort();
}

module.exports = { gitFiles, filesUnder };
