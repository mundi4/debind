# How a unit frame reaches us

Read this before changing anything that picks up or refuses a unit frame: the doors in
`ClickCastTable.lua` and `FrameRegistry.lua`, the header protocol in `SecureBindings.lua`, and the
one blacklist that decides which frames they leave alone.

It describes the code as it stands in the working tree on 2026-09-09, which includes taking every
unit frame with one blacklist (`legacy/taking-every-unit-frame-with-one-blacklist.md`). Everything
said here about somebody else's addon was read out of that addon's own source on 2026-09-08 --
HealBot on 2026-09-09, at version 26.09.07 -- at whatever version is installed on this board, and
none of it is a promise anybody made us.

---

## 1. One funnel, eight doors

Every frame ends up in `DebindPrivate.RegisterFrame` (`FrameRegistry.lua`). Nothing else writes a
row in `ccframes`, and nothing else wraps a frame. **No door asks anything of its own**: the
blacklist is read once, inside the funnel, so what differs between the doors is only how a frame is
found.

| Door | Where | What opens it |
|---|---|---|
| **Table** | `ClickCastTable.lua` | an addon writes `ClickCastFrames[frame] = true` |
| **Our header** | `SecureBindings.lua` (`clickcast_register`) | an addon gives its group header our `ClickCastHeader` and the header registers each child from the restricted environment. The global is ours only while Clique is absent |
| **Clique's header** | `ClickCastTable.AttachCliqueHeader` | the same protocol, run against Clique's header; we read Clique's `export_register` attribute off its own frame. Attached whenever Clique is installed |
| **Name** | `FrameRegistry.TakeNamedFrame` | a frame whose name matches `KNOWN_PACK_FRAMES` passes one of the calls a unit frame makes on its way into somebody's click casting |
| **Header children** | `FrameRegistry.CollectHeaderChildren` | a `SecureGroupHeaderTemplate` header lays out, and its `child<i>` attributes are walked |
| **oUF** | `FrameRegistry.CollectOUFFrames` | any addon declaring `X-oUF` in its TOC has an `objects` list, and its tail is taken on every `PLAYER_ENTERING_WORLD` |
| **Blizzard's own** | `FrameRegistry.UpdateBlizzardFrames`, the `CompactUnitFrame_SetUpFrame` hook | the client's own unit frames and compact frames, behind the seven boxes. The covers in §6 come in here too, as boss frames |
| **HealBot** | `FrameRegistry.AttachPackHooks` | a `hooksecurefunc` on `HealBot_Action_RegisterUnitEvents`, which is that addon's own function, installed at `PLAYER_LOGIN` if the global is there |

The hooks that feed the name door are `SecureHandlerWrapScript`, `SecureHandlerSetFrameRef`,
`RegisterStateDriver`, `RegisterAttributeDriver`, `SecureUnitButton_OnLoad`, `RegisterUnitWatch`
and `UnitFrame_Initialize`. The last three are installed only if the global exists. A pack is free
to skip any single one of them, which is why there are seven.

**The eighth door is a different kind of thing, and is meant to stay the only one of its kind.**
Everything above is either the client's own call or a protocol somebody published; that one is a
function name inside another addon, hooked because HealBot leaves nothing else to reach. What that
costs is under HealBot in §6, and §8 says which layer can see it go wrong.

**Every hook in both files is installed at file scope**, before any profile can be read.

## 2. The blacklist

**Every unit frame is ours.** The reader's only lever is naming one to be left alone, and there are
two lists of names to do it with. Both live under one option, `Options.frameBlacklist`, because one
is keyed by frame type and the other by addon folder name and a folder called `raid` would collide
with the frame type of the same name:

| Box | Written | Read | Absent means |
|---|---|---|---|
| `frameBlacklist.blizzard[category]` | the client's seven windows, one box each | `registerBlizzardFrame` | ours |
| `TakesPackFrames(addon)` | `frameBlacklist.addons[addon]`, one box per installed known pack | asked once inside `RegisterFrame` | ours |
| `TakesOtherAddonFrames()` | `frameBlacklist.other`, the one `Any Other Addon` box | asked in `RegisterFrame` where no pack row covers the name | ours |

**`Any Other Addon` takes every addon we do not know by name**, the ones that hand their frames over
included. It is the last way out for somebody whose unit frames are broken by an addon we have never
seen, and refusing only the frames nobody offered would be a line no tooltip can draw - "offered" is
the Clique API's vocabulary. Blizzard's own are exempt because they are in `blizzardFrames`, which is
what says a frame came through that door; their seven boxes are what takes them out.

Its cell sits beside the two tables rather than inside `addons`, because a name reserved in there is
a name some addon's folder may have.

Both store `false` for "leave alone" and nothing at all for "ours", and both say `REQUIRES_RELOAD`:
which frames get picked up is decided as each one is built, so the values are read once at login
(`InitDB`) and a frame already wired stays wired.

**Both gates read what was stored at login (`OptionAtLogin`), not the stored table.** That is what
makes the promise true in both directions: ticking a box cannot take a wired frame back, and until
this went in, unticking one reached `UpdateBlizzardFrames` through `ApplyOptions` and registered on
the spot under the same tooltip. The rows of `OPTIONS` in `Options.lua` with `after = RELOAD` are the
options read this way, the login snapshot is built from them, and `tools/check-reload-options.js`
goes red if one of them also appears in `ApplyOptions`.

**The pack box is asked in `RegisterFrame` and nowhere else**, so it covers every door at once, the
header door included. A frame whose name matches no row in `KNOWN_PACK_FRAMES` is not any pack's and
there is nothing left that could turn it away.

`CliqueDetected` is asked in exactly two places: whether to load `DebindCliqueFake` (`Public.lua`)
and whether to attach to Clique's table and header (`InitDB`).

## 3. What the funnel does

`RegisterFrame(button, type)`, in order:

1. The pack box. A frame belonging to a pack the reader ticked gets no row at all.
2. `ccframes[button] == false` means we already wrote the frame off; return.
3. An existing row settles it, unless the row's `frameType` is `unknown` or the caller can say
   something the row does not. `unknown` never closes the question, because a frame library
   commonly registers from its styling pass and writes the unit attribute after it.
4. Refusals, each of which writes `false` and is remembered for the session: not protected,
   forbidden, anchoring restricted, no `RegisterForClicks`. A frame of the boss container gets the
   `false` on the restricted side as well, where a frame without a row is one to cover (§6).
5. Combat: the call goes into `FrameQueue` with its arguments, and the first entry of a fight that
   no cover goes on puts one line in chat. The queue drains in arrival order at
   `PLAYER_REGEN_ENABLED`, after the covers have come off. It holds registrations and nothing else.
6. The kind. Being told beats reading: a header child is `group` because its header said so
   (`_headerChildren`), then `KNOWN_PACK_FRAMES` rows that carry a kind, then the frame's `unit`
   attribute, and `player` alone gets a second question off the name. Failing everything, `unknown`.
7. `InitFrame` on the restricted side, `OnEnter` and `OnLeave` wrapped once, the row written, and
   `UpdateRegisteredClicks` for the routing attributes, the `OnClick` wrapper, the edge the frame's
   own action runs on, `AnyUp`/`AnyDown` plus the wheel, and `SetPropagateMouseMotion` down the
   children.

**The edge matters because we have both delivered.** A click we leave to the frame has to run once,
and `SecureUnitButton_OnClick` acts on every edge it is handed. `SettleOwnEdge` writes `ownEdge` on
the row and the click wrapper reads it: a Blizzard frame acts on the release, another addon's on the
edge we last heard it ask for (`OnClicksAskedFor`). It is nil, and both edges go through, for a frame
whose handler picks an edge itself (`SecureActionButton_OnClick`), one that asked for both or for a
different edge per mouse button, and one that asked before our files were read.

Wrapping is always **on top of whatever is already there**: `Reassemble` unwraps down to our own
header, puts every wrapper it took back where it was, and lays ours on top, so the other addon's
bodies go on running out of the chain. The one exception is the outermost `OnLeave` body, which the
client stops reaching once we are above it (`Wrapped_OnLeave` clears `_wrapentered` and descends);
the restricted side is handed a copy of that one and our own leave body runs it.
**An unwrap from outside is passed on rather than read.** `SecureHandlerUnwrapScript(frame, script)`
takes the top wrapper and carries no header, so on a frame of ours it takes ours and leaves the one
the caller meant to take standing. `OnForeignUnwrap` calls it once more, which takes their outermost
and is exactly what that call would have done on a frame we were never on, and takes the top back a
tick later. The tick is what lets an engine that unwraps in a loop reach an empty chain.
If another wrap of that frame arrives while our reassembly of it is still
on the stack, somebody is wrapping over us because we wrapped: `StandDown` drops our row for that
frame, puts its clicks back to what was last asked for by anyone but us, and says so once in chat, and
the other addon keeps the frame. Nothing is counted. Clique
unwraps and rewraps every frame it holds on every loading screen, and a count cannot tell that
from a fight; a per-session budget of eight stood us down from every Blizzard frame on the third
loading screen.

**A deregistration arriving from outside means nothing, and there is no `UnregisterFrame`.** Being
ours is the blacklist's answer and not the frame owner's, and the blacklist only changes with a
reload, so nothing can turn "this frame is ours" into "it is not" inside a session. Five ways in
still exist and all five are inert: a `nil` write into our own table, a `nil` write behind a holder,
Clique's `export_unregister`, the header protocol's `clickcast_unregister` (an empty body kept
because a header calls it by name), and `DebindPublic:UnregisterFrame` (an empty function kept for
the same reason).

**`StandDown` is the one thing that takes a row back**, and it is ours to call. It leaves `false` on
both sides, so that no cover goes on a frame we stepped off. `hd` on a row says
the header door wrote it, which is what `hccframes` is the name-keyed shape of.

## 4. The table door, in detail

`ClickCastFrames` is the global every click casting aware unit frame addon writes into. Two shapes
are possible and `AttachClickCastFrames` decides between them on every pass:

- **The name is free**, meaning the global is a plain table, absent, or carries a metatable with no
  `__newindex`. We put our own table there, with `__newindex` registering and `__index` answering
  out of a store kept beside the table. Whatever was in the old table is adopted. Answering reads
  back still matters: an addon takes a frame back with
  `if ClickCastFrames[frame] then ClickCastFrames[frame] = nil end`, and a table that answers nil
  leaves that addon's own bookkeeping on the frame.
- **Somebody is holding it**, meaning a `__newindex` is already there. We do not take the name. We
  wrap that metatable's `__newindex` and nothing else, run the holder's original first, and register
  whatever it was handed. **The holder is not asked what it decided**: every unit frame is ours
  whoever else is standing on it, and `Reassemble` is what makes two engines on one frame safe. What
  is already in that table when we meet it is walked once, for a proxy that files its writes in the
  table itself.
  The rows we were already holding are written into the holder's table once (`HandOver`), because a
  holder builds its store by walking the table it finds and our store is beside the table, not in
  it, so `pairs` shows it nothing.
- **The name is locked** with `__metatable`. We leave it completely alone. The lock is probed with
  `pcall(setmetatable, previous, getmetatable(previous))` rather than recognised by shape, because
  `__metatable` can be set to anything including an ordinary looking table.

When the name is checked: at file scope, at `PLAYER_LOGIN` in the same tick as the event (a holder
that takes the name does it from its own handler for that event), at `PLAYER_ENTERING_WORLD`, at
`PLAYER_REGEN_ENABLED`, and one tick after any foreign `SecureHandlerWrapScript` or
`SecureHandlerUnwrapScript` (`QueueNameCheck`, one check per tick). The last of those is what
shortens the window where a holder puts up its proxy mid session.

## 5. The situations

### 5.1 The addon speaks the Clique protocol and Clique is not installed

`DebindCliqueFake` loads (`Public.lua` opens it only when Clique is absent) and puts up three
things under Clique's names: the `ClickCastUnitTemplate` virtual template, `_G.Clique` answering
`RegisterUnitFrame` / `UnregisterUnitFrame` and exposing `ccframes` and `hccframes`, and
`_G.ClickCastHeader` pointing at our `BindingDriver`. The table door is ours as well
(`ClickCastTable.lua`, which is in `Debind/` and not in the fake).

So all three of the ways an addon can talk to Clique arrive: the table, the `Clique:Register...`
calls, and the header protocol. That last one is the reason `ClickCastHeader` is set at load time
and must not move: an addon decides whether to give its header a `clickcast_header` at the moment
it builds the header.

### 5.2 The addon has Clique support off, or runs its own engine and offers nothing

Nothing is written anywhere, and no protocol is spoken. What reaches us is the three doors nobody
hands a frame through, and the only thing that turns one of their frames away is a pack box:

- the **name** door, if the frame's name matches a `KNOWN_PACK_FRAMES` row and the frame passes one
  of the seven hooked calls;
- the **header children** door, if the frames are children of a real `SecureGroupHeaderTemplate` or
  `SecureGroupPetHeaderTemplate` header;
- the **oUF** door, if the pack ships oUF and declares `X-oUF`.

An addon that matches none of the three is invisible to us, and there is no fourth way. See §7.

### 5.3 The addon holds the Clique name and shows nothing through it

What its `__index` answers no longer matters, because nothing asks it. Two sub cases are left:

- **A proxy with a `__newindex`,** whatever else it carries. We wrap that one metamethod, its
  original runs first, and every write it is handed comes to us as a registration.
- **A proxy locked with `__metatable`.** We never touch it. The table door is closed for that
  session and only the other doors can reach anything.

In both, frames the holder keeps in an upvalue store and never puts in the table are invisible to
`pairs`, so a frame registered into a foreign proxy before we wrapped it is heard only if a later
write reaches it.

### 5.4 Clique is installed

There is no other case: the switch that used to make one is gone.

- `DebindCliqueFake` does not load, so `_G.Clique`, `_G.ClickCastHeader` and
  `ClickCastUnitTemplate` stay Clique's. Our own header door is therefore unreachable, and addons
  wiring a header to `Clique.header` wire it to Clique.
- `GetHoveredUnit` has one shape and reads `States.unitframe`, because every frame Clique holds is
  one we hold too.
- **Blizzard's own frames are ours**, as they always were: Blizzard handed its unit frames to
  nobody, Clique picks them up itself and so do we, and both of us going through `ClickCastFrames`
  on the way is Clique's implementation rather than a door the frame came in by.
- The **table door** attaches to Clique's proxy as a holder, from `InitDB`. Frames written before
  the attach sit in `Clique.ccframes` and nowhere else, and `AttachCliqueHeader` sweeps that list.
- The **Clique header door** replaces ours: `AttachCliqueHeader` hooks `OnAttributeChanged` on
  Clique's header and reads `export_register`, which is how Clique itself gets the registration out
  of the restricted environment, and hands the name to our own `OnClickCastRegister`, so the row is
  the header's and is written a tick later. `export_unregister` is not listened to. Frames already
  in `Clique.hccframes` when we attach are taken then, since that is the window we were not
  listening in.
- The name, header children and oUF doors are open.
- Both engines end up on one frame. We take the top and replay what was above us, so Clique's
  bodies still run. If a fight over the top starts, `StandDown` leaves that frame to Clique: two
  engines on one frame is the intent, not a guarantee.

## 6. Addon by addon

Read on 2026-09-08 from the copies installed on this board.

### Blizzard's own frames

Never handed to anybody. `UpdateBlizzardFrames` registers `PlayerFrame`, `PetFrame`, `TargetFrame`,
`TargetFrameToT`, `FocusFrame`, `FocusFrameToT`, the party member frames and the boss frames; the
`CompactUnitFrame_SetUpFrame` hook picks up compact party, raid and arena frames by name pattern.
Neither asks about Clique, and both are behind the seven boxes only.

**The boss frames of 12.2.0 have no name.** `BossFrameContainer` takes them from a pool, and what says
that a frame is one is `GetParent`, asked under `pcall` (`BossFrameCovers.IsContainerFrame`). They
carry `ignoreCUFNameRequirement` too, so they are asked about first. Everything else that carries it is
skipped, which is the nameplate and the settings preview, because `GetName` raises on them.

**One made during a fight gets a cover** (`BossFrameCovers.lua`). The pool usually makes its first frame
when the first boss appears, which is after the lockdown, and by then nothing can be wrapped. So a
button of ours for each boss the client can show is registered beforehand as a boss frame, and a snippet
makes it a child of the new frame, sized over it, reading its unit off it.

- **Only a frame with no row on the restricted side is covered.** One we registered has a table there,
  one we refused or stepped off has `false`.
- **What wakes the snippet is a unit watch per boss**, and it asks again every tick until each boss there
  is has a frame shown for it. It covers every frame it finds, since the container hands its frames out
  again whenever a boss comes and the new one need not be that boss's.
- **A login or a reload into a fight has them too**: its rebuild is built in `PLAYER_REGEN_DISABLED`,
  ahead of the lockdown.
- **After the fight the covers come off first**, and the frames they were on are registered out of
  `FrameQueue` like any other.
- **No cover is made and no watch runs** on a client without the container, with `useLegacyBossFrames`
  on, with the boss box ticked, or while nothing bound could answer to a boss frame
  (`Rebuild.reachesBossFrames`).
- **The same watches let go of the hover slot** when the frame in it is no longer under the pointer.
  Frames that trade bosses trade places, and a pointer that did not move gets no enter or leave our
  bodies run on.

Nothing of ours calls into the container, its pool or edit mode: that would taint what the client goes on
using in the fight.

### EllesmereUI

Two addons, and they behave differently.

`EllesmereUIRaidFrames` carries a click casting engine of its own with an on and off switch.

- **Engine off.** `CC_RegisterFrame` records the frame as its own and hands it to whoever holds the
  table (`AddFrameToClickCast`, writing `true`). It never installs its proxy in this state, so the
  name is ours and the frames come in through the table door. Deregistration is a real `nil` write,
  which our `__index` makes visible.
- **Engine on.** It installs a proxy over `ClickCastFrames` once (`SetupClickCastFramesHook`) with
  a `__newindex` and an `__index` answering out of its own `registeredFrames`, adopting the old
  table by `pairs`. Its own frames are no longer offered through the table at all, so they reach us
  by the header children door: its group, flat and party headers are real
  `SecureGroupHeaderTemplate` frames. The standalone ones are on the name list already
  (`erfpartyselfbutton`, `erffriendlyboss%d+`, `erfextraframe%d+`), each pinned to `group` because
  their own tokens would read as something else. The `nil` it writes for each frame on the way into
  this state means nothing to us, so the rows from the engine-off state simply stay.
- Note that its adoption walk is `pairs(oldCCF)`, and our table yields nothing to `pairs`. What
  covers this is `HandOver`, which rewrites our rows into the new proxy the first time we meet it.
  Until that pass runs, EUI does not know about frames we were holding.
- With Clique installed its panel greys the engine's switch, but only the switch: `CC_Init` still
  runs the engine and installs the proxy when the saved setting is already on. So a board can
  have EllesmereUI's proxy sitting over Clique's table, which is why Clique is told apart by its
  table and not by being installed.

`EllesmereUIUnitFrames` writes every frame it builds straight into `ClickCastFrames` and holds no
name. The `ellesmereuiunitframes_` row on the name list is the backup path.

### Grid2

Writes `ClickCastFrames[button] = true` for each button it creates (`GridGroupHeaders.lua`), and
where `Clique` exists it also gives its header a `clickcast_header` pointing at `Clique.header` and
spawns its buttons from `ClickCastUnitTemplate` (`GridLayout.lua`). So:

- With Clique absent, both the table door and our header door carry the same frames, and either one
  alone would do.
- With Clique installed, the header protocol goes to Clique and we hear it back through
  `export_register`, while the table writes come through Clique's proxy as the holder.
- Its secure headers are `SecureGroupHeaderTemplate`, so the header children door reaches them too,
  and `grid2layoutheader%d+unitbutton%d+` is on the name list. Its insecure header variants are
  neither, and are covered by the table writes only.
- It calls `Clique:UpdateRegisteredClicks(frame)` when it exists. Our stand in answers that through
  `DebindPublic`, and does nothing on a frame with no row: the reader may have told us to leave
  Grid2's frames alone, and one that gets its row later has both edges put on by its registration.

### VuhDo

Registers nothing unless `IS_CLIQUE_COMPAT_MODE` is set, and that mode also refuses to run when
Clique is not loaded (`VUHDO_initCliqueSupport` prints a warning and returns). With compat mode on
it writes each `Vd<panel>H<button>` frame plus its `Tg` and `Tot` companions into
`ClickCastFrames`, and hands its own secure header a reference to `ClickCastHeader` so it can run
Clique's `setup_onenter` and `setup_onleave` bodies itself.

With compat mode off, which is what most boards run, the table stays empty of VuhDo frames and the
name door is the whole of it: the `^vd%d+h%d+` row, pinned to `group`, matching the panel buttons
and their `Tg` and `Tot` companions. VuhDo calls `RegisterUnitWatch` on its buttons and passes them
through `SetFrameRef` into its own key setup header, and both are hooked.

### Clique

Its own shape, since we now stand next to it: `ClickCastFrames` becomes a `__newindex` only proxy
with no lock; the header is `CliqueHeaderFrame` under `ClickCastHeader`; `clickcast_register`
writes the child into `export_register` and its own `OnAttributeChanged` picks it up into
`hccframes`; Blizzard frames are picked up by writing them into its own table. `export_register`
and the proxy shape are internal to that addon. If either changes, that door goes quiet with
nothing raised, and Clique's frames reach us only through the three doors nobody hands one through.

### HealBot

**Every other door is shut, and none of it is rudeness.** It writes nothing into `ClickCastFrames`
and holds no name; it speaks no header protocol; its buttons hang off `f1..f10_HealBot_Action`,
which are plain `SecureFrameTemplate` frames rather than group headers; it ships no oUF; and it
calls none of the seven functions the name door listens on -- `SecureUnitButtonTemplate` carries no
`OnLoad`, and HealBot's own template replaces it. It runs its own click casting engine and offers
nothing through it, which is §5.2.

So the door is a `hooksecurefunc` on `HealBot_Action_RegisterUnitEvents`, that addon's own function.

- **That call is the moment a button becomes a unit frame.** HealBot writes the `unit` attribute and
  registers that button's unit events in the same pass, so the frame arrives carrying what
  `ReadFrameType` would read. HealBot's own companion addon hooks the same function for the same
  reason.
- **The emergency twin is fetched rather than waited for.** The pair is built together and given the
  same unit, but only the heal button is announced. It is `HealBot_Emerg_Button[button.id]`.
- **Installed at `PLAYER_LOGIN`**, because load order between two addons that declare no dependency
  on each other is not ours to know. The first button comes later still: it is built on a refresh
  HealBot's own timers drive, which cannot run before the roster events that raise its flag.
- **The names are `<prefix>HealUnit<n>` and `<prefix>EmergUnit<n>`** over seven prefixes, with
  `HealBot_` becoming `HB_` on the emergency half alone. All fourteen rows are pinned to `group` for
  VuhDo's reason: a panel slot holds whatever the roster puts in it.
- **`hbTest_` is off the list, and the list is the only thing that keeps it off.** Those are the
  bars the options panel shows while somebody arranges the display; they are made by the same call
  and carry the same shape, and nothing about the frame tells them apart.

**What this costs, plainly.** `objects` is a field oUF publishes for whoever wants it; this is a
function name inside somebody's addon that nobody offered. If HealBot renames it, the hook never
installs, no frame of theirs is taken, and nothing raises -- and no check of ours can see that (§8).
The frames themselves do not collide: HealBot's click attributes are `type1`, `type-heal1`,
`spell-heal1` and `macrotext1`, ours are `*type-debind1` and `*clickbutton-debind1`, and HealBot
wraps no script securely, so §7-11 does not apply here.

### An addon we have never seen

It reaches us if it does any one of: writing into `ClickCastFrames`, speaking the header protocol,
building its frames on a real secure group header, shipping oUF with `X-oUF` declared. If it does
none of those, and its frame names match no row, nothing reaches us at all. Adding a row to
`KNOWN_PACK_FRAMES` is the whole of what taking a new pack costs.

## 7. The holes

Each of these is understood and none of them raises anything.

1. **A holder that keeps its store in an upvalue and never writes into the table** hides every
   registration it received before we wrapped its metatable. `pairs` over such a proxy yields
   nothing, so no later pass can recover them; only a fresh write can reach one.
2. **A name locked with `__metatable`** closes the table door for the session. Nothing retries,
   because there is nothing to retry against.
3. **Between a holder installing its proxy and our next name check**, registrations go to a table
   we are not listening to. The window is one tick when the holder wraps anything
   (`QueueNameCheck`), and otherwise lasts until `PLAYER_ENTERING_WORLD` or
   `PLAYER_REGEN_ENABLED`.
4. **The reverse direction has the same window.** A new holder adopts by `pairs`, our store is not
   in the table, and `HandOver` runs on our next pass rather than on theirs. Until then that holder
   does not know about the frames we hold.
5. **A refusal is permanent.** `ccframes[button] = false` is written for an unprotected, forbidden,
   anchor restricted or unclickable frame and never revisited, so a frame that becomes eligible
   later stays written off for the session. A refused boss frame gets no cover either, but for one
   refused in a fight: the mark cannot cross the lockdown, so it is covered until that fight ends.
6. **`AttachClickCastFrames` itself has no combat guard.** Its own callers guard, but the three
   event paths do not; registering under lockdown queues the frame and puts one line in chat. That
   is the visible face of logging in during a fight.
7. **Stepping off a frame is permanent for the session.** `StandDown` writes the same `false` a
   refusal writes, so no later door registers that frame again and no second fight starts over it.
   Our wrapper stays where it is, as every wrapper of ours does, and the body it runs stands down
   on its own once the row is gone.
8. **`export_register` is Clique's internal wiring.** A rename leaves the Clique header door silent.
9. **`clickcast_register` cannot carry a nameless frame.** `CallMethod` scrubs its arguments to
   strings, numbers and booleans, so a header with no name of its own makes children with no names
   and none of them can come through that door. Clique has the same limit. `CollectHeaderChildren`
   reaches those by object and needs no name.
10. **A pack that runs its own engine, offers nothing, uses no secure group header and no oUF, and
    whose names we do not know, is unreachable.** No hook can be made to answer for it: the test
    would have to be right about an addon we have never seen. **Once its source has been read it
    stops being one of these** and becomes a door named after it, the way HealBot did -- which is
    hole 12 rather than a way out of this one.
11. **Two engines on one frame is an intent, not a guarantee.** A pack that re-wraps inside our own
    wrap is a fight, and we step off that frame, once with a chat line.
12. **A door named after one addon goes quiet when that addon renames what it names.** The HealBot
    door hooks a function nobody published, so a rename leaves the hook uninstalled, takes none of
    that addon's frames, and raises nothing. Every layer is blind to it: none of that addon's source
    is in this repo for a static check to read, the headless spec stands the function up itself, and
    the in-game case skips on a board that does not have the addon.
13. **Two boss frames that trade places while every boss stays** leave the hover slot on the one that
    moved away. What wakes the check is a boss coming or going, and no such trade has been seen.

## 8. What holds this true

`tests/frames_spec.lua` and `tests/holder_spec.lua` carry the headless half: every door taking a
listed name and a name no row covers alike, the pack box turning away its own pack at each of them,
the five outside deregistrations leaving the row standing, the combat queue, the holder machinery
against a proxy of every shape above, the hand over, and the Clique header door including what was
already in `hccframes` at attach time. `tests/migration_spec.lua` carries the two orphaned keys being swept out.

The HealBot door is there too: the pair coming in together off one announcement, the row pinning
them to `group` over what their unit would read, the pack box shutting that door with the rest, and
the test bars staying out.

`tests/bosscovers_spec.lua` carries the boss frames: which of them are taken, when there are covers at all,
which frame is covered and which is not, the way back after the fight, the chat line, and the hover slot.
Its container is a stand-in that hands frames out the way the client's code reads.

What only the game can answer: whether the holder machinery attaches to the real Clique proxy,
whether the `export_register` hook actually fires, whether the frames Clique holds carry our wiring
as well, whether `hooksecurefunc` on HealBot's own function takes at all on a board that has it, and
whether the sandbox lets the watch cover a frame, wake itself and empty the hover slot. The in-game kit
(`!!DebindBench/Kit/`, `/debbench test`) asks the last of these, the covers. The others are asked by no
case: where one of them fails, click casting is dead on that addon's frames, and whoever uses them sees it.

The kit has no way to the client's own container, since making it create a frame would taint its pool. So
no case sees a cover land on a real boss frame, nor under the lockdown, nor take a click: that has to come
from the hardware.

What neither can see: another addon changing the shape we read. Every third party detail in §6 is
that addon's internal wiring, and none of it was promised to us.
