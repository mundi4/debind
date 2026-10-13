# Choosing which checks run

> 상태: 구현했고 `main`에 병합했다(`b62afff`). 아래는 계획으로 쓴 그대로이고, 구현이 계획과 달라진 곳은 바로 아래
> "Where the implementation departs from this plan"에, 리뷰 세 번과 독립 리뷰 한 번에서 바뀐 것은 이 머리말에 적는다.
> 건너뛴 `templates`는 `--release`에서 실패다. `--all`은 느린 스펙을 이름으로 따로 돌리지 않고 `tests/run.lua --all`로
> 돈다. 스펙 이름의 두 패스만 동시에 돈다. `--release`는 `cutting-a-release.md`에서 태그 전에 돈다. 통과한 줄은 그 검사의
> 개수를 끝에 단다. ASCII 규칙은 "손대는 파일 전부"가 아니라 "새로 넣지 않는다"로 정해졌다(`CLAUDE.md`의 Comments).
> 쓴 세션: `debind-57` (세션 ID `aecb00ec-86ac-42bd-a8f0-a5e8e03f5d9c`).

`npm run check` today is one `&&` chain of 18 npm scripts. Every session runs all of it, or picks
pieces by its own guess. This plan:

- makes the session name the checks it needs, from a short list grouped by cost;
- gives it one place that says which names fit which change;
- makes the output readable by a session that filters it;
- merges the checks that read the same input twice;
- makes every non-`.md` file it touches ASCII only.

## Where the implementation departs from this plan

- **Step 3: `.luacheckrc`'s `exclude_files` stay**, and `.zzz/**` joins them. The runner names the
  folders and never needs them, but `luacheck .` run by hand and an editor reading `.luacheckrc` do:
  without `tests/**` an editor flags every spec.
- **Step 4: `Libs` XML is out of the unified list.** Today's `check-xml.js`, `check-xml-attrs.js` and
  `check-xml-methods.js` read `Debind/Libs/CallbackHandler-1.0/CallbackHandler-1.0.xml` (4 attributes);
  the merged check reads 14 files where they read 15. Blizzard's template count went from 3822 to
  3810: the shared tokenizer skips commented-out declarations, which the old regex counted.
- **Step 5: `check-state-eval.js` is not batched.** It is three `lua5.1` starts and 0.1 s.
  `check-snippets.js` went from 3.8 s (old pair) to 0.27 s.
- **Step 7: `.claude/settings.json` also allows `node tools/check-:*`** (running one part directly)
  and keeps `node tools/luacheck.js`.
- **Step 9 went wider:** `testing-a-change.md` line 405 carried the same `/debbench test` sentence as
  the skill and went too; every code comment, test comment and standing document naming a removed
  `check:<x>` script now names the file. `tests/v3.5.2/` is a frozen copy of an old release and keeps
  its `check:state-eval`. Work documents under `devdocs/working/` (other tracks) still say
  `check:<x>`; they were left alone.

## Decisions, and why

| Decision | Why | Rejected |
|---|---|---|
| **The session names the checks; no argument is an error** | Only the session knows that a `Solver.lua` change touched comments alone. A path-based selector would run the slow solver spec for it (owner, 2026-10-13) | Picking checks from `git diff` automatically |
| **Names follow cost, not topic: 7 names** | Being able to skip a check is worth something only when the check is expensive. 22 names are 22 choices a session can get wrong (owner, 2026-10-13) | One name per check script |
| **The guidance is a section of the `testing` skill** | A skill's text goes into context whole. Guidance printed by the script reaches a session through the same output it filters: past transcripts show `npm run check 2>&1 \| grep -iE ...`, `\| tail -40`, `>/dev/null; echo exit=$?` as the usual forms | A `--help` text in the runner as the main channel |
| **The `testing` skill, not a new one** | Its trigger already covers "reporting a change as done" and "being asked whether a change works"; a second skill on the same trigger splits which one loads | A separate skill |
| **Arguments are names, not situations** | The skill holds the situation -> names mapping. Situations as arguments would put a second copy of it in the script | `--locale-text`, `--snippet-body` and the like |
| **The XML checks become one script with one file list and one tokenizer** | Six scripts read XML, each with its own folder walk and tag regex, and the copies already disagree (table below) | Keeping four XML checks |
| **`list-rows` is removed** | What it guards is cosmetic and visible the first time the list is opened. Its two edits since it was added on 2026-09-30 (`478ebb5`, `da92959`) both only added `NOT_ROWS` exemptions. The convention moves into a comment on `DebindListRowTemplate`, where somebody writing a row looks | Keeping it as a rule of the XML check |
| **No `skill-names` check** | A name in the skill that the runner lacks already fails loudly: `error: no check named <x>`, exit 2. A name in the runner that the skill lacks is rare once checks join groups, and CI's `--all` still runs it | A check holding the skill's table against the runner |
| **The two snippet checks become one; the golden writer is split off** | They read the same bodies and both bake each one. In past sessions they were run together more often than either alone (89 against 64 distinct commands). Checking never writes: `--update` was the most common golden call (204) and it is a writer | Two checks, `--update` as a flag of one |
| **One writer for all three goldens, ending in a per-file `git diff --stat`** | Sessions already chain the three writers, often with `>/dev/null`, so separate writers do not stop a blanket update; they only hide which file moved | Three separate writers |
| **`npm run check:*`, `npm test`, `npm run test:all`, `npm run lint` are removed** | Two ways to run each check (owner, 2026-10-13) | Keeping them as aliases |
| **A check that could not run (exit 3, `SKIP`) does not fail the run**, but always shows in the summary line | Some environments legitimately lack an input (`wow-reference` in CI and cloud sessions) (owner, 2026-10-13) | Failing on `SKIP` |
| **CI runs `--all`; the release workflow runs `--release`** | CI today runs lint, specs and bench only. Packaging a tag is exactly when `templates` belongs, and a failing check should stop a tag (owner, 2026-10-13) | Leaving both workflows as they are |
| **Every non-`.md` file this work touches is ASCII only**, comments and printed messages alike, and so is everything under `tools/` and `tests/run.lua` | Owner, 2026-10-13: Korean only in `.md` files, widened the same day to ASCII only. Printed messages matter for a reason of their own: an English `grep` pattern cannot see a Korean failure line | Removing only Hangul; translating only the comments being edited |
| **The addon folders are found, never listed: a top-level folder, not starting with `.`, holding `<name>/<name>.toc`** | The hard-coded folder lists are what drifted: replacing `DebindDev` with `!!DebindBench` (`3b978c6`) meant editing four of them by hand, namely `BOM_DIRS` in `luacheck.js` and the lists in `check-xml-attrs.js`, `check-xml-anchors.js` and `check-templates.js`. `tools/wow-link.js` already finds addons by this rule. A throwaway addon goes inside `.zzz/`, so it is never top-level and no check reads it (owner, 2026-10-13) | Hard-coded lists; addons whose TOC git tracks |
| **A `pkgmeta` part fails when a top-level entry is in neither `move-folders` nor `ignore`, and the release workflow runs the checks before the packager** | The packager ships everything at the root inside `Debind/` unless `ignore` says otherwise, and it has no "ship only these" list. Today the only guard is the comment at `.pkgmeta:25-27` asking whoever adds a root entry to remember. A development addon or a root file nobody listed goes into every user's zip without anything going red (owner, 2026-10-13) | Relying on the comment; inspecting the zip after packaging, which is too late because the packager uploads in the same step |
| **An `ascii` rule guards it, over the paths already cleaned** | A violation is invisible unless every diff is read, and sessions write Korean out of habit. The rule cannot cover the whole repo yet (8977 lines, below) | No guard |

## Facts this plan rests on

All as of `3b978c6`.

- **`luacheck.js` exits on the first failure** (`status || syntax || checkNoBOM()`), so the BOM check never
  runs while lint is red. `check` itself is an `&&` chain with the same effect across checks.
- **luacheck's parser accepts 5.2+ syntax whatever `--std` says** (`goto`, `//`, bitwise operators).
  `tools/lib/syntax.lua` already says so for snippet bodies. So the `--only 011` pass over
  `DebindCamelotProbe` and `tests` (`SYNTAX_ONLY_DIRS`) is not a 5.1 syntax check.
- **Nothing outside the game parses `Debind/Locales/*.lua` except luacheck.** The specs do not load
  `Locales/`; `check:locales` and `check:help` read them by regex. A broken `enUS.lua` leaves
  `addon.L` nil and breaks the whole addon.
- **`check-snippets.js` starts `lua5.1` three times per snippet body** (`bakeLive`, then
  `syntaxError` on the raw and on the baked body), each with its own temp directory.
  `check-snippet-golden.js` starts it again once per body, for the same bake. Not yet timed.
- **`check:xml-attrs` exits 0 when `wow-reference` is missing**, so it reads as a pass.
- **CI's luacheck is unpinned** (`BigWigsMods/actions/luacheck` runs `luarocks install luacheck`),
  in both `test.yml` and `build.yml`, while `tools/luacheck.js` pins 1.2.0. Its header says the two
  are kept in step; they cannot be.
- **`luacheck.js` downloads straight onto `tools/bin/luacheck.exe`.** A cut download leaves a broken
  binary that `existsSync` then trusts. A failed spawn (`status === null`) exits 1 without printing
  `run.error`.
- **In check mode, no check writes anything another check reads.** The only writes are
  `check-snippet-golden.js --update`, `tests/run.lua --update-golden` and `npm run help`, none of
  which is a check. `templates` writes its own cache, `lint` its own binary, the `lua5.1` drivers a
  fresh `mkdtemp` directory each. So the order of checks changes no result.
- **The XML readers disagree:**

  | Script | Folders | Tag-name characters | Skips CDATA |
  |---|---|---|---|
  | `check-xml.js` | whole repo, minus dot folders, `node_modules`, `reference` | `[\w.]` | yes |
  | `check-xml-methods.js` | whole repo, its own walk | `[\w.]` | yes |
  | `check-xml-attrs.js` | `Debind`, `DebindStorage`, `!!DebindBench`, `DebindCliqueFake`, `Debounce` | `[\w.]` | yes |
  | `check-xml-anchors.js` | `Debind`, `DebindStorage`, `DebindCliqueFake`, `!!DebindBench` | `[\w.-]` | yes |
  | `check-list-rows.js` | `Debind` | double-quoted values only | no |
  | `check-templates.js` | `Debind`, `DebindStorage`, `DebindCliqueFake`, `!!DebindBench` | `[A-Za-z]\w*` | not read |

- **Non-ASCII in tracked non-`.md` files: 8977 lines, 8204 of them Hangul.** Most are
  comments in `Debind/` and `tests/`. The ones that are legitimately non-ASCII:
  - `Debind/Locales/koKR.lua`, `ruRU.lua` and the non-English files under `Locales/Camelot/`;
  - the `## Notes-koKR:` lines of `Debind.toc`, `Debounce.toc`, `DebindStorage.toc`.

  `enUS.lua`'s string values hold no non-ASCII character; its 134 non-ASCII lines are all comments.
  `Debind.toc` line 7 has an en dash in a credit line that ASCII can carry.
- **`tests/emit-golden.txt` carries Korean comment lines (53-55)** from a snippet body that a rebuild
  emits with its comments. Rewriting that comment in the source moves the emission golden.
- **What the packager does with the root** (`.pkgmeta`): `package-as: Debind` stages the whole
  checkout as `Debind/`. `move-folders` pulls `Debind`, `DebindCliqueFake`, `DebindStorage` and
  `Debounce` out as addons of their own. `ignore` drops `"!!DebindBench"`, `DebindCamelotProbe`, `docs`,
  `devdocs`, `tests`, `tools`, `node_modules`, `CLAUDE.md`, `package.json`, `package-lock.json`,
  `.luacheckrc` and `Debind/DevStamp.lua`. Names starting with `.` are pruned by the packager
  itself. Everything else ships inside `Debind/`: at the root today, `README.md` (on purpose, the
  comment at the top of `.pkgmeta` says why), `CHANGELOG.md` and `LICENSE`. The bench merge
  replaced `DebindDev` with `"!!DebindBench"` in `ignore` by hand.
- **`CLAUDE.md`'s "Individual static checks" line names 9 of the 16 checks.**
- **The `testing` skill's lines 14-15** ("Never report a UI or in-game change as done before someone
  has run `/debbench test`") contradict `CLAUDE.md`'s rules for the kit, which say never to leave
  that run as a task anywhere.
- **`DebindDev` no longer exists.** The in-game kit is `!!DebindBench/Kit/`, linted in full now (its
  extra client globals are a `files["!!DebindBench/Kit"]` block in `.luacheckrc`), and
  `check-kit-files.js` reads it there. The only folder `.luacheckrc` still excludes for the kit's old
  reason is `DebindCamelotProbe/**`.

## The names

| Name | What runs | Group |
|---|---|---|
| `static` | `syntax`, `xml`, `help`, `locales`, `export-fields`, `dbver`, `reload-options`, `menu-ctx`, `kit`, `ascii`, `pkgmeta` (the parts are below) | `--all` |
| `lint` | `node tools/luacheck.js`, config pass only | `--all` |
| `snippets` | `node tools/check-snippets.js` (merged, step 5), `node tools/check-state-eval.js` | `--all` |
| `specs` | `lua5.1 tests/run.lua`, then the same with `--shipped` | `--all` |
| `judgment` | `lua5.1 tests/run.lua --only judgment`, then with `--shipped` | `--all` |
| `solver` | `lua5.1 tests/run.lua --only solver`, then with `--shipped` | `--all` |
| `templates` | `node tools/check-templates.js` | `--release` only |

`--all` is every name except `templates`. `--release` is `--all` plus `templates`.

**The parts of `static`**, each still a script of its own and run directly with `node` when debugging
one:

| Part | Script |
|---|---|
| `syntax` | `tools/check-syntax.js` (new, step 3) |
| `xml` | `tools/check-xml.js` (merged, step 4) |
| `help` | `tools/build-help.js --check` |
| `locales` | `tools/check-locales.js` |
| `export-fields` | `tools/check-export-fields.js` |
| `dbver` | `tools/check-dbver.js` |
| `reload-options` | `tools/check-reload-options.js` |
| `menu-ctx` | `tools/check-menu-ctx.js` |
| `kit` | `tools/check-kit-files.js` |
| `ascii` | `tools/check-ascii.js` (new, step 6) |
| `pkgmeta` | `tools/check-pkgmeta.js` (new, step 6) |

**Not names**, because they are not checks:
- `npm run goldens` rewrites the three goldens (step 5).
- `lua5.1 tests/run.lua --bench` and `--bench-beat` report and never fail.

## Steps

Each step lists what it changes and how it is shown to work. "Seen to fail" means run against the
code before the step, or against a deliberately broken input, and watched going red.

### 0. Time every check once

Each of today's 18 checks is run alone and timed, and the numbers go into this document. The
grouping rests on one assumption: everything in `static` is cheap. A part that turns out slow leaves
`static` for a name of its own, and the reason is written here.

**Measured 2026-10-13 on `3b978c6`**, Windows, each run directly with `node` or `lua5.1` (not through
`npm`), once, in a fresh worktree:

| Check | ms | Note |
|---|---|---|
| `node -e ""` | 37 | node startup alone |
| `npm run` of a trivial script | 369 | so each `npm run` adds about 330 ms of npm startup; today's `check` pays it 19 times |
| `help`, `locales`, `xml`, `export-fields`, `xml-methods`, `xml-anchors`, `list-rows`, `dbver`, `reload-options`, `menu-ctx`, `kit` | 40-87 each | node startup plus a file read |
| `xml-attrs` | 609 | reads all of `wow-reference`'s XML (2890 attributes held against it) |
| `lint` | 1481 | |
| `templates` | 1373 | a fresh download: the new worktree had no cache |
| `snippets` | 2753 | 55 bodies, three `lua5.1` starts each |
| `snippet-golden` | 1055 | the same 55 bodies baked again |
| `state-eval` | 103 | |
| `tests/run.lua` | 3899 | repeated twice more: 3896, 3947 |
| `tests/run.lua --shipped` | 6176 | repeated twice more: 6148, 6100. **About 2.2 s slower than the plain pass, every time** |
| `tests/run.lua --all` | 11203 | so the slow specs add about 7.3 s to one pass |

**The grouping holds.** The `static` parts total about 1.3 s, `xml-attrs` included, which is cheap
enough to run for every change. `snippets` (about 3.9 s with `state-eval`) and `specs` (about 10 s
for both passes) are what is worth skipping, and the slow specs (about 7.3 s per pass) most of all.
The npm startups alone cost today's `check` about 6 s, which the runner removes outright.

**Not this plan's to fix: why `--shipped` costs 2.2 s more.** It is open item 3.

### 1. One exit-code convention, ASCII output

**Convention for every check:** 0 passed, 1 failed, 3 could not run. A passing check prints one line.
A check that could not run prints one line naming **what** could not run and why. For a merged check
whose part could not run, that is the part (`attribute names: wow-reference not found`). The runner
shows that line as the `SKIP` reason.

**Exit 3 is for inputs an environment may legitimately lack, and nothing else:**
- `check-xml-attrs.js`, which becomes the attribute rule of `check-xml.js` in step 4:
  `wow-reference` missing. Today it exits 0.
- `check-templates.js`: the download fails and there is no cache. A stale cache with a failed
  download also exits 3. The cache-age logic is unchanged otherwise.

**Missing `lua5.1` or a missing luacheck binary stays exit 1.** Both are required setup
(`dev-setup.md`), not an absent input. A `SKIP` there would let a run pass with no specs at all.

**Every non-ASCII character goes from `tools/` and `tests/run.lua`**, comments and printed messages
alike. That covers Korean, and also the em dashes, arrows and section signs in English comments,
which become `--`, `->` and `section`.

**A file that a later step rewrites, merges or deletes is cleaned in that step instead**, so no line
is translated only to be thrown away:
- `luacheck.js` and `lib/lua51.js` (step 3);
- `check-xml.js`, `check-xml-attrs.js`, `check-xml-methods.js`, `check-xml-anchors.js` and
  `check-templates.js` (step 4);
- `check-snippets.js`, `check-snippet-golden.js`, `check-state-eval.js`, `lib/snippets.js` and
  `lib/bake.js` (step 5).

Everything else is cleaned here: the rest of `tools/`, the checks that are not checks
(`wow-link.js`, `stamp-*.js`, `fetch-*.js` and the like), and `tests/run.lua`.

Lines with non-ASCII in the checks, by file, as a sense of size:

| File | Lines |
|---|---|
| `tools/check-locales.js` | 58 |
| `tools/check-snippets.js` | 47 |
| `tools/check-snippet-golden.js` | 42 |
| `tools/lib/` (three files) | 49 |
| `tools/check-xml-anchors.js` | 35 |
| `tools/check-templates.js` | 33 |
| `tools/check-xml.js` | 17 |
| `tools/check-export-fields.js` | 12 |
| `tools/check-dbver.js` | 11 |
| `tools/luacheck.js` | 10 |
| `tests/run.lua` | 10 |
| `tools/check-xml-methods.js` | 10 |
| `tools/check-state-eval.js` | 8 |
| `tools/check-reload-options.js` | 6 |
| `tools/check-xml-attrs.js` | 4 |
| `tools/check-menu-ctx.js` | 3 |

The scripts that are not checks hold no non-ASCII line, and neither does `check-kit-files.js`, which
the bench merge rewrote in English.

A comment is rewritten, not transliterated. The **Comments** rules in `CLAUDE.md` apply to each one,
so a comment that only restates the code is deleted rather than translated.

**Shown to work:**
- each check runs green as before;
- `check-xml-attrs.js` with `wow-reference` renamed away exits 3;
- a scan of the files this step cleaned finds no byte above `0x7F`. Step 6 turns that scan into a
  part, by which time steps 3 to 5 have cleaned the rest of `tools/`.

### 2. `tests/run.lua --only <name>[,<name>...]`

- Runs exactly the named specs from `specs`, slow or not, without `--all`.
- An unknown name prints `error: no spec named <x>` and exits 2.
- With `--only`, the "not run (slow, --all runs them)" line is not printed.
- The absent-globals check still runs at the end, as for any run.
- Combines with `--shipped`.

**Shown to work:** `--only judgment` runs one spec; `--only nosuch` exits 2; the full run is
unchanged.

### 3. `syntax`, and `luacheck.js` cut down to lint

**New `tools/lib/addons.js`** holds `addonNames`, moved out of `tools/wow-link.js`, which then
requires it. That makes one definition of "an addon folder" for linking and for every check:
- a top-level folder;
- not starting with `.`;
- holding `<name>/<name>.toc`.

A throwaway addon made inside `.zzz/` is therefore neither linked nor checked. Its own comment says
so, because that is what the rule is for.

**New `tools/check-syntax.js`:**
- Collects every `.lua` under the addon folders and under `tests` and `tools`, skipping `Libs`,
  `bin`, `cache` and dot-directories.
- Checks the BOM first, in JavaScript, and reports each marked file by name with the reason. The
  message from `lua5.1` on a BOM names no reason a reader would connect to a mark.
- Compiles the rest in **one** `lua5.1` process: `tools/lib/syntax.lua` gains a mode that takes a
  file listing paths and reports each compile error. Nothing is run.

**`tools/luacheck.js`:**
- Lints the addon folders and `tools`, named on the command line, instead of `.`. `luacheck .` walks
  dot folders too, which is why `.luacheckrc` excludes `.claude/**`, and it would lint a throwaway
  addon in `.zzz/`. With the folders named, the `.claude/**`, `reference/**`, `node_modules/**` and
  `tests/**` entries of `exclude_files` have nothing left to exclude and go. `DebindCamelotProbe/**`
  stays: it is an addon folder, still walked, and its reason is unchanged. That entry's comment says
  "`tools/luacheck.js` still syntax-checks it", which becomes `check-syntax.js`.
- Drops the `SYNTAX_ONLY_DIRS` pass and `checkNoBOM`, with their comments.
- Downloads to a temporary name and renames on success.
- Prints `run.error` when the spawn fails.
- Exits with luacheck's status.
- Its header no longer claims to match CI's version. After step 8, CI runs this file and so the
  pinned version.

**Shown to work, seen to fail first:** a scratch `DebindCamelotProbe/zz.lua` holding `goto x ::x::` passes
today's `npm run lint` and fails `syntax`. A scratch file with a BOM fails `syntax` with the BOM
message. Both scratch files are deleted afterwards.

### 4. One XML check, and `list-rows` removed

**New `tools/lib/xml.js`** holds two things:
- **The file list:** every `.xml` under the addon folders (`tools/lib/addons.js`, step 3).
- **One tokenizer:**
  - It yields open, close and self-closing tags with their attributes and line numbers.
  - It skips comments, CDATA and `<?...?>`, keeping their newlines so line numbers hold.
  - It accepts single and double quotes.
  - Tag names are `[A-Za-z][\w.-]*`.

**`tools/check-xml.js`** reads each file once and runs four rules over it, reporting per rule:

| Rule | From |
|---|---|
| tags balance | today's `check-xml.js` |
| attribute names are ones the client knows | `check-xml-attrs.js`; reads `wow-reference`; exit 3 when it is missing (step 1) |
| `method=` reaches a function on the element's own mixin | `check-xml-methods.js` |
| `relativeKey="$parent.X"` does not point at a later sibling | `check-xml-anchors.js` |

`check-xml-attrs.js`, `check-xml-methods.js` and `check-xml-anchors.js` are deleted. Each rule keeps
its exemption lists (`EXTERNAL_MIXINS` and the like) with their reasons.

**`check-templates.js`** keeps its own script, since it needs the network and runs only under
`--release`. It takes the file list and the tokenizer from `tools/lib/xml.js`.

**Anything newly flagged** once a rule covers the unified file list is fixed in the same step. One
example is attribute names under `DebindCamelotProbe`, which no rule read before. Another is
anchors under `Debounce`.

**`list-rows` is removed:** `tools/check-list-rows.js` is deleted. Its reason goes into a comment on
`DebindListRowTemplate`'s declaration: the background, the hover light and the picked mark are drawn
there and only there, because copies drifted. `layering-the-list-row-templates.md` section 6 is in
`legacy/` and stays as written.

**Shown to work, seen to fail first.** For each rule, the input that fails today's script also fails
the merged one:
- an unclosed tag;
- an attribute name the client does not know;
- a `method=` whose mixin lacks the function;
- an anchor on a later sibling.

The merged script also reports the same counts as today's scripts on the current tree, apart from
what the wider file list adds.

### 5. One snippet check, and one golden writer

**`tools/check-snippets.js` absorbs `check-snippet-golden.js`:**
- It extracts every body once and bakes each once, through **one** `lua5.1` process:
  `tools/lib/bake.lua` and `syntax.lua` take a batch.
- It reports two kinds of verdict, kept apart in the output:
  - **wrong**: a body does not compile, uses syntax 5.1 lacks, or has a comment at the end of a
    line. Always a bug.
  - **changed**: the baked bytes differ from `tools/snippet-golden.txt`. It ends with: if
    intended, run `npm run goldens` and read the diff.
- `check-snippet-golden.js` is deleted, and so is its `--update`.

**New `tools/update-goldens.js`, run as `npm run goldens`:**
- It rewrites `tools/snippet-golden.txt`, `tests/emit-golden.txt` and `tests/emit-shipped-golden.txt`.
  The last two come through `tests/run.lua --update-golden`, without and with `--shipped`; the flag
  stays as the mechanism.
- It runs no check.
- It ends with `git diff --stat` for each of the three files, so a golden that moved without being
  meant to is in front of the reader.

**`check-state-eval.js`** stays a script of its own in the `snippets` group. Its bake goes through the
same batched driver.

**Shown to work:**
- `snippet-golden.txt` does not move by a byte.
- A body broken on purpose fails as **wrong**; a body changed on purpose fails as **changed**; after
  `npm run goldens` it passes and the diff shows exactly that body.
- Step 0's timing for the two old scripts against the new one is written here.

### 6. `ascii`

**New `tools/check-ascii.js`, a part of `static`:**
- It reads `git ls-files`, keeps the paths under its covered list, drops `.md` files and binary
  files, and fails on any byte above `0x7F`, naming file and line.
- **Covered list when this step lands:** `tools/`, `tests/run.lua`, `.luacheckrc`, `package.json`,
  `.claude/settings.json`. Step 6b adds `.pkgmeta`, and step 8 adds `.github/workflows/`, each when
  it cleans that file. The list grows as other folders are cleaned (open item 1), and once the whole
  repo is clean it becomes "everything".
- **Exempt wherever they sit:**
  - `Debind/Locales/` files of a locale other than `enUS`, and their generated help Lua;
  - TOC lines `## Title-xxXX:` and `## Notes-xxXX:`;
  - `Libs/`.

  These carry text in another language by design. The exemption list is in the script, each entry
  with that reason.

**`.luacheckrc`'s seven Korean lines** are rewritten here, since the covered list includes it.

**Shown to work, seen to fail first:** an `e`-acute added to a file in `tools/` fails it, naming the
line. The same character in `koKR.lua` does not.

### 6b. `pkgmeta`

**New `tools/check-pkgmeta.js`, a part of `static`.** It reads `.pkgmeta`'s `ignore` and
`move-folders` sections line by line. A line in either section that it cannot read fails the check
rather than being skipped, since a skipped line is an entry silently treated as absent.

**Forward: every top-level entry is accounted for.**
- The entries come from `git ls-files`, files and folders alike, skipping names that start with `.`.
  Tracked, because CI packages from the checkout: an untracked scratch file at the root never ships,
  so it must not fail the check.
- Each must be one of these, or the check fails naming the entry and pointing at `.pkgmeta`:
  - the source of a `move-folders` line (`Debind/DebindStorage` -> `DebindStorage`);
  - a top-level `ignore` entry;
  - on the check's own list of root files that ship inside `Debind/` on purpose: `README.md`,
    `CHANGELOG.md`, `LICENSE`. Each entry carries its reason, the way `NOT_ROWS` did.

**Backward: no entry outlives what it names.**
- Every `ignore` entry and every `move-folders` source must name a tracked path or a gitignored one
  (`git check-ignore`).
- Gitignored counts because `node_modules` and `Debind/DevStamp.lua` are listed on purpose while git
  never holds them; the comment above `Debind/DevStamp.lua` says why.
- Every name on the check's own ship-on-purpose list must exist.

**`.pkgmeta`'s comment at lines 25-27** ("A development file or folder added at the root belongs on
this list in the same change") gains the check's name, so that a reader of the rule sees what holds
it. Since this step touches `.pkgmeta`, its 19 non-ASCII lines are rewritten here and `.pkgmeta`
joins `ascii`'s covered list.

**Shown to work, seen to fail first:**
- a tracked scratch folder `zzscratch/` at the root fails it, and passes once added to `ignore`;
- an `ignore` entry for a name that does not exist fails it;
- on the current tree it passes.

`!!DebindBench` passes because `ignore` lists it.

**The second layer is step 8:** `build.yml` runs `--release` before `Package and release`, so a tag
whose root holds an unaccounted entry stops before anything reaches the zip, CurseForge or Wago, even
when no session ran `static` for the change.

### 7. The runner, `tools/check.js`

**Arguments:** the names, `--all`, `--release`. No argument, or an unknown one, prints a single line
and exits 2, running nothing:

```
error: no check named, nothing was checked. Names and when to use each: the testing skill.
```

An unknown name says `error: no check named <x>, nothing was checked. ...`. Nothing else is printed.

**Running:**
- Every part of every name is run in the table's order, whatever order the names came in. Each part
  is a direct child process (`node ...`, `lua5.1 ...`), never `npm run`.
- A failure does not stop the run. Order changes no result (Facts), so the fixed order is there only
  so two runs print alike. A check added later that writes something another reads would break that,
  and has to say so in the runner.
- Each child's stdout and stderr go to the same file descriptor, so their order is kept.

**Output, one line per part:**
```
ok    static/syntax       0.3s
SKIP  static/xml          0.2s   attribute names: wow-reference not found
FAIL  static/locales      0.4s
  <the part's full output, indented>
ok    lint                1.1s
check: 2 ok, 1 FAIL (static/locales), 1 SKIP (static/xml). Log: tools/cache/check-<time>.log
```
- A passing part prints only its line. A failing part's whole output follows its line.
- The summary is always the last line.
- Every part's whole output, passing or not, goes to a log under `tools/cache/` (already gitignored).
  The log is named by start time, so two sessions in one worktree do not overwrite each other's. The
  newest 20 are kept.
- Exit code: 1 if any `FAIL`, otherwise 0. A `SKIP` does not fail the run.

**`package.json`:**
- `check` becomes `node tools/check.js`.
- `goldens` is added.
- `test`, `test:all`, `lint` and every `check:*` alias are removed.
- `help` (the writer, not the check), `link`, `stamp*`, `globalstrings`, `ui-source` and the
  `camelot-class-spells:*` scripts stay.

**`.claude/settings.json`:** the `npm run ...` and per-script `node tools/...` allow entries for
checks are replaced by `Bash(npm run check:*)`, `Bash(node tools/check.js:*)` and
`Bash(npm run goldens)`.

**Shown to work, seen to fail first:**
- With a deliberately broken locale line, `npm run check -- static lint` prints
  `FAIL static/locales` followed by its output, still runs the rest, and exits 1. Today's chain
  stops at the first failure.
- No argument exits 2 and runs nothing.
- `--all` runs every name but `templates`.

### 8. CI

**`.github/workflows/test.yml`:**
- The `Luacheck` step and the `Solver tests` step become one step:
  `node tools/check.js --all`. `ubuntu-latest` has node. luacheck now comes from
  `tools/luacheck.js`, pinned, so local and CI run the same version.
- The attribute rule reports `SKIP` there because CI has no `wow-reference`.
- The `Solver benchmark` step stays as it is.

**`.github/workflows/build.yml`:** the `Luacheck` step becomes `node tools/check.js --release`, which
needs `lua5.1`, so it gets the same `apt-get install -y lua5.1` step as `test.yml`. A failing check
stops the tag from packaging. With the network down, `templates` reports `SKIP` and does not.

Both files lose their non-ASCII lines in this step: 9 in `test.yml`, 18 in `build.yml`.
`.github/workflows/` then joins `ascii`'s covered list.

**What `paths-ignore` still hides.** `test.yml` ignores `**.md` and `docs/**`, so a commit touching
only `.claude/skills/testing/SKILL.md` or only `docs/ingamehelp/` does not run CI, and `static/help`
does not run there for it. That gap exists today and this step leaves it alone. The skill says to run
`static` locally for such a change. The same goes for a new `.md` file at the root, which ships
unless `.pkgmeta` lists it. For that one, `build.yml` still stops the tag, since it runs on every
tag regardless of paths.

**Shown to work:** a pushed branch's run shows the runner's summary line, with the attribute rule as
`SKIP`.

### 9. The `testing` skill, `CLAUDE.md`, the documents

**`.claude/skills/testing/SKILL.md`** gets a section, `## Which checks to run`, holding the only copy
of the situation -> names table:

| Change | Names |
|---|---|
| Anything but `.md` files | `static` |
| Lua code | add `lint` |
| Text in `Debind/Locales/*.lua` only | `static` (it holds `syntax` and `locales`; lint adds nothing for text) |
| A snippet body, `Snippets.lua`, or a constant that gets baked in; `EVAL_SNIPPET`, `STATE_EVAL_EXPRESSIONS`, `MEASURED_BY` | add `snippets`, `specs` |
| Pipeline Lua under `Debind/` | add `specs` |
| `Judgment.lua`, `Rebuild/JudgeLoop.lua`, `EVAL_SNIPPET` | add `judgment` |
| `Solver.lua` | add `solver` |
| Comments only | `static`. **A comment inside a snippet body is not "comments only"**: add `snippets`. Whether it is inside a body is the check's to decide, not the eye's |
| `docs/ingamehelp/**` (these are `.md`, and the Lua generated from them ships) | `npm run help`, then `static`; the `help-pages` skill covers the rest |
| Other `.md` only | nothing, **except a new file at the repo root**, which ships unless `.pkgmeta` says otherwise: `static` |
| A new file or folder at the repo root, or `.pkgmeta` | `static` |
| Cutting a release | `--release` |
| `snippets` or `specs` failed as **changed**, and the change was meant | `npm run goldens`, then read the diff of every file it lists |
| Performance of `Solver.lua`, the rebuild, the tail-key loop | `lua5.1 tests/run.lua --bench` / `--bench-beat`; they report and never fail |

Around the table, the section says:
- **How to call it:** `npm run check -- <names>`.
- **How to read it:** the last line is the verdict. On `FAIL`, read the failing part's output above
  it, or the log the summary names, in full. **Do not pipe the run into `grep`, `tail` or
  `Select-String`:** a pipe loses the exit code, and the output is already one line per passing
  part.

The same file:
- Lines 10-15 are rewritten: `npm run check` is no longer one unit, and the sentence about who has
  run `/debbench test` goes.
- The description's trigger list gains "running the checks".

**`tools/check.js`**'s name table carries one comment: a name added here is added to that skill
table in the same change.

**`CLAUDE.md`:**
- The Commands block's `npm test`, `npm run test:all`, `npm run lint` and `npm run check` lines become
  `npm run check -- <names>` and `npm run goldens`. Which names to use is the `testing` skill's
  `Which checks to run`.
- The "Individual static checks" paragraph is deleted.
- "There is no filter flag for a single spec" is deleted.
- The "slow specs run only under `--all`" paragraph is deleted; the table carries its content.
- The `.github/workflows/test.yml` line under Repo conventions ("runs luacheck + specs + bench
  only") is updated.
- **Comments section:** "Write every new comment in English", "Do not bulk-translate the Korean
  ones" and "a comment you are editing anyway gets rewritten whole, in English" are replaced by the
  ASCII rule:
  - every non-`.md` file is ASCII only, comments, strings and printed messages alike;
  - the exempt files are named, with the reason;
  - a line being edited anyway is rewritten whole, in ASCII English;
  - the `ascii` part of `static` holds the paths already cleaned.
- **The `.zzz/` bullet under Repo conventions** gains one line: a throwaway addon goes there. Nothing
  links or checks it, and the packager prunes dot folders (`tools/lib/addons.js`).

**Elsewhere:**
- `devdocs/testing-a-change.md`:
  - the table row and line 13 for `npm run check`;
  - "Run: `npm test`" (line 90) and the section 2 heading (line 94);
  - `--update-golden` for the emission golden (line 71) and `--update` for the snippet golden
    (line 126), which both become `npm run goldens`;
  - `npm run check:kit` (line 226), which becomes `npm run check -- static`.
- `.claude/skills/help-pages/SKILL.md` line 104: `npm run check:help` becomes
  `npm run check -- static`.
- Every other mention of `npm test`, `npm run lint`, `npm run check:<x>`, `--update` or
  `--update-golden` in a standing document is found by search at that point and updated.
  `devdocs/legacy/`, `0-DIARY.md` and `0-DECISION-LOG.md` are history and stay as written.

## Before starting

- **Check `main` against this plan's base (`3b978c6`)** for commits touching `tools/`,
  `tests/run.lua`, `package.json`, `.luacheckrc`, `.pkgmeta`, `.github/`, `.claude/skills/`,
  `CLAUDE.md` or `devdocs/testing-a-change.md`, and bring the Facts up to date before step 0. The
  bench merge was the last such move: it replaced `DebindDev` with `!!DebindBench` and edited
  `luacheck.js`, `tests/run.lua`, `.luacheckrc`, `.pkgmeta`, `CLAUDE.md`, the `testing` skill and
  three XML checks.
- **The work goes in a worktree of its own** made from `main` (`CLAUDE.md`, "Other sessions share
  this tree").
- **Step 0 and every "shown to work" run the checks**, so running them has to be allowed.

## Order

0, then 1 to 9 in order.
- Step 7 needs 1 (exit codes), 2 (`--only`), and 3 to 6, whose scripts it names. It comes after them
  so its table is final when written.
- Step 8 needs 7.
- Step 9 describes what 1 to 8 built.

## Open items, and where each went

1. **The rest of the repo, ASCII.** Not taken up: the owner set the rule as "no change adds
   non-ASCII", so what is already there stays until something has a reason to touch it.
2. **Running every part in parallel.** Not taken up: only the two passes of a spec name run at the
   same time (`tools/check.js` says why those). The rest would save about a second more and turn a
   future cross-check write into a now-and-then failure.
3. **`tests/run.lua --shipped` is about 2.2 s slower than the plain pass.** Moved to
   `need-fixing.md` as 27.
