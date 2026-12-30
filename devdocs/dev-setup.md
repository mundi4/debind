# Development setup

Windows, since the game is.

```
npm run stamp:install      # installs the post-checkout hook (see below)
npm run link               # lists WoW clients and worktrees
npm run link -- ptr .      # points _ptr_'s AddOns at this worktree
```

There is no `npm install` step: nothing here has a dependency outside node's own library.

## `lua5.1` on PATH

**The specs and the snippet checks need it, and it has to be 5.1.** The client is 5.1, CI installs
5.1, and what a newer interpreter answers differently lands where nothing else would catch it: a
bare `%f` printed to six places or to one, `2 ^ 2` rendered as `4.0` into bytes `snippet-golden.txt`
locks. `tests/run.lua` refuses anything newer rather than letting that pass quietly. LuaJIT reports
5.1 and is accepted.

Windows has no installer for it. Take the `Tools Executables` zip for 5.1.5 from
[LuaBinaries](https://sourceforge.net/projects/luabinaries/files/5.1.5/), unpack it somewhere under
`%LOCALAPPDATA%\Programs`, and put that folder on the user PATH. The executable is named `lua5.1.exe`
already, which is the name everything here calls. A `lua` 5.4 next to it is harmless.

## `wow-reference` — the client's own code and strings

A folder beside the main worktree, outside the repo, so every worktree reaches the same one and a
cloud session reaches none. The tools find it through
`tools/lib/reference.js`. Read-only, and none of it ours. Two things live there, both fetched by a
script.

```
npm run ui-source             # move every client to its newest build
npm run ui-source -- forever  # move just that one
npm run ui-source -- 12.0.7   # pin mainline to one build
npm run globalstrings         # refresh the client strings
```

`wow-reference/wow-ui-source/` is Blizzard's interface code, one folder per client: `mainline/` and
`forever/`. Each is a junction to the clone or the copy that sits beside `wow-reference`. The mirror calls retail `live`, and these folders are named after the client instead, because
no client is called that.

- **`mainline/` is a shallow clone of `Gethe/wow-ui-source`**, with its push URL deliberately
  broken. Every tag in the mirror is a retail build, so a build number pins it.
- **`forever/` is copied out of the beta client's own export** (`_classic_beta_\BlizzardInterfaceCode`),
  into `wow-ui-source-forever-export` beside `wow-reference`. The mirror's `forever` branch trailed the client: it sat at
  69913 while 70009 was the build that fixed what blocked us. Run `/exportInterfaceFiles code` in that
  client after a patch, then `npm run ui-source -- forever`. `version.txt` is the build the client
  had installed at copy time, and `SOURCE.txt` says when the export was written.

`wow-reference/globalstrings/` is the client's own strings, one file per locale. `writing-user-facing-
text.md` is what they are for: the game's word for a thing beats one the addon invents.

**Which build you are reading varies, and retail is not always behind PTR.** `version.txt` and
`SOURCE.txt` say which one is currently there. Read them before calling anything in there live, or
unreleased.

**Do not read the in-game export folder directly.** It writes files without ever deleting them, so
an export folder accumulates files the client dropped years ago — the one `mainline/` replaced held
678 of them, and a grep cannot tell them from live code. The `forever/` copy leaves those out: one
export writes every file in one pass, so a file more than an hour older than the newest is an earlier
export's.

## Pointing a client at a checkout

`npm run link` swaps the junctions under one client's `Interface\AddOns` so they point into one
worktree. One client and one worktree per run, both named — the other clients keep what they had.

| argument | |
|---|---|
| client | `retail`, `ptr`, `xptr` (with or without underscores), or a full path |
| worktree | `.` for the one you are in, `main` for the main worktree, otherwise the folder name |

The addon list comes from the target worktree — every top-level folder holding a `.toc` of its own
name — so an addon that exists only in that worktree gets linked too. `WOW_ROOT` overrides the
default `C:\Games\World of Warcraft`.

**It removes only junctions that point into a worktree.** A real folder under `AddOns` is reported
and skipped, and a link left over from a worktree that had an addon this one does not is reported
but not removed. Nothing here ever removes a directory recursively: on a junction that would delete
the files it points at rather than the link.

`/reload` picks up a swap — the client re-reads the TOC. No restart.

**Which client you are linked to is part of any in-game result.** `_ptr_` and `_retail_` differ in
runtime behaviour, not only in API surface, and neither is reliably the newer one — see the PTR rule
in [testing-a-change.md](testing-a-change.md) before reading an in-game failure as a bug.

## The dev stamp

A released build shows its version in the window title and the login line, read from the TOC, which
the packager stamps from the tag. A working copy has no version there, so it shows the checkout's
name instead — that is `Debind/DevStamp.lua`, which the `post-checkout` hook and `npm run link`
write. A worktree under `.claude/worktrees/<name>` is stamped `<name>`; any other checkout, an
employee's work folder included, gets its branch, or its tag, or its short sha.

Hooks live outside the working tree and git cannot ship them, which is what `npm run stamp:install`
is for. Run it once per clone; worktrees share the common `.git` and therefore the hook. **A
worktree Claude makes never fires it**: Claude creates it without a checkout and resets into it.
`npm run link` covers that, since it stamps the worktree it links. `npm run stamp` refreshes the
file by hand.

The file is gitignored and its TOC line sits inside a `#@debug@` block, so it reaches neither the
package nor a user. Without the hook there is no file and the label reads `dev`.

## Worktrees

**Claude makes the worktree**: `EnterWorktree` inside a session, or `claude --worktree <name>` from
a shell. It lands in `.claude/worktrees/<name>`, and `<name>` is what `npm run link` calls it.

**`.zzz/` comes in as a symlink to the main worktree's**, through `worktree.symlinkDirectories` in
`.claude/settings.json`. That needs Windows Developer Mode: without it the setting is accepted and
no link appears. Only a top-level path works there; a nested one whose parent the worktree lacks is
skipped without a word.

**A symlink, never a junction.** Removing a worktree, by Claude or by `git worktree remove --force`,
deletes a symlink and leaves what it points at. Through a junction, `git worktree remove --force`
deleted the files on the far side.

### An employee's work folder

An employee of the boogerworks hub works in a git worktree the hub makes, one per employee, outside
the repository: `boogerworks\debind\worktrees\<name>` under the user's home folder, `<name>` being the
employee's. It stays when the employee's task changes, and each task is a branch of its own in it
(`bw/<ticket number>-<two words>`). Every checkout shares the one `.git`, so `git worktree list` shows
them beside Claude's.

**To see an employee's work in the game, link its folder by the employee's name**:

```
npm run link -- ptr <name>
```

It works from any checkout. The folder name is all `link` looks at, so an employee named like another
worktree would get whichever `git worktree list` shows first; give the full path then.

- **The stamp is the branch, not the employee.** The `post-checkout` hook runs here as in any
  worktree, but the hub does not always change the folder in a way that fires it, so `DevStamp.lua`
  can name an older commit or task. `npm run link` writes it again.
- **There is no `.zzz/` in it.** The symlink above comes from Claude's own worktrees only.
- **`wow-reference` is found from it**, since the tools look beside the main worktree
  (`tools/lib/reference.js`).

### Worktrees from before `wow-reference`

**A worktree made before `reference/` moved out to `wow-reference` may still hold one**, with
`reference/wow-ui-source/mainline` and `forever` as junctions into the clone of Blizzard's interface
code and the `forever` copy. Break those junctions before removing that worktree, or the removal
takes the clone and the copy with it.
