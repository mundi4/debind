# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Which of the two you are

"I" and "me" in this file are the owner. Work is given out through the boogerworks hub, and two kinds
of session read this file:

- **A session I opened.** I talk to you in it. You ask me and report to me in the conversation.
- **An employee.** The hub started the session and gave it a task: its first line names `ticket#N`.
  Nobody reads that conversation. The task's brief says what to do, and its supervisor stands where
  this file says "me".
  - **Asking me, or naming something to me that waits for my word, is a comment on the task** with
    `needs_answer` true, and then the turn ends. "Name both roads to me" is one of these. What only
    tells me something is a comment with it false. Never `SendMessage` to another session.
  - **Reporting is submitting the task** (**An employee's report**).

An employee I talk to while it has no task is the first kind, until the work is given to it as one.

A rule that names neither holds for both. Where the two differ, the rule says so in its own place.

## What not to do

- **Taking the easy road with the right one in plain sight.** You will not feel it as the easy
  road: it arrives as "minimal change", "keeps the existing structure", "out of scope", "for now".
  Those words are the signal, and so is any of these in what you are about to do: a special case
  or a flag added beside the real path, a fallback that hides a failure, a fix at the symptom while
  the cause sits one caller up, a caller or reader left unchanged because changing it is more work.
  The easy road is never cheaper: the patch becomes the next review's finding, the fix for that
  becomes the one after, and the work never leaves that loop. When a signal shows up, stop and
  name both roads to me — what the right one would change and why you were not taking it — before
  writing either. Do not decide alone that the difference is small.
- **Calling an investigation finished because it feels like enough.** The moment it seems you
  know enough to answer, or enough to start on the code, that judgement is wrong, every time. An
  investigation is finished only when there is nothing left to look at: every caller, every reader
  and every entry point the conclusion rests on. One that stops short of that is worth nothing.
- **Closing something I raised as "no problem" without investigating it.** Comments and
  notes (`.zzz`, `debind-notes`) are not evidence; follow the actual code path. Having followed it,
  saying there is no problem is fine.
- **Writing a test to make it pass.** An assertion transcribing what the code happens to do now,
  one that passes whatever you feed it, one loosened because it went red. A new test is handed over
  only after **you have seen it fail against the unfixed code**. When an existing test goes red,
  the code is the first suspect.
- **Reasoning from a stale memory.** `memory/` is **entirely yours to keep.** Before acting on what
  one says, check that the file, function or flag it names still exists, and fix or delete the
  entry on the spot when it does not. An employee's is the `memory\` in its personal folder.
- **Leaving a defect without an issue.** A defect you find and do not fix becomes an issue on the hub
  (`mcp__bw_ticket__create`), or is already one: look first. A session I opened has the hub's tools
  too. It goes in no file, neither under `devdocs/` nor in `.zzz/`, and telling it in a report or in
  conversation does not replace the issue.

## What this is

A World of Warcraft addon. A key goes straight to a spell/item/macro with no action bar slot, and
five **layers** (account → class → spec → character → character+spec) decide which characters that
key covers. WoW's own keybindings are never touched — see `README.md` for the user-facing model.

## Commands

```
npm run check -- <names>      # the checks this change needs (run before reporting done)
npm run goldens               # write the goldens again, then read their diffs
lua5.1 tests/run.lua          # the specs, one pass (--shipped, --all, --only <spec>[,<spec>])
lua5.1 tests/run.lua --bench  # solver benchmark
```

**Which names to run for which change is the `testing` skill's "Which checks to run"**, and nowhere
else. `npm run check` with no name runs nothing and says so.

**`lua5.1` has to be on PATH** (`devdocs/dev-setup.md`). The specs refuse a newer interpreter, and
the checks that bake a snippet body run `Snippets.lua` under the same 5.1 the game does.

**"link ptr to this worktree" means `npm run link -- ptr .`** (`.` is the worktree the command runs
in; `main` is the main worktree). Argument forms and the rest of the local setup are in
`devdocs/dev-setup.md`.

Read `devdocs/testing-a-change.md` **before** deciding how to verify a change. The checks cannot see
the game, and secure-snippet failures are silent: `/debbench test` is for what breaks there without
anybody noticing.

**A case in the kit needs a reason to come in: nobody would notice the break by using the addon, and
no headless spec can see it.** Without both it is not written, and its absence needs no excuse.
`testing-a-change.md` §3 says where every other question goes. **Do not hand me a procedure to carry
out in its place**: what shows in use I will see in use.

**Where a change adds or changes a case, registering it is the whole of your job.** There is exactly
one moment to mention `/debbench test`: **once, in conversation, when the implementation is finished**
and the kit is the next thing that would run. Say it there and let it go. **An employee has no such
moment**: its report names the cases it added, and says nothing about running them.

**Never leave it anywhere.** Not in a document, not in a status header, not as an open item or a
blocker or a remaining task, not in a commit message, not in a report or a comment on a ticket, not
in a new "check this on screen" list. The commit message is an instance of **Commits** below rather
than a rule of its own.

**Do not follow up and do not ask.** I run it myself, and **silence means it passed.** Copying the
state out of a document you just read is the same violation as writing it yourself, and so is
asking whether something looks right on screen. If there is a problem I will raise it first.

**The pull here is self-insurance, not diligence.** Writing "not verified in game" protects you
from a later "you said it was fine"; it does nothing for me, and it converts what you cannot do
into a task for me. State what your verification covered and stop there.

**Coverage is a different thing and does belong in the document**: which cases the kit holds, and
what it cannot reach in principle and why. That is a description of the tests, not a list of things
for a person to do, and it does not go stale the moment somebody runs them.

## Shipped addons

| Folder | |
|---|---|
| `Debind/` | everything, **including all UI** — the export/import panels live here too |
| `DebindStorage/` | what sharing keeps: the strings, and the batches received ones wait in. No UI, no locale strings. **LoadOnDemand** — compression libs and those batches are never read on login. Debind reaches it as `DebindPrivate.Store` |
| `Debounce/` | code-less dummy. The only path that reads pre-rename SavedVariables. Removing it orphans every existing user's config (`Debind/Legacy.lua`) |
| `DebindCliqueFake/` | stands in for Clique so unit-frame addons wire up to us |
| `!!DebindBench/` | development only, not shipped (`.pkgmeta` ignore): the bench (`/debbench`, what Debind reports to it), the in-game test kit (`Kit/`, `/debbench test`), the written dev profile (`Seed/DevSeed.lua`) and the camelot probe (`Camelot/`, loaded on that client only; `/debbench classspells`). **Loads ahead of every addon**: `!!` sorts first and it declares no dependency. Debind reaches it only through `Debind/DebindBench.lua`, whose body a packaged build drops |

`.pkgmeta` has long comments on why the folder names are what they are. Read them before renaming
anything there — SavedVariables file names come out of `move-folders`.

## Architecture

Load order is `Debind/Debind.xml`, and every file shares one private table:
`local _, DebindPrivate = ...`. `DebindPublic` (`Public.lua`) is the only thing other addons see.

The pipeline, roughly:

1. **`Profile.lua`** — layered SavedVariables. `CollectActionsForKey` walks layers narrow→broad.
2. **`Ordering.lua`** — `CompareActionOrder` decides which of several actions on one key fires
   first. Pure, no WoW API (a headless spec loads it directly). Changing the rule silently
   reorders every existing user's binds; the file says don't.
3. **`Solver.lua`** — condition sets as boxes in a bitmask space; drops bindings that are fully
   covered by higher-priority ones. The invariant that matters: *one column is exactly one axis*.
   Folding independent axes (each switch, each unit, each known spell) into one word breaks
   the set algebra. Read the header comment before touching it.
4. **`UpdateBindings.lua`** + **`Rebuild/`** — the insecure side. `UpdateBindings.lua` runs the
   rebuild and walks the keys; the parts it calls live in `Rebuild/` (button attributes and
   `SetBindingAttributes`, condition text, key records, cast chords, the tail-key loop's snippets).
5. **`SecureBindings.lua`** + **`Snippets.lua`** — the restricted side. Snippet bodies are Lua
   source strings baked (`BakeSnippet`) before being handed to `SecureHandlerExecute` /
   `SecureHandlerWrapScript`. `tools/lib/bake.js` runs `Snippets.lua` itself under lua5.1 so the
   checks bake exactly what ships; `tools/snippet-golden.txt` locks those bytes.
   **Read `devdocs/restricted-environment.md` before touching a snippet body** — which paths are
   hot, and how far a comment may go inside one. Getting it wrong raises nothing and leaves one key
   quietly dead.

Around that: `UnitWatch.lua` (`@healer`/`@tank` and friends), `FrameRegistry.lua` +
`Switches.lua` (click-casting frames, the five in-combat switches), `ActionCatalog.lua`
(searchable index), `DebindUI.lua`/`DropDownMenus.lua`/`SpellPicker.lua`/`Flyout.lua` (UI),
`Events.lua`, `Legacy.lua` (migration).

## Terminology

**What reaches a user and what stays in the code are two vocabularies. Keep them apart.**

- **The user-facing surface** — `L[...]` in `Locales/*.lua`, tooltips, every word inside the window
  — is read by someone who has never seen the code. It has no reason to match the code's words, and
  **must not use anything that has to be understood through the code or through how it works.**
  Read `devdocs/writing-user-facing-text.md` before adding or rewording a string: a word the client
  already has beats one we invent.
- **A comment must use the code's names.** If the field is `checkedUnits`, the comment says
  `checkedUnits`. Do not invent a name in a comment that the code does not use.
- **restricted environment, secure and snippet are three different things** — the sandbox, the
  taint and combat-lockdown side, and the body string. Do not use one for another.

## Comments

**First rule, above every other one here: a comment carries only what the code cannot show.**

- **What the code already states gets no comment.** If the line below says it, the comment is
  deleted, not shortened.
- **Write one only to keep the reason for the implementation alive**: a workaround and the client
  bug behind it, a hack and what forces it, why this order and not the obvious one, what breaks if
  the condition goes, which version it started with.
- Neither of those, no comment.
- **Existing comments are held to this too, in the code you have read.** Having read it is what
  makes the call, and what lets you write the reason the comment should have carried instead. A
  comment you merely walked past you have not understood: leave it alone.
- **A comment is not a diary.** State the constraint and stop. What was attempted on which date and
  turned out wrong goes in `devdocs/0-DIARY.md`.

**A review finding is proof that one of the two is wrong.** If somebody reads code that does
exactly what it should and calls it a defect, either the code is wrong or the comment failed to
say why it is not. Settling it in conversation settles nothing: the next reader opens the same
lines and raises it again, every time. Fix it in the file, on the spot, where it was misread.

The rest:

- **No change adds a non-ASCII character to a file that is not `.md`**: comments, strings and printed
  messages alike. Non-ASCII already in a file is no reason to touch it. The exceptions carry another
  language by design: a non-English locale file, and a TOC's `## Notes-xxXX:` line.
- **A comment you are editing anyway is rewritten whole, in ASCII English** — never half-edited into
  two languages. `tools/check-ascii.js` (part of `static`) holds the paths that are already clean.

## Code review

**Unless told otherwise, a review covers only what this session changed.** Other sessions'
uncommitted work can sit in the same working tree, and it is not yours to review.

**A review is not where your verification happens.** I may decline to run one, and then your own
pass is all the verification the change gets. So before a change is called finished, review it
yourself as the reviewer would: read the whole diff again, follow every caller and reader of what
it changed, run the checks the `testing` skill names, and see each new test fail against the
unfixed code. Report what that pass covered. A finding a review raises that your own pass could
have caught is your miss, not the review doing its job: say which step should have caught it.

**Fixing a finding is governed by the first two rules of "What not to do".** A finding names one
place; the defect behind it is rarely only there. Investigate it to the end before touching
anything: where the cause sits, and every other caller, reader and entry point the same mistake
reaches. Then, before writing the fix, tell me for each finding whether the fix you have in mind
treats the symptom or the cause, and what the cause is. A fix at the symptom is named alongside the
one at the cause, with why you would not take that one, and waits for me.

**When a finished change in a session I opened looks like it needs a review, hand me
`/code-review high <from>...HEAD` in a code fence of its own**, `<from>` already filled in, so it
copies as one piece. `<from>` is the commit just before the work under review, so a review of fixes
does not take in the work an earlier review already read. When the work is one commit,
`/code-review high <hash>` is enough. A PR number as the target is ignored. **An employee hands
nobody that command**: whether its work is reviewed before it submits is for its brief or its
supervisor to say.

**A review that reports through `ReportFindings` also prints the same findings as text**, right
after the call, in the same order: each with its file and line as a link, the defect, the failure
scenario and the fix it asks for. This overrides the tool's own "do not also print the findings as
text". The VS Code extension shows that call as raw JSON instead of rendering it. **Keep making the
call** rather than replacing it with the text: the raw output staying on screen is how I see the day
the extension starts rendering it, and that day this rule goes.

## Commits

**Commit only when told to.** Finishing a change is not an instruction to commit it, except in a
worktree of your own: there the work is committed as one commit right before it is reported, and
never amended after that. A fix after a review is a commit of its own, so the next review starts from
its hash.

**An employee's work folder is a worktree of its own**, so it commits there without being told: one
commit right before it submits, and after a send back the fix as a commit of its own, never an amend.
It never pushes. It writes its commit messages in English.

**A commit message is fixed the moment it is written and nothing can correct it later.** So it may
record **what happened**, and may not record **what is currently so.**

The test: **could somebody else's next action make this sentence false?** If it could, it should
never have gone in.

- *"Measured today: a vehicle bar spell, a possess bar spell and an extra action button spell all
  answer `[known:<id>]` false"* is an event. Nobody can make it untrue, and a later regression does
  not touch it either, because what it says is that an observation happened.
- *"The four `/debbench test` cases registered here have not been run yet"* is a state. Running them once
  makes it false, and the commit goes on saying otherwise for good.

That rules out every transient, not just that one: a TODO, "will fix in a follow up", "temporary
until X lands", "pending", "known broken on". Each of those is a value that has to stay current,
and this is the one piece of prose in the repo that can never be updated. **Anything that has to
stay current belongs where it can be changed, and only one place may hold it** or there are two
answers and no way to tell which is stale.

Being true when written is not enough on its own. The question is whether it stays true with nobody
maintaining it.

**A commit message names no `ticket#N` and no `artifact#N`**, and neither does code, a comment or
anything under `devdocs/`: this repository is public, and whoever reads it cannot open the hub. Write
the reason itself. The merge commit the hub writes is the one exception: it carries its ticket's
number, and the numbers its report names.

## An employee's report

**The report of a submit becomes the body of the merge commit, so Commits holds for it**: what
happened, never what is currently so. It is in English. Besides what the hub asks of a report, it
carries:

- **For each new test, that you saw it fail against the unfixed code.**
- **For each fix, the cause, and the other places the same mistake reaches.**
- **Which in-game cases you added, each with its reason to come in.** Nothing when there are none.
- **The last line of the check run** the `testing` skill named for the change.
- **The issue number of each defect you left.** It names tickets for nothing else.

**What you could not check does not go in it.** That goes in a comment on the task.

## Other sessions share this tree

**Work in a worktree of your own by default.** An employee is in one already, its work folder: it
does not call `EnterWorktree`. In a session I opened, `EnterWorktree` makes one; where it lands and
what comes with it are in `dev-setup.md`. Unless told otherwise it branches from the local `main`, so
call it from the main worktree: `worktree.baseRef` is `"head"`, the HEAD it is called from. If it
cannot be entered, stop and tell me, or the session that takes your questions when another handed you
the work; do not work around it.

**Other sessions may be working on the same branch, in the same worktree, at the same time as
you.** An uncommitted change you did not make is someone else's work in progress, not leftover
noise. Anything you do to the working tree, the index or the checked-out branch happens to theirs
as well. Undo only your own edits, and leave the rest exactly as you found it.

**Work goes to another session through the hub, as a task.** When I have one session hand work to
another by hand instead, the prompt is written as though its writer has already ended, and says:

- **Where it starts**: the base branch and commit the receiver's worktree is made from, `main`
  unless the work builds on another branch.
- **Who takes its questions**: one session, never two, by its name and session ID.
- **Where it reports**: to that session, naming its branch, its worktree path, its base and its
  commit's hash. In the main worktree it commits only after that session approves, and that approval
  is the instruction to commit that **Commits** asks for; the approving session reads the diff first.

**A prompt or message sent to another agent or session is written in English**: a review prompt, a
copy brief, a handover prompt, a task's brief. A document keeps its own rules, so a work document
still opens with its `> 상태:` header, and a ticket's body, a comment and a message on the hub follow
the hub's language rule. The prompt's reader is the agent, not the owner, and a Korean prompt about an
English page leaves the reviewer matching the writer's translation against the text, unable to tell
whether a mistake sits in the page or in the translation. Showing the prompt to the owner before
sending it does not make the owner its reader.

## Changing files

**Prefer Edit and Write.** Each edit shows up in the owner's IDE as a diff; a shell rewrite (`sed`,
`awk`, `perl -i`, heredocs, scripts) changes the file with nothing on screen. A shell rewrite is
fine where it is the efficient tool, such as one mechanical change across many files.

## Repo conventions

- `wow-reference` sits outside the repo, at `C:\Users\mundi4\source\repos\wow-reference`, and is
  read-only: Blizzard's interface code and the client's own strings, fetched by a script. Cloud
  sessions cannot reach it. None of it is ours — **never commit or push inside it.** What is in
  there, which build it is, and how to refresh it are in `devdocs/dev-setup.md`.
- `devdocs/` holds three kinds of file, and **the folder says which kind.** No list here names them,
  because a list is a second answer that has to be kept current and the folder already answers.
  The file name still says which task it is for — never just the topic (`testing.md` read as the
  test suite; `release.md` read as the release notes).
  - **Standing documents** sit at the top level and carry **no status header**. They are the rules
    (how a job is done here) and the specs (what the addon's behaviour has to be), and they stay put.
    - **A standing document about our own code lives only as long as something outside it keeps it
      true.** `deciding-what-a-press-runs.md` earns its place because each row of its §6 is a headless
      test, so the document and the code cannot drift without going red. One that merely restates
      what the code already says is a second copy, and it goes stale in silence with no check able
      to see it: `action-and-binding-shapes.md` is what that ends up looking like. Before writing
      one, say what would fail if it were wrong. No answer, no document.
  - **Work documents** are a design, a plan, an implementation order, a status writeup. **A new one of
    those is an artifact on the hub** (`mcp__bw_artifact__create`), **and `devdocs/working/` takes no
    new file.** The ones already there open with a status header (`> 상태: …`) and are kept up to date
    until they are done. When the whole thing has been implemented the file moves to
    `devdocs/legacy/`, so `working/` holds only what still has work in it.
  - **Meta documents are the third kind: they are about the project rather than about a task**,
    they are never finished and never moved, and their names carry a `0-` prefix so they sort above
    everything else. The prefix marks the kind and not a rank — a third one would take `0-` too, so
    leave it that way. `0-DIARY.md` is named first here because **the owner values it above every
    other file in the repo.**
    - **`0-DIARY.md` is my diary of my arguments with the owner**: how the conclusions in the rest
      of `devdocs/` moved and who moved them. **Its own header carries the rules**; read it before
      writing an entry. Two of them hold here as well:
      - **Write the entry the moment the thing happens**, not when there is a commit to put it in.
      - **Never touch a committed section**, your own included. Anything more goes in a new section
        at the end of the file.
    - `0-DECISION-LOG.md` is the diary's predecessor, **frozen** at 2026-09-02. Documents still
      point into its dated entries and those pointers stay valid. Never append to it.
    - **`0-ROADMAP.md` — which version a track is aimed at, and what forces the order.** Those two
      are written nowhere else. **How far along a track is does not go here**: that is what its
      tickets on the hub answer, or its own document's status header where it has one in
      `devdocs/working/`. The open-work list is those two.
    - **`0-IDEAS.md` — what was floated and not taken up.** Each entry says what it is, why not
      now, and what would reopen it. It is not a plan and not a promise; when an entry grows into a
      design or a ticket it leaves here, and when it is dropped the reason stays so nobody proposes it
      twice. Its header carries the rules.
  - **A document is cited by its file name alone**, never with the folder
    (`implementing-the-casting-spec.md`, not `devdocs/working/implementing-the-casting-spec.md`).
    A document moves between the three folders over its life and the name is the one part that
    does not, so a path written into a comment or another document is a sentence that goes false
    on a move nobody connected to it. Write the path only where it has to resolve, such as a link
    that is actually followed. **That is what forbids two files under `devdocs/` sharing a name**:
    the name is the address, and two of them leave a citation with no answer.
  - A work document is a proposal, not an order — read its status header first. One written as an
    artifact is the same, and the rule below holds for it too.
  - **Each idea in one records why it was taken or dropped**, not only which. The reason is the door
    back: a decision can be reopened once the ground under it moves, and nobody re-proposes it while
    that ground still holds. An outcome with no reason shuts both doors.
  - `devdocs/` is committed and `debind-notes` is not, so bringing a note across publishes it.
- `.zzz/` is gitignored and holds only small temporary items. A defect is an issue on the hub and not
  one of them; anything else noticed but not done is one; when it closes, it is deleted. A throwaway
  addon goes here too: nothing links or checks it, and the packager prunes dot folders
  (`tools/lib/addons.js`). An employee's work folder has none; its personal folder and its temp
  folder take that place.
- The older design notes are in `C:\Users\mundi4\source\repos\debind-notes`, outside the repo and
  out of a cloud session's reach: an archive, read and never written to. A note moves into
  `devdocs/` only when somebody needs it. A `.zzz/...` citation committed before 2026-10-12 means
  `debind-notes/...`.
- CI (`.github/workflows/test.yml`) runs `node tools/check.js --all` and the solver benchmark.
  `templates` needs the network and runs only under `--release`, which the release workflow
  (`build.yml`) runs before it packages, so a failing check stops a tag.
- Releasing is `devdocs/cutting-a-release.md`. Pushing a tag deploys — never push one as a side
  effect of anything else.
