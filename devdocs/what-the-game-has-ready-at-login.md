# What the game has ready at login: which values a rebuild can read, and when lockdown starts

This answers one question for anyone deciding where a rebuild may run during login: **at which
event is each value the rebuild reads already final, and is that event still ahead of combat
lockdown?** It is a record of a measurement of the client, not of our code, so it holds only for
the client and build named below. A later client can move any of it; measure again before leaning
on it across a major patch.

## How it was measured

2026-10-14, `_retail_` 12.1.0 (69933), one character (a Restoration druid with 112
account and 10 character macros). A throwaway addon loaded ahead of every other addon (`!!!`
sorts first) and took a row at each of the moments below.

- the probe file being read, its own `ADDON_LOADED` (SavedVariables in), Debind's `ADDON_LOADED`
- `UPDATE_BINDINGS`, `UPDATE_MACROS`, `PLAYER_LOGIN`, `PLAYER_ENTERING_WORLD`, `SPELLS_CHANGED`,
  `ACTIVE_PLAYER_SPECIALIZATION_CHANGED`, `TRAIT_CONFIG_UPDATED`, `PLAYER_REGEN_DISABLED`,
  `PLAYER_REGEN_ENABLED`
- the first `OnUpdate`, and every `OnUpdate` where `InCombatLockdown()` changed
- a "settled" row 10 seconds after `PLAYER_ENTERING_WORLD`, standing for the final values

Each row held `debugprofilestop()`, the `OnUpdate` frame count, `InCombatLockdown()`,
`UnitAffectingCombat("player")`, `C_SpecializationInfo.GetSpecialization()`,
`C_ClassTalents.GetActiveConfigID()`, `[known:48438]` (Wild Growth, a talent) and `[known:22812]`
(Barkskin, a class spell) through `SecureCmdOptionParse`, `GetModifiedClick("SELFCAST")` and
`("FOCUSCAST")`, `GetBindingKey("ACTIONBUTTON1")`, `GetNumMacros()` and `GetMacroIndexByName` of a
character macro.

Sixteen runs: three initial logins (character select into the world), four `/reload` out of
combat, nine `/reload` in combat against a training dummy. A reconnect into a fight has a section
of its own below.

Because the probe loads first, its handler for an event runs before Debind's handler for the same
event. A `PLAYER_LOGIN` row is what Debind's `PLAYER_LOGIN` handler sees when it starts.

## Order of arrival

Every run, every situation, the same order. All of it falls in frame 0, before the first
`OnUpdate`, except where marked.

| # | event | initial login (ms) | `/reload` (ms) |
|---|---|---|---|
| 1 | probe file read | 0 | 0 |
| 2 | `ADDON_LOADED` (Debind) | ~80 | ~85 |
| 3 | `UPDATE_BINDINGS`, x4 on login, x5 on reload | two at ~80, two at ~4500 | 85 to 110 |
| 4 | `UPDATE_MACROS` x2 | ~4500 | ~155 |
| 5 | `PLAYER_LOGIN` | 4900 to 5400 | ~580 |
| 6 | `PLAYER_ENTERING_WORLD` | +190 after `PLAYER_LOGIN` | +185 |
| 7 | `PLAYER_REGEN_DISABLED` (in combat only) | see "A reconnect into a fight" | +10 after `PLAYER_ENTERING_WORLD` |
| 8 | first `OnUpdate` (frame 1) | | +10 |
| 9 | `SPELLS_CHANGED` | before the first `OnUpdate` | **after** the first `OnUpdate`, frame 1 |

`ACTIVE_PLAYER_SPECIALIZATION_CHANGED` and `TRAIT_CONFIG_UPDATED` did not arrive in any run.

## When each value is final

| value | initial login | `/reload` |
|---|---|---|
| spec | `1` until `PLAYER_LOGIN`, final (`4`) from `PLAYER_LOGIN` | final from the probe file being read |
| active config ID | nil until `PLAYER_LOGIN`, final from `PLAYER_LOGIN` | final from the probe file being read |
| `[known:]`, talent and class spell | `no` until `PLAYER_LOGIN`, `yes` from `PLAYER_LOGIN` | `yes` from SavedVariables in (first row that asked) |
| SELFCAST / FOCUSCAST | `NONE/NONE` -> `ALT/NONE` -> `CTRL/ALT` across the `UPDATE_BINDINGS` calls, final before `PLAYER_LOGIN` | same walk, final before `PLAYER_LOGIN` |
| `GetBindingKey("ACTIONBUTTON1")` | nil before the first `UPDATE_BINDINGS`, final from its second call | same |
| macros | `0/0`, then `112/0` at the first `UPDATE_MACROS` and `112/10` at the second; the character macro's name resolves only after the second | same |

**Every value is final by `PLAYER_LOGIN`, and none is final everywhere before it.** On an initial
login, spec, talents and known spells are not in at either `ADDON_LOADED`; they arrive together at
`PLAYER_LOGIN`. `SPELLS_CHANGED` comes later still and changed none of the values above.

## When lockdown starts

In all nine in-combat `/reload` runs:

- `PLAYER_LOGIN`: `InCombatLockdown()` false, `UnitAffectingCombat` true.
- `PLAYER_ENTERING_WORLD`: still false.
- `PLAYER_REGEN_DISABLED` arrives about 10ms after `PLAYER_ENTERING_WORLD`, still in frame 0, and
  `InCombatLockdown()` is still false inside it.
- the first `OnUpdate` (frame 1) already reads true.

**There is no frame between `PLAYER_LOGIN` and lockdown.** Anything deferred to a timer or to the
next frame runs locked. What runs inside the `PLAYER_LOGIN` handler runs before lockdown and with
every value above final.

This agrees with the measurement the `PLAYER_LOGIN` and `AttachClickCastFrames` comments in
`Events.lua` cite for a reconnect into an encounter: lockdown about 160ms after `PLAYER_LOGIN`, and
not one frame in between.

## A reconnect into a fight

Measured the same day on the same client and character, with a second probe that loaded after
Debind and listened to Debind's own `OnBindingsUpdated` and `OnBindingsSuspended`, so a row says
whether Debind built and whether the client was locked at that moment. The build was the branch
where the login's rebuild is queued and our `PLAYER_REGEN_DISABLED` handler builds what is queued.

One run: in combat with a mob in the open world, the client was killed and the character logged
straight back in, still in combat.

| row | ms | frame | `InCombatLockdown()` | in combat | spec | queued |
|---|---|---|---|---|---|---|
| probe file read | 0 | 0 | false | false | `1` | |
| `PLAYER_LOGIN` | 1373 | 0 | false | true | `4` | yes |
| `PLAYER_ENTERING_WORLD` | +49 | 0 | false | true | `4` | yes |
| Debind built | +66 | 0 | **false** | true | `4` | no |
| `PLAYER_REGEN_DISABLED` (after Debind's handler) | same | 0 | false | true | `4` | |
| first `OnUpdate` | +342 | 1 | **true** | true | `4` | |

**The initial login into a fight runs the same way as the `/reload` into one**: `PLAYER_REGEN_DISABLED`
comes in the login's own frame, unlocked, and a rebuild built inside it is up before the lockdown.
Nothing was owed after it. The specialization was final at `PLAYER_LOGIN` here too.

## What it does not cover

- One reconnect, not several. A reconnect where the server puts combat back later than the login's
  frame would move `PLAYER_REGEN_DISABLED` and the lockdown together, which leaves the next frame
  unlocked for a queued rebuild; what was not seen is a lockdown with no `PLAYER_REGEN_DISABLED`
  ahead of it.
- One character, one class, one client. `_ptr_` was not measured, and a character whose spec or
  talents change on login (a spec swap queued at logout, a loadout the server rejects) was not
  measured either.
