# How to test a change in this addon

Three layers can fail. They see different things, and none of them sees everything. **Pick the
cheapest layer that could actually catch the mistake you are capable of making here**, and if a
change spans layers, land a check in each.

| | runs | sees | cannot see |
|---|---|---|---|
| `specs` (and the slow `judgment`, `solver`) | headless, no client, **both shapes** | **the whole pipeline** — solving, ordering, derivations, migration, what a rebuild decides, what it emits, which record a press picks, and **what a key ends up bound to** | the sandbox itself, taint, combat lockdown, Blizzard's own registries and state driver, a real frame under a real cursor |
| `static`, `lint`, `snippets` | headless | Lua and XML syntax, lint, locale parity, the shim's client strings against the client's, snippet syntax, **the exact bytes every snippet bakes to** | whether any of it behaves |
| `/debbench test` | in the game | the real restricted environment: snippets compiling, attributes wiring, event ordering | nothing that needs a second player or a real fight |

`npm run check -- <names>` runs the first two, the names the change needs; which those are is the
`testing` skill's "Which checks to run". It does **not** run the third, and it never will.

---

## 1. Headless specs — `tests/`

The cheapest layer, and the only one that runs without the game. Use it for anything that is a
function of its inputs — which, since `going-headless-outside-the-ui.md`, is the whole pipeline.

`tests/run.lua` loads every addon **by its TOC**, in the order the client reads it (`tests/toc.lua`),
under a shim. The rule is not whether a file is UI but **whether the function needs a frame**.
`Flyout.lua` is UI, needs one, and is in anyway — the pipeline asks it for a flyout opener. The TOC
lines a spec loads without are named in `tests/run.lua`, each with its reason: `Public.lua`, for one,
is loaded only for the specs that ask for it (`cliqueFake`). `DebindUI` comes in through
`LoadDebindUI` for the specs of the window, handed the door on `_G` as the game hands it; Blizzard's own
`CallbackRegistryMixin`, `DataProvider` and `EventRegistry` are copies under `tests/blizzard/`. The
locales load as the TOC loads them, so a spec reads the strings an enUS reader reads.

**Those left-out lines are the answer, not this paragraph.** Read `tests/run.lua` before concluding
that something is out of reach.

What stands in for the client is three things:

| | |
|---|---|
| `tests/wow_shim.lua` | the value-returning queries, answered out of `shim.world` — spells, mounts, units, the game's own binding table. A spec puts a world up rather than swapping a function out |
| `tests/wow_frames.lua` | the frame shell, a recorder that keeps **everything** the addon hands to the secure side in order, the override bindings in force, the timer queue, `fireEvent` to deliver a client event, and `runFrame` to run one rendered frame: every `OnUpdate` in the client's order, the state driver manager's with Blizzard's timer |
| `tests/restricted.lua` | the restricted environment. It replays that recording, so the tables the click path reads are the ones the game would have built, and then runs `EVAL_SNIPPET` — which is how "which action does this key fire" has a headless answer at all |

**A global the shim never defined is a failed run, not a quiet nil.** `wow_shim.lua` puts an
`__index` on `_G` that records every read of a name nothing answered, and the runner turns that list
into failures at the end. Reads are not blocked — asking whether a global is there is an ordinary
thing for an addon to do — so what closes a report is either defining the value or writing the name
into `ALLOWED_ABSENT` **with the reason it may be missing**. That exemption list is the whole of the
guarantee; a name added to it without a reason is the hole reopened.

It exists because of one that got through. `SLASH_CAST1` was absent, so `ConvertToMacroText` built
its macro body around a nil, and the spec that looked for the spell name **inside** that body found
it and passed — a body reading `nil Regrowth(Restoration)` certified as correct. What eventually
said so was CI on lua5.1, where `%s` refuses a nil while 5.4 prints it; had the value flowed
anywhere but a `format`, nothing would have said anything. **Two faults, and the assertion was the
worse one** — `find` for a substring passes output that is visibly wrong. Ask for the whole value.

**One name is exempted by its exact spelling for that reason: `SLASH_PETNOSUCHCOMMAND1`.** An
`^SLASH_` prefix would have covered `SLASH_CAST1` as well, which is the miss the mechanism was built
for — a guard shaped so it cannot catch what made it necessary.

**One table is not a recording, and it is the one that moved the boundary.** An override is state —
put on by one rebuild and taken off by the next — so recording the calls could never answer *what is
in force now*. `wow_frames.lua` keeps it: the restricted `SetBindingClick` writes it, a rebuild's
`ClearOverrideBindings` takes its own back off, and `GetBindingAction(key, true)` reads it. That is
the whole of why `tests/boundkey_spec.lua` exists, and why **an old comment saying the game alone
can report a key is not evidence** — check `tests/run.lua` and this table before believing one.

Two of the specs are worth knowing about before adding one:

- **`emit_spec.lua` is the emission golden.** One rebuild against a fixed profile, every string it
  hands to the secure side, held byte for byte against `tests/emit-golden.txt`. It runs twice, as
  `emit` with `giveBackWhenNoActionRuns` on and as `emit/off` with it left at its default, and the
  second is held against `tests/emit-off-golden.txt`. It is a net for
  refactoring and **not a specification**: when the emission is meant to move, run
  `npm run goldens` and read the diff.
- **Every spec gets its own addon and its own client**, loaded and reset a moment before it runs.
  Nothing one leaves behind reaches the next, so the order of the list is readability and nothing
  else — reversing it is a run that has to pass.

`specs` runs the suite **twice**: once as the working tree reads, once as
`lua5.1 tests/run.lua --shipped`, which cuts the `--@debug@` blocks out the way the packager does.
That second pass is the only place the shape a user actually gets is ever run. It emits different
bytes and has its own recordings (`tests/emit-shipped-golden.txt`, `tests/emit-off-shipped-golden.txt`), because `Constants.DEBUG` being
false takes the DEBUG-only lines out of what a rebuild emits and leaves the driver frame unnamed.

**The window is in that pass too**: every Lua file of `DebindUI`, and the doors and the login's
changelog through to the state they leave the window in (`public_spec`, which runs `Main.lua` over
stand-ins for the frames it binds). What no pass runs is what the client alone does: the frames the
XML declares, and `LoadAddOn`. Which folders the packager takes is `tools/check-pkgmeta.js`'s.

`eval_spec` has nothing to run in that pass and says so with the one check that is left: the
click-time eval hooks are **DEBUG-only on purpose**, and the shipped pass asserts they are absent.
A build that shipped them would be handing every user a test entry point on the driver frame.

Add a spec by dropping a file in `tests/` and registering it in the `specs` list in
`tests/run.lua`. A spec is a function taking `DebindPrivate` and returning
`{ passed = n, failures = {...} }`; copy the harness at the top of any existing one.

Run: `npm run check -- specs`, or one spec with `lua5.1 tests/run.lua --only <name>`. It needs
`lua5.1` on PATH and refuses a newer interpreter. The client is 5.1,
and what a newer one answers differently (a bare `%f`, `2 ^ 2` rendered as "4.0") lands in bytes
the goldens lock. LuaJIT reports 5.1 and is accepted.

## 2. Static checks — `static`, `lint`, `snippets`

Most of these are self-explanatory. Three are not.

**`tools/check-snippets.js`** (`snippets`) parses every secure snippet body. Snippets are Lua but they live inside
strings, so `luacheck` cannot see into them, and a body the restricted environment fails to
compile does not raise anything — the snippet simply never attaches, and the symptom is "that one
key stopped working". The checker finds bodies by call name; the list is `CALLS` in
`tools/lib/snippets.js`. **If you pass a body to a function that is not in that list, that snippet
silently leaves every check.** Watch the count.

It also refuses a comment at the end of a line of code, which is the one comment rule that holds in
every body (`restricted-environment.md`). Nothing else could see it: the body still parses, and the
golden below bakes every body — so in one of the many that are **not** baked in the game, the golden
would show the line stripped while the game gets the comment.

**The snippet golden** (`tools/snippet-golden.txt`, held by the same script) records what each body
bakes to and compares on every run. It exists
because the bake is where injection for testing attaches, and the claim that injection costs a
shipped build nothing is not one to verify by eye.

Two rules follow from how probes bake:

- a probe that unwraps to a call — `PROBE.UnitExists(unit)` becomes `UnitExists(unit)` — must move
  the golden **not at all**
- a probe that vanishes in a shipped build leaves the blank line its source line occupied, so the
  golden gains **one blank line per probe** and nothing else

Both of those rest on the bake being line for line: one line of source, one line of body, comments
emptied rather than removed. A diff where the line count moved is a diff where something other than
a probe changed.

Anything beyond that means the live table is changing bodies. If you edited a body deliberately,
`npm run goldens` and read the diff.

**Neither golden is compared as raw bytes on Windows, and that is deliberate.** Both are recordings
of bytes, and `core.autocrlf` rewrites line endings on checkout, so a golden matched only in the
working tree that generated it: a fresh checkout went red on line 1 showing two lines that look
identical. Both are marked `-text` in `.gitattributes` and both strip carriage returns on read,
because the attribute governs what is checked out from here on and a copy already converted stays
converted. If you are writing a third file of this kind, it needs both halves.

**`tools/check-state-eval.js`** (`snippets`) bakes `EVAL_SNIPPET` and holds it against
`Constants.STATE_EVAL_EXPRESSIONS`, which is the form each state has to be measured in. The press
is the only place one is measured, and what the table carries that the snippet cannot show is the
order inside a chain: ask party before raid and the group column stops being a partition
(`Solver.lua`'s header) while the game answers plausibly either way. It was a load-time `assert`
under `Constants.DEBUG` until 2026-08-20, which meant the only thing that ever ran it was logging
in on a development client.

## 3. In-game tests — the kit in `!!DebindBench/Kit/`

Needs `Constants.DEBUG` on. The kit reaches Debind through the bench's bridge (`Bench.debind`), but
the cases call hooks only a DEBUG build carries (`EvalClickTimeKey`, `EvalClickCastFrame`,
`JudgeWatchCheck`, `EmittedRecords`); without them the kit says so once at login and stays off.

**A case needs a reason to come in, and there is one: a change of ours could break it, nobody would
notice by using the addon, and no headless spec can see it.** Write that reason above the case.
Without it the case is not written, and "no kit case" needs no excuse in a report. In doubt, it stays
out.

| What the question is about | Where it goes |
|---|---|
| Anything a headless spec can answer | a spec, if one is worth having; never the kit as well |
| The client alone, none of our code in the path, and we rely on the answer | `Kit/Cases/Client.lua`, marked `oncePerBuild` |
| The client alone, to be learned once | a throwaway addon, deleted when it has answered |
| Our code, broken by a change of ours, unnoticed in use, out of every spec's sight | the kit, every run |
| Anything that shows as soon as the thing is used: a window opens, a button works, a text fits, a look | no test |

A case costs every change after it: it has to be kept true, and it runs only when a person runs it.
So one that fails over itself is first asked whether it belongs here, and only then put right.

**A reason that names something the harness cannot do is not proof that it still cannot.** Read
`tests/run.lua`'s list and `wow_frames.lua` before you believe one: that boundary has moved before
and will move again. And an event handler does run headless, once the login has been fired: everything
but `ADDON_LOADED` and `PLAYER_LOGIN` is registered inside `Events.PLAYER_LOGIN`, so
`frames.fireEvent("PLAYER_LOGIN")` comes before `frames.fireEvent(whatever)`.

```
/debbench test        the list window. Everything a run needs is in it:
                        [Run]                every case
                        [Reload, then run]   [Run] on a freshly logged-in session
/debbench test last   the stored report of the last run
```

**No case crosses a reload.** A session where the kit has run is not one anybody plays on, so
nothing a run leaves behind in the session is put back: a reload is how to start again.
The last report, a run that the session ended under, and the passes kept for the build live in
`DebindBench_testRun`; `/debbench forget testRun` empties it.

### What a run does to the session

**The profile is put aside and nothing else is.** For the length of a run `DebindPrivate.db` is a
profile of the run's own (`Kit.SetIsolated`), empty until a case plants in it and never saved. Every
reader and writer of the profile goes through that table, so a record a test looks up cannot be one
of the tester's, a window opened during a run draws the run's layers, and nothing a run writes,
actions, switches or options, reaches the saved profile. A session that ends while a run is
isolated gives the tester's profile back and settles it before it is saved. `kitisolation_spec`
holds both. Lifting isolation gives the tester's back as a load would, its switch values worked out
again, which is not put right, for the reason above.

**A case's own writes end in `ProfileWritten` (`Kit.Write`), like any other**, so whatever listens
for `OnProfileChanged` meets them. They answer for the whole profile: a case sets things up and does
not say what it touched.

**The game's own binding table is never written to, so a case asserting what a key answers uses a
key nothing else holds.** `GetBindingAction(KEY, true)` answers with everything on the key at once:
the tester's saved binding wherever our override is off, another addon's override where it was set
later at the same priority, and whatever a self or focus chord is left to. Such a case declares the
keys it binds (`keys` on `RegisterTest`, taken from `Kit.TEST_KEYS`), and the runner fails it before
it runs, naming the binding, where anything already answers on one (`Kit.StartCase`). The runner has
emptied the test layer by then; where its rebuild was refused in combat, the case before's binding
still stands, and the failure names it as ours. A case reading a self or focus chord also fails,
once it has bound the key, where one of the chords it reads is held by another binding
(`Kit.CastChordsFree`). The case reads only the keys it declared and the chords found free, through
`Kit.KeyAnswer`, which refuses anything else, and `static` holds every kit file but the harness to
that. It fails rather than skips because a skip goes unseen among the kit's other skips, and a test
key is something the tester can free. What this does not cover is an override another addon puts on
a test key during the case.

**That rule is written in blood.** The kit used to unbind every key at the start of a run and put
them back with `LoadBindings`, on the grounds that nothing writes bindings to disk until somebody
calls `SaveBindings`. `SettingsPanelMixin:OnHide` calls it unconditionally, so tests that
opened that panel and closed it wrote the emptied set over a tester's real one, and the restore
afterwards faithfully read the emptied set back. **A test may not write to any table
that is the game's, and the settings panel is a reminder that closing a window can write one for
you** (2026-09-08).

### Writing one

A case goes in the file under `!!DebindBench/Kit/Cases/` whose topic it shares; a new topic is a
new file, listed in `!!DebindBench.toc` after `Kit/Runner.lua`. The kit's helpers are on `Bench.Kit`,
so a file opens by taking what it uses off it, and takes Debind's own tables in a handler the kit
calls at login: the bench loads before Debind, and Debind's profile is up only after its own
`ADDON_LOADED`.

```lua
local _, Bench = ...
local Kit = Bench.Kit

local DebindPrivate, Constants
Kit.OnDebind(function(private)
    DebindPrivate, Constants = private, private.Constants
end)

local RegisterTest = Kit.RegisterTest
local Pass = Kit.Pass
local Fail = Kit.Fail
```

A helper one file uses stays in that file; one a second file needs moves to `Kit/Harness.lua` and
is put on `Kit`. `tools/check-kit-files.js` (`static`) fails on a file the TOC does not list and on a name taken off
`Kit` that nothing put there. Everything in a case is English, its `description` included.

```lua
-- What change breaks it, why nobody would notice, and why no spec sees it.
RegisterTest("what it checks", {
    description = "One line on what it checks",
    keys = { Kit.TEST_KEYS[1] },
    run = function()
        InsertAction({ type = Constants.SPELL, value = 585, key = Kit.TEST_KEYS[1] })

        -- No wait: a forced rebuild runs its snippets before it returns. See "Waiting" below.
        ApplyBindings()

        local bound = Kit.KeyAnswer(Kit.TEST_KEYS[1])
        if not Kit.IsOurClick(bound) then
            return Fail(format("got %q", bound))
        end
        return Pass(bound)
    end,
})
```

`Pass` and `Fail` take only what the case saw. The runner names the case by its registration and
writes the verdict and the time beside it, in the window and in the report.

**A case about the client alone goes in `Kit/Cases/Client.lua` with `oncePerBuild = true`.** Its answer
moves with the game's build and with nothing of ours, so its pass is kept and the case is not run again
until the build changes. The report writes it as `KEPT`, with when it was asked and what it said, and
the tally counts it apart. A failure, an error and a skip are not kept. No case that goes through our
code may carry the mark, since it would go on reading as passed after a change of ours broke it:
`check-kit-files.js` refuses it in every other file, and what a case in that one calls is for whoever
writes it to see to.

A case there that takes its ids from a table of ours gives `dataStamp` as well, a function answering a
value worked out from those ids. A pass kept under another value is not used, so changing the table
asks again. **Changing the case's own body does not**: run `/debbench forget testRun` after that.

### What the kit gives you

| | |
|---|---|
| `WaitUntil(pred, limit)` | hands the frame back until `pred` answers. **There is no fixed-duration wait** — see "Waiting" below for why, and for the `WaitFor…` helpers built on this |
| `AddTeardown(fn)` | the runner runs it after the test, however the test ended |
| `InsertAction` / `ApplyBindings` / `CleanupActions` | build the bindings the test needs |
| `SetMockState(state, value)` | force a state at the press. `nil` releases it; teardown is registered for you. **`EnableProbes()` first**, because the line that reads the mock is in the body only while probes are on. Unit axes take a suffixed name -- `"<unit>-dead"`, `"<unit>-group"` -- because the value is overridden where the press measures it, and that is per axis. **Life is the axis that needs this**: a test can stand up a friendly unit or an absent one, but not a dead one |
| `CreateTestUnitFrame(unit, frameType)` | a unit frame the test owns, registered through the real path. Returns `nil, reason` if registration was refused |
| `SetFrameUnit` / `HoverEnter` / `HoverLeave` / `GetHoverUnit` | drive and read the hover slot |
| `EnableProbes()` | rebake the snippets with reporting turned on |
| `EvalClickTimeKey(key)` + `WaitForWinner()` | run a click-time key's decision and read which record the snippet picked. `LastWinner()` is the unwaited reader, for when a winner is not what is expected |
| `EvalClickCast(frame, n, mod)` + `WaitForEvalAnswer()` | the same for a unit-frame click. Wait on the **answer**, not on a winner — declining is a legitimate outcome and there is no winner to wait for; then read `LastWinner()` |
| `EvalClickTimeButton(key, button)` + `LastEvalUnit()` | the click-time decision under a button name a self or focus chord carries, and the unit the last press settled on |
| `SetMockModifiedClick(name)` | every press answers `IsModifiedClick(name)` true, as with that cast key held. `EnableProbes()` first |
| `ReadRoleMap(unit)` + `WaitForRoleMap()` | the restricted side's role map: whether it stands at all, the unit's role, how many it holds |
| `ReadSecureState(name)` / `ReadSecureUnit(alias)` | a switch as `States` holds it, an alias as `UnitAliasMap` holds it — asked of the restricted side, not of a mirror |
| `SetRunOption(name, value)` | one option for one case, written to the run's profile and never to the saved one |
| `applies = function() ... end` | asked by the runner just before the test; return `false, why` and it is **skipped with that reason** instead of run |

`applies` exists for a case that can assert nothing where it stands: one on a tester with no cast key
set, one about data only camelot has. A test written to go green anyway is a test that goes green on
the day it should not — so it skips, and the skip says what was missing. **It is asked at run time and
not at load time**, because what it depends on is the character and its settings, and the kit loads
before the login that brings them.

A test that legitimately takes a while — sweeping a cross product drives a rebuild at every point
— raises its own ceiling with `timeout = <seconds>` in the registration. The
runner's 30s default is a guard against a hung coroutine, and raising it for everyone would give
that up for the sake of a few tests.

### Waiting

**Almost nothing here needs a wait, and there is no fixed-duration one left in the kit.** This
section used to say the opposite — that nothing lands in the frame you asked for it, so when in
doubt spend 0.4s — and it was wrong on three of its four counts. `CallMethod` is called rather
than queued, restricted `SetBindingClick` binds the key on the spot, and a forced
`UpdateBindings(kinds, true)` runs its own state pass before it returns. The full map is
[reading-back-what-you-just-set.md](reading-back-what-you-just-set.md); read it before adding a
wait.

What is left waits on a named event and stops the moment it happens, so a passing run pays what it
actually costs rather than a flat sum:

| | waits for |
|---|---|
| `WaitUntil(pred, limit)` | the primitive. Asks `pred` **before** the first yield, so an already-true condition costs nothing |
| `WaitForIdle()` | a **queued** rebuild (`UpdateBindings` with kinds that wait -> next frame), plus one frame for the one that just ran |
| `WaitForWinner()` / `WaitForEvalAnswer()` | a snippet's answer. Already there in practice; the wait is what turns "no answer at all" into a bounded failure |
| `WaitForHoverSlot(filled)` | the hover mirror. Free after `HoverEnter`/`HoverLeave`, which run the real snippets before they return |

Two ways to get this wrong:

- **Do not wait for the thing you are about to assert.** The assertion can then only fail by
  timing out, and where the expected value is also the current one the wait returns instantly and
  proves nothing. `WaitForHoverSlot` asks whether the slot is filled and deliberately not *which*
  unit, for this reason.
- **Waiting can be the weaker test.** The poll refills a wiped hover slot within a tick, so giving
  "does the slot survive a rebuild" any time at all lets it read the recovered value and pass over
  the bug.

**A test that never yields is unaffected** — a coroutine that runs straight through finishes on
its first resume, so a suite of them still completes in one frame.

---

## 4. Rules that came from real failures

**Ask the game, not yourself.** Assert on what the game reports — `GetBindingAction(key, true)`
for what a key is bound to, `GetHoverUnit()` for the hover slot, `LastWinner()` for
which binding the snippet chose. A test that reads back the value it injected proves nothing.

**And ask the restricted side, not its mirror.** `ReadSecureState` / `ReadSecureUnit` go to
`States` and `UnitAliasMap` themselves; `DebindPrivate.Units` is a copy kept up to date by a
report, and a copy that held a value the restricted side had dropped would read as a pass. Hover
has no copy at all any more — `SetUnit` stopped reporting it on 2026-08-22.

**A `Click()` from the kit never runs a secure handler's body.** The kit is addon code, so the
click is tainted, and `CallRestrictedClosure` refuses it ("Cannot call restricted closure from
insecure code"): an `_onclick`, or an `OnClick` wrapped with `SecureHandlerWrapScript`, does
nothing and the assertion reads a feature as broken. A macro's `/click` is secure and does run. What
such a body does with its button is asked headless instead, by running the body through
`restricted.lua` (`clickswitch_spec.lua`). Writing an attribute is different: `_onattributechanged`
does run for a `SetAttribute` from the kit, which is what the switch toggle test stands on.

**Taint is out of the kit's reach.** Tainted secure state shows only as a protected write refused
under a fight's lockdown, and the kit does not run in a fight. That a restricted body ran proves
nothing either way: `OnAttributeChanged` starts secure whoever wrote the attribute. So no case
claims that a path is untainted (the pass `BeatPull.lua` pulls in is the standing example: its
cases in `Kit/Cases/Pull.lua` hold the frame the pass runs in, and say nothing of taint). That is
measured by hand, in a fight, and the measurement is written where the code relies on it.

**Assert the negative too.** Set the condition, check the effect appears; then unset it and check
it goes away. Without the second half the test also passes on something that was true the whole
time.

**Build your own preconditions.** What gets generated depends on the bindings that exist. With
nothing measuring the hover axis, `UPDATE_MOUSEOVER_UNIT` is never registered and
`rebindOnHoverFrame` stays false; with no petbattle binding, that state is resolved by a different
branch. Insert what you need and call `ApplyBindings()` — do not hope for it.

**Verify that setup took.** `RegisterFrame` refuses quietly and remembers the refusal. Left
unchecked, a test drives a frame the addon is not watching, reads an empty slot, and reports it.

**Assert outcomes, not mechanism.** Reaching into how a result was produced — which attributes got
stamped where — ties the test to wiring that is being replaced. Check what the game ended up doing.

**The emission golden is the one deliberate exception, and it is one because it is not a test of
behaviour.** It records the mechanism on purpose: every string a rebuild hands to the secure side,
byte for byte. That is a net for moving code, not a claim that what came out is right, and the two
must not be confused — a spec that wants to know whether a key fires the right action asks
`restricted.lua`, not the golden.

**One condition on one key proves almost nothing.** It answers "does it look at the condition at
all", and every fault worth finding is past that line: a key carrying several records, each naming
several axes, where exactly one has to win. `eval_spec`'s "the press picks the exact record out of
seven" sweeps the full cross product of
four axes over a seven-record key — and they do not write the thirty-six expected winners out by
hand. The record definition is the one source; the actions and the expectations are both derived
from it, because a mistranscribed row reads exactly like a bug in the addon.

Two things such a sweep has to check about itself, or it goes green while measuring nothing: that
**the emitted record count still matches** (an index means nothing once the solver drops one and
shifts the rest) and that **every record won at least once** (a record no combination can reach is
a hole in the sweep, not a pass).

**Cleanup belongs to the runner.** Register it with `AddTeardown`; do not write it at the end of
the test. A test only has to fail early once and everything after it runs against a state nobody
chose.

**A test session is a test session.** Actions really firing, bindings really moving — none of that
is a cost worth bending the design around. Do not avoid pressing a key
because pressing it does something.

**The client you verify in is a PTR build, and it can be the thing that is wrong — until it isn't.**
The two clients differ in runtime behaviour and not only in API surface, and that difference is not
stable across builds. Measured here: `1/0` raised `Division by zero` on the PTR install while
retail, PUC 5.1, LuaJIT and 5.4 all answered `inf` — and by 2026-08-14 the same install answered
`inf` as well. Both halves are the rule. When something in the game looks like a bug in a library or
in our own logic, "because this is a PTR build" belongs in the candidate list; and anything pinned
or worked around because of such a difference has to be **re-measured on a schedule**, because it
expires without telling you. One stack trace read as a rule about the whole platform came within a
step of filing an issue on somebody else's library
([building-export-import.md](legacy/building-export-import.md), the LibSerialize section).

**Passing checks are not "it works".** They cannot see the game. Say what was checked and what was
not.

---

## 5. Where a fault will actually surface

Failures in the secure layer are quiet. A snippet that fails to compile does not error — it never
attaches, and one key stops working. A generated snippet that fails is reported from inside
`RestrictedExecution.lua` against a chunk you cannot open. In DEBUG builds every generated snippet
is compiled with `loadstring` first (`AssertSnippetCompiles`), which says only "this text is Lua"
— but that is the class of fault that is otherwise most expensive to place.

If something in the game behaves as though the addon is loaded and doing nothing, suspect a
snippet that did not attach before suspecting logic.
