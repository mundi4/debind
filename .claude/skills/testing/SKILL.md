---
name: testing
description: How to test a change in this WoW addon. Load this before deciding how to verify any code you write or change here - which of the three layers (headless specs, static checks, the in-game kit in !!DebindBench) can actually catch the mistake, how to write a test in each, which checks to run for which change, and what the checks cannot see. Triggers - writing or changing Lua in Debind/ or !!DebindBench/, adding a secure snippet, touching bindings/solver/profile code, running the checks, being asked whether a change works, or reporting a change as done.
---

Read `devdocs/testing-a-change.md` before choosing how to verify a change.

The short version, so you know whether you need the full document:

- **Three layers see different things.** The headless specs (`specs`, pure logic), the static checks
  (`static`, `lint`, `snippets`, which includes the snippet golden), and `/debbench test` (in the
  game, the only layer that sees the restricted environment). Pick the cheapest layer that could
  catch the mistake you are capable of making here. The kit takes a case only where nobody would
  notice the break by using the addon and no spec can see it.
- **Passing checks are not "it works."** They cannot see the game.
- **Failures in the secure layer are quiet.** A snippet that fails to compile does not error - it
  never attaches, and one key stops working.

The full document covers how to add a headless spec, the two golden rules for probes, the in-game
kit's API (`WaitUntil`, `AddTeardown`, `SetMockState`, `CreateTestUnitFrame`,
`EvalClickTimeKey`/`LastWinner`),
when a case has to wait, and the rules that came from real failures.

## Which checks to run

`npm run check -- <name> [<name>...]` runs exactly the checks named, every one of them however many
fail, and ends with one summary line. **No name is an error**: you are the one who knows what the
change touched, so you choose. Names are grouped by cost: `static` is about a second, `specs` about
ten, and the slow specs are the ones worth skipping.

| Change | Names |
|---|---|
| Anything but `.md` files | `static` |
| Lua code | add `lint` |
| Text in `Debind/Locales/*.lua` only | `static` (it compiles the file and compares the locales; lint adds nothing for text) |
| A snippet body, `Snippets.lua`, or a constant that gets baked in | add `snippets`, `specs` |
| `EVAL_SNIPPET`, `STATE_EVAL_EXPRESSIONS`, `MEASURED_BY` | add `snippets`, `specs`, `judgment` |
| `Judgment.lua`, `Rebuild/JudgeLoop.lua` | add `judgment`, `specs` |
| `Solver.lua` | add `solver`, `specs` |
| Any other Lua the specs load (`Debind/`, `DebindStorage/`, `!!DebindBench/`), or anything under `tests/` | add `specs` |
| An addon's TOC, or the `<Script>`/`<Include>` lists of an XML it loads | add `specs` (the spec runner loads every addon by its TOC, `tests/toc.lua`, so what moves there moves what the specs load, and nothing else reads them) |
| A checker under `tools/` | add the name that runs it (`tools/check.js` lists which part is which script); for `tools/lib/`, every name whose scripts use that file |
| Comments only | `static`. **A comment inside a snippet body is not "comments only"**: add `snippets`. Whether a comment sits inside a body is that check's to decide, not the eye's |
| `docs/ingamehelp/**` (`.md`, but the Lua generated from it ships) | `npm run help`, then `static`; the `help-pages` skill covers the rest |
| A new file or folder at the repo root, or `.pkgmeta` | `static` (a root entry `.pkgmeta` does not account for ships to every user) |
| Other `.md` only, none of them new at the repo root | nothing |
| Cutting a release | `--release` (every name, `templates` included, which needs the network; a skipped `templates` fails it) |
| Every check but `templates` | `--all`, which is what CI runs. It runs the specs with every slow one, so `judgment` and `solver` are not named separately |
| A golden moved (`snippets` prints `changed:`; in `specs`, `emit` or `emit/off` says the emission moved) and the change was meant | `npm run goldens`, then read the diff of every file it lists |
| Performance of `Solver.lua`, the rebuild, the tail-key loop | `lua5.1 tests/run.lua --bench` / `--bench-beat`; they report and never fail |

**Read the run as it is printed.** The last line is the verdict: `check: N ok, N FAIL (...), N SKIP
(...)`. A passing check prints one line ending in its count, a failing one prints its whole output
under its line, and the log the summary names holds every check's output. **Look at the counts**: if
you added a snippet, a file or a `method=` and its count did not rise, the check does not see it.
**Do not pipe the run into `grep`, `tail` or `Select-String`**: a pipe loses the exit code, and there
is nothing to filter.

**`SKIP` means a check could not run**, and its line says why: no `wow-reference` for the XML
attribute rule, no network for `templates`. It does not fail the run; say it was skipped when you
report.

To debug one part of `static`, run its script directly (`node tools/check-xml.js`); the names are
listed in `tools/check.js`.
