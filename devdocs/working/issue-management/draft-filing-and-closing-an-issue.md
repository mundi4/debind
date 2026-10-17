> 상태: **초안. 구현 전이다.** 구현하면 이 파일의 본문(아래 `---` 다음)이 상시 문서
> `filing-and-closing-an-issue.md`가 되어 `devdocs/` 최상위로 가고, 이 상태 헤더는 떨어진다.
> 계획은 `tracking-defects-as-issue-files.md`.
>
> 쓴 세션: `debind-13` (세션 ID `session_01VeLHQ6CpspVBwcwaTg34wf`, 클라우드 세션).

---

# Filing and closing an issue

A defect found while doing something else, and anything noticed but not done, is an **issue**: one
file under `devdocs/issues/`. Most of what follows is enforced by the `issue:*` commands and by
`npm run check` (`check:issues`); where a rule here and those disagree, one of them is wrong.

## Layout

```
devdocs/issues/
  open/      0021_some_problem_needed_fixing.md
  closed/    same naming
```

- The leading digits are the issue's number (see Numbers), padded with zeros to at least four.
  The rest of the name is a lowercase snake_case slug that says what the issue is.
- Open or closed is the folder. A search hit shows which without opening the file.
- There is no list file. A `SessionStart` hook prints the open issues into every session, and
  `npm run issues` prints the same for a person.

## Numbers

The number is the number of an issue in a private GitHub repository that all of the owner's
projects share (named in the project's issue settings file). GitHub hands out issue numbers
without repeats, so two sessions, local or cloud, cannot get the same one. The content of the
issue stays in our file; the GitHub issue only holds the number and a record of how it was filed:

- **title**: the slug
- **label**: the project's name
- **body**, nothing that can change later:

  ```
  project: mundi4/debind
  branch: <branch it was filed on>
  base: <main commit that branch started from> (main)
  filed: <date> <session name> <session ID>
  filed as: <one-line summary at filing>
  ```

`filed as` is what it was called when filed. The file's `summary` may be rewritten later; when the
two differ, the file is current. Numbers jump within one project, because the projects share the
sequence, and that sequence will pass 9999 one day: a number is four digits or more, never fixed at
four.

**A number with no file in `open/` or `closed/`** belonged to an issue filed and fixed on one
branch, whose file was deleted (see Closing one), or to a filing that failed halfway (below). The
closed ledger issue with that number is all that is left of it.

## Filing one

Search `open/` and `closed/` for the same defect first. Then:

- **Local session**: `npm run issue:new -- <slug> <session name> <session ID>`. It creates the GitHub
  issue (`gh`), creates `open/<number>_<slug>.md` with the frontmatter below, and prints the path.
- **Cloud session**: the script cannot reach GitHub there. Create the GitHub issue yourself with the
  GitHub tools, exactly as above (attach the numbers repository to the session first), then run
  `npm run issue:new -- <slug> --number <n> <session name> <session ID>` with the number GitHub gave.
  `--number` takes only a number GitHub handed out; never make one up.

If GitHub cannot be reached, nothing is created. Report the defect to the owner in conversation.

`issue:new` checks the slug, and that no file in `open/` or `closed/` already has it, before it
asks GitHub for a number. If writing the file still fails after the GitHub issue exists, the
script closes that issue as not planned with a comment saying why (in a cloud session it prints the
number to close, and you close it). An open ledger issue with no file is never left behind.

**In a cloud session nothing checks the number you pass to `--number`.** Pass the number from the
create call you just made, in the same turn; never one copied from elsewhere. Two files with one
number on two branches are caught only by `check:issues` on the tree that has both, which is the
merge.

Fill in `summary`, `area` and the body with Edit; they are not passed on the command line because
Korean text in a Windows command line is where quoting and encoding go wrong.

```markdown
---
summary: <one line; every session loads it>
area: [<repo-relative paths the defect lives in>]
found: <date> <branch> <main commit the branch started from> <session name> <session ID>
---

**Found:** where, and while doing what.

**Now:** what is wrong, concretely.

**Fix:** the way to fix it, if known.
```

`found` names the branch the issue was filed on, which `issue:close` needs (see Closing one), and
the `main` commit that branch started from (`git merge-base HEAD main`), not a branch commit: once a
squash-merged branch is deleted, its commits are reachable from nowhere.

## Citing one

Cite an issue as `!0021`: `!` and the number exactly as its file name spells it (zero-padded to
four digits, longer when the number is). A citation ends where the digits end, so `!00215` is read
as 215, never as 21; `check:issues` then rejects it as misspelt, because 215 is spelt `!0215`.

- Only in this form, never by file name or path.
- **Write a citation bare, not in backticks.** In a `.md` file, a form inside an inline code span or
  a fenced block is an example, and `check:issues` does not resolve it; that is how this page and
  `CLAUDE.md` can show the form at all.
- Never in `Locales/` or the in-game help pages.
- When the owner says "21번" or `!21` in conversation, that is `devdocs/issues/*/0021_*.md`.

## Closing one

```
npm run issue:close -- <number> fixed|wontfix|moved [<document name>] <session name> <session ID>
```

- **`fixed`, filed on this branch, and not on `main`**: the issue never existed on `main`, so the
  file is deleted. All of these must hold: the branch in `found` is the current branch, a local
  `main` branch exists, the file is not in it (`git cat-file -e main:<path>`), and the script closed
  the GitHub issue itself through `gh`. The last one means only a local session deletes. A cloud
  session's `main` is the snapshot it cloned, and the owner may have merged this very branch into
  the real `main` since; the branch in `found` cannot see that. So a cloud session always moves the
  file to `closed/`. When in doubt the script keeps the file, since a wrong delete is worse than a
  kept file.

  No file that stays may cite a deleted issue: a comment that needs the reason states the reason
  itself. `check:issues` fails on such a citation. A commit message may still cite one, and nothing
  can correct it afterwards; what that number then leads to is the ledger issue, which holds only
  the slug and the `filed as` line, for the owner's eyes only. The Found/Now/Fix text is gone with
  the file. That is the price of not keeping defects that never reached `main`.
- Otherwise the file moves to `closed/` and gets:

  ```markdown
  resolution: fixed | wontfix | moved <document name>
  closed: <date> <session name> <session ID>
  ```

- Either way the GitHub issue is closed too: `fixed` as completed, `wontfix` and `moved` as not
  planned. A deleted issue's record stays on GitHub. In a cloud session the script prints which
  issue to close and how; close it with the GitHub tools.

The local `main`, not `origin/main`: merging into `main` happens locally, and the push may come much
later. `wontfix` and `moved` are kept even when filed on this branch: a `wontfix` defect reaches
`main` still present, and a `moved` one points at a document that does.

A closed GitHub issue records that some session closed it. If that branch never reaches `main`, the
file on `main` is still open, and the file is what is current.

## What `check:issues` fails on

- missing `summary`, `area` or `found`; a `closed/` file without `resolution` or `closed`; an `open/`
  file with `resolution`
- a malformed name, or two files with the same number
- a citation spelt differently from its file name (`!00215`, `!215` for `0215_…`)
- a citation (`!` and four digits or more, not followed by another digit) in a `.md` file or a Lua
  `--` comment that points at no file in `open/` or `closed/`
- a citation anywhere in `Locales/` or the in-game help pages, strings included

Outside those two places it reads only `.md` files and Lua comments, because WoW macro text uses
`!` and a fixture string with `!` before four digits is not a citation. In `.md` files it skips
inline code spans and fenced blocks, which hold examples. `Locales/` and the help pages are read
whole, because a citation there would sit in the text a player reads.

`check:issues` runs as part of `npm run check`, which is run before a change is reported done. CI
does not run it: `test.yml` skips pushes that change only `.md` files or `devdocs/**`, and does not
run `npm run check` at all. A change that only files, closes or cites issues is checked locally or
not at all.
