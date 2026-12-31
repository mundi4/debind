<!--
**A help page in format only** (2026-09-23, owner). It is baked and drawn like the rest because it uses the same window, but it is skimmed once: what changed, and which page to look up. A mechanism explained here is explained twice, and the second copy is the one nobody updates.

**So a section is a sentence or two and a link.** The urge to teach the thing on the spot is what has to be resisted every time this page is edited.

**A link may not be the subject of a sentence** (review, 2026-09-23). `[](hover-cast.md)` bakes to that page's title, so "[](hover-cast.md) is that row on its own" comes out as "What is Hover Cast? is that row on its own". The link goes at the end of a clause that does not need it as a subject.

**What earns an entry**: something the reader will meet on screen or in their own keys. Not what moved inside the addon, and not something new they would go and find on their own.

**When this page opens is not written here**, it is `showing-the-changelog-on-login.md`.

**The title says what the page is and which release it covers** (2026-09-23, owner). It goes to the dropdown, where it stands in one list with pages that are about the addon itself, and a title describing what changed reads there as another one of those. *What's New* is the client's own wording for this (`GAMEMENU_NEW_BUTTON`, `SPLASH_BASE_HEADER`).

What that costs is a number that goes stale on its own, so raising it is on the release list (`cutting-a-release.md`) beside `Constants.CHANGELOG_VERSION`, which is what decides whose login opens this page.

**This page uses section headings** (`writing-a-help-page.md`). No control on screen opens it, and the headings are the whole skim path, so each one says what changed rather than naming a feature.

**The key that stopped working comes first** (2026-09-22, owner, `0-DIARY.md`). That reader is looking at a keybinding that does nothing and has no reason to think it is a setting. This page is what hands them the question.

**The conversion has a heading of its own, and the heading is what the converted reader is looking for** (review, 2026-09-23). It was headed `Hover Cast starts off` once, which told that reader their click casting had come back off; it was then folded into the Cast Options section, which left them nothing to stop at on a skim. They are the one reader here whose setup changed without them touching it.

**Value names are read off the menu, never off the design notes.** This page said once that Off was one word on all three Cast Options rows; the menu says `Skip this action` on the two key rows (`CASTING_SKIP`).

**The unit frame limit stands in the body** (2026-09-23, owner). Debind reaches the frames of addons it knows by name, and a sentence saying every unit frame promises what no list of packs can keep.

**Two marks were an entry here and both came out** (2026-09-23, owner on the second). `BINDING_ISSUE_NOTHING_RUNS` is met only by a reader who has just set it and is looking at the row that explains it. The bare click one is not new: v3.5.2 already raised `NOT_SUPPORTED_MOUSE_BUTTON` on the same action (`ActionHoverIsOn` folded [when the unit doesn't exist] to false there too).

**The root `CHANGELOG.md` is the long form of the same release and is not the source.** Its 4.0 section holds entries this page deliberately leaves out.
-->

<!--
**The order is by what the reader can lose** (2026-12-31). A macro body typed and closed is gone, and in 4.2 the same key press kept it, so it comes first.

**The macro section covers a macro being converted too, without saying so.** `PendingWrite` in `DebindUI/Model/EditMacro.lua` is the one write, and a new macro or a conversion is not made before it either. A reader who loses one of those has lost less than a body.

**The delay is the option's own sentence** (`UPDATE_KEYS_EVERY_FRAME_DESC`), and the section says how the box starts because the migration keeps only a slider at exactly 0 (`MigrateOptionValues`). A reader who had it at 0.05 starts unticked, which is what the last sentence is for. State Driver Interval is plain text, since it is no longer on screen.

**The unit frame fix names the game's frames only.** It is `CompactUnitFrame_SetUnit` that registers a frame for the release alone when its unit changes, through `SecureUnitButton_OnLoad`, and in 4.2 putting that back waited for the end of the fight (`OnFrameClickInputChanged`).

**The window was rebuilt and the page does not say so** (2026-12-31, owner: do not advertise it). The tabs and the gear were in 4.2 as well. What is here is what a 4.2 reader looks for and does not find.

**The last section is about the next release and says so in its heading** (2026-12-31, owner). It names no version number. Settings are brought over by `Legacy.lua`, one character at a time at its login; the `DEB1:` and `CL01:` codes are the ones that need the two libraries (`DecodeLibsBody`, `DecodeCliqueString`). A snapshot is stored unpacked, so what is in *Storage* does not need them.
-->

# What's New in 4.3

# A Custom Macro is saved only when you press Save

Only *Save* keeps what you change in a Custom Macro, its name and icon included. In 4.2 closing the window or pressing Escape saved the text; now that drops your changes without asking, and so does picking another action or going to another tab. More is in [](custom-macro.md).

# Keys set in Bind Mode apply when you press Done

In 4.2 each key applied as soon as you pressed it. Now none of them applies until you press *Done*, and closing the window before that leaves your keys as they were.

# State Driver Interval is now Update Keys Every Frame

The State Driver Interval slider is now a checkbox, *Update Keys Every Frame*, under *Miscellaneous* in Debind's settings. It starts ticked if you had the slider at 0, and unticked at any other value. It is for keys that, under conditions, are given back to WoW or run a *WoW Binding*: while it is unticked, some changes, such as a unit dying or leaving your mouse, can take up to 0.2 seconds to reach them. If you had lowered the slider to shorten that delay, tick it.

# Fixed: clicks on the game's raid frames could stop working in a fight

When the unit on one of the game's own raid or raid-style party frames changed during a fight, Debind's actions stopped running on clicks on that frame until the fight ended. It happened with clicks set to cast as the button goes down, and it is fixed.

# Accepting and reordering moved to the right-click menu

In the *Overview* tab, the accept button and the up and down arrows are gone from the rows. *Accept*, *Run sooner* and *Run later* are in an action's right-click menu instead. Actions you add from the *Storage* tab now always wait as pending until you accept them; to accept several at once, select them first.

# Storage shows your account without a snapshot

*This Account*, at the top of the list in the *Storage* tab, holds the actions of all your characters as they are now. You can add actions from it to this character, or make a share code, without making a snapshot first. More is in [](storage.md).

# An action can be cast on you when its unit does not meet the condition

Tick *Otherwise, cast on yourself*, the last box under *Resolved Unit*, and the action is cast on you instead of being skipped when its unit does not meet that condition. The box has no effect in some cases; they are listed in [](targeting.md).

# The next release will not read settings and share codes from old versions

- **Settings saved by 3.0 or earlier** will no longer be brought over. If you ever used 3.0 or earlier, log in once on this version to each character you have not played since you updated from it; if you started with 3.1 or later, there is nothing to do.
- **Share codes made by 4.1.2 or earlier**, which begin with DEB1:, will stop working, and so will Clique codes that begin with CL01:. Paste the ones you want to keep into *Storage* now, or have them made again with the current version of the addon they came from; snapshots already in *Storage* and codes made by 4.2 or later keep working.

<!--
**4.2, not 4.1.3** (2026-10-10, owner). Every 4.1.x before it was one fix; this one changes what existing keys do.

**Custom targets on party members failed in 4.1.2** (2026-10-11, owner). Camelot's `FULL_PLAYER_NAME` is "%s %s", and a party's header compares the "-" join (`HeaderNameList` in `UnitWatch.lua`); a raid's roster answers the space one, so raids were not affected.

**The Forever dispel split is an entry because shared keys move** (2026-10-11, owner). 4.1.2's table gave only the Mage a dispel, so a `dispel` action on a shared layer took the key and cast nothing on the other four classes; with `SpecSpells_Camelot.lua`'s 4.2 table it casts there.

**The give-back setting is for the 4.0 reader whose key stopped doing anything**: they have no reason to look for a setting, and this is where they learn there is one. It starts on *Press does nothing* (2026-10-11, owner), so no key moves on its own and nothing is migrated.

**The interval slider is in, although it is something a reader would go and find** (2026-10-11, owner). The body names the keys it reaches because the period is written only from a rebuild whose judgment items need the beat, and never at the default (`StateDriverPeriod.Wanted`, `FillJudgePlan`).

**The Hover Cast section is written for the reader whose keys moved.** The dbver 7 step stores Off as nothing, the usual target, so an action that was Off now keeps its place on a pointed press where it used to yield; Off with *Normal Cast* unticked becomes *Skip this action* and an issue (`Migration.lua`, `taking-off-out-of-hover-cast.md` §2-9).

**The mouse button section says "as before" for the frame**: until 4.2 a mouse button key carried a hidden [no unit frame] (`11244be`), so an action on it let a frame click through unless it had Hover Cast on.

**A 4.0 leftover becomes *Nothing*, not *Give Key Back*** (`Migration.lua`, the dbver 7 step): it has held the key and done nothing since 4.0, and turning it into a give-back would change the key with nothing the reader did. Its old names are plain text, since they are no longer on screen.

**Left out: *Filled buttons only*** (2026-10-10, owner). It sat under the replaced-bar setting, both off by default, so the only reader it reaches ticked two boxes on purpose.

**Left out: *Bar Takeover*** (2026-10-11, owner). It replaces the Replaced Action Bar and Pet Battle conditions, but a reader who opens the condition sees it as it is, and the dbver 7 step carries what was stored. The one pair that moves, Replaced Action Bar with not in a pet battle, was marked and ran nowhere before; it now runs where it says.
-->

# What's New in 4.2

# Fixed: custom targets on party members on Forever

On World of Warcraft: Forever, setting a party member as a custom target said in chat that it was set, but it did not take. This is fixed.

# Dispel on Forever is now two actions

On World of Warcraft: Forever, a Dispel action now shows as *Dispel: Curse, Disease*, and *Dispel: Magic, Poison* is new. Both work on a Druid, Priest, Shaman or Paladin; a Mage has only *Dispel: Curse, Disease*. Where a class has two spells for one dispel, the higher-level one is cast once you know it.

# A key where no action runs can go back to WoW, if you want it to

When none of a key's actions runs, the key can now do what WoW or another addon has on it, as it did before 4.0. Set *When no action runs* under *Keys Given Back* in Debind's settings to *Key is given back*. It starts on *Press does nothing*, which is what every key has done since 4.0. What it does, and how to keep one key out of it, is in [](keys-given-back.md).

# Keys given back can follow a change sooner

A key that is given back, or runs a *WoW Binding*, only in some situations can still do what it did before a change for up to 0.2 seconds after it. This can happen with *When no action runs* set to *Key is given back*, or on a key with a *Give Key Back* or *WoW Binding* action. Lowering *State Driver Interval*, under *Miscellaneous* in Debind's settings, shortens that delay, down to one frame at 0. The value belongs to Blizzard's state driver, which other addons use too, so a lower value makes theirs update more often as well and costs more CPU. With no such key, the slider changes nothing. More is in [](keys-given-back.md).

# Hover Cast has no Off, and pointing at a unit follows the order on screen

A press while you point at a unit now tries a key's actions in the order the *Overview* tab shows. An action that was on Off is now on *Cast on the usual target*. One standing above an action set to *Cast on the unit you point at* now takes that press; set it to *Skip this action* to pass it on. One that was on Off with *Normal Cast* unticked is now on *Skip this action*. As set it never runs, so it is marked *Needs checking*: pick another *Hover Cast* value or tick *Normal Cast*. Each value is in [](cast-options.md).

# Mouse buttons other than left and right click run on unit frames

An action on a mouse button other than a plain left or right click now runs when you click a unit frame with it, and goes where its *Hover Cast* row sends it. To leave that click to the frame as before, set it to *Skip this action*; the frame then gets the click if nothing else on that button runs. More is in [](clicking-a-unit-frame.md).

# Action Button actions press the pet battle's buttons

During a pet battle, an *Action Button* action now does what WoW's own keybinding for that button does there: Action Button 1 to 5 press the battle's buttons, and 6 to 12 do nothing. Until now it pressed that slot of your main action bar.

# A flyout on an action bar slot opens at the cursor

An *Action Button* action whose slot holds a flyout now opens it at the cursor, as a *Flyout* action does. It used to open on that slot's button on WoW's action bar, so with a bar addon that hides WoW's bars it showed nothing and left that addon's button raising an error.

# New actions: Give Key Back and WoW Binding

*Give Key Back*, in the *Special* tab of *Add an action*, gives the key back when it runs. *WoW Binding*, in the *WoW Bindings* tab, runs one of WoW's own keybindings. A Use WoW's Own Binding or Binding Command left over from before 4.0 is now a *Nothing* action, which is what it has done since 4.0; replace it with one of these if you want the key to do something.

# The Commands tab is now WoW Bindings

In *Add an action*, the tab once called Commands holds only WoW's own keybindings now. Targeting, focus, the unit menu, world markers and the *Action Button* rows moved to the *Special* tab.

# What's New in 4.1

# Debind runs on World of Warcraft: Forever

Debind now loads on World of Warcraft: Forever as well as on the current game. Some of it has not been tried there yet. The *Dispel*, *Raid Buff* and *Resurrect* actions, which cast whichever spell your class has rather than one you picked, may not work as they should. Dual specialization is not handled, because the author's characters are still too low level to reach it.

# Your bindings from the current game can come along

A share code made in the current game can be pasted on Forever, through *New Snapshot* and *From Share Code* in the *Storage* tab. Many of the spells and items in it do not exist on Forever.

# Clique bindings can be brought in

*New Snapshot* in the *Storage* tab takes a Clique share code under *From Share Code*, and *From Clique...* reads the profiles of the Clique you have installed. Either way *Add to my bindings* puts them into the layer you pick.

# What's New in 4.0

# A key with nothing to run no longer goes to WoW

Press a key whose actions all fail their conditions and the key does nothing. Until this update WoW's own binding for that key ran, so an action bar key still pressed its button. To catch those presses again, leave the last action on the key without conditions, and which one is last is in [](ordering.md).

# Use WoW's Own Binding is retired

It does nothing on a press and cannot be added any more. One saved on a key reads *Needs checking* in the *Overview* tab and still holds that key, so an action under it does not run either. Every other Binding Command action is in the same state, except one that pressed an action bar button, which was moved across and works as it did.

# What each press does is set on the action

*Cast Options* in an action's right-click menu sets what that action does on each kind of press. It holds four rows, *Self Cast Key*, *Focus Cast Key*, *Hover Cast* and *Normal Cast*, and everything you already have does what it did. The four are gone through in [](cast-options.md).

# Unit frame actions now use Hover Cast

*Hover Cast* sends an action to the unit you point at while you are pointing at one, and leaves it where it would go otherwise. An action that carried a *Unit Frame* condition now carries *Hover Cast* on *Unit Frames* instead and works as it did, and an action you make from now on starts with it set to Off. The *Hover Cast* row has a page of its own, [](hover-cast.md).

<!--
**What the reader meets is a row that moved** (`deciding-what-a-press-runs.md` §0). The unit frame step is the only one that left the order; having conditions was taken out and put back before 4.0 shipped, so it is not news to anyone (`putting-conditions-back-in-the-order.md`).

**It follows the Hover Cast section** (review, 2026-09-23), because "through Hover Cast" is what explains why nothing fires differently for the move, and the reader has met Hover Cast one section earlier.

**The one case that fires differently is here and not in the section above**, since it comes out of the order: the bare action loses its condition in the upgrade, and having conditions puts the other one above it (`orderupgrade_spec`).
-->

# A unit frame action no longer stands first in the list

An action with a *Unit Frame* condition used to stand above the others on its key. It still runs ahead of them while you point at a unit frame, through *Hover Cast*, so the list shows it in its own place, and how that place is decided is in [](ordering.md).

One case runs differently: two actions on one key that both had a *Unit Frame* condition, the lower one with more conditions. The lower one never ran before; now it runs while you point at a unit frame and its other conditions hold.

# A unit picked under Target now holds on every press

Pick a unit under *Target* and the action goes there on every press that runs it. Neither cast key moves it, the unit you point at does not move it, and Auto Self Cast no longer sends the spell back to you when the unit you picked cannot take it. With nothing picked there a held cast key comes before the unit you point at, which is the other way round from WoW's own settings, and the order in full is in [](targeting.md).

# An action can be turned off

*Turn this action off* is new, in the action's right-click menu. The action stops running and keeps the key it is on, its conditions and its place in the order.

# Debind works on more of your unit frames

Debind now binds its keys on a frame another addon is hover casting on, and on the frames it used to leave to Clique. That addon keeps doing what it did, and where you have the same key bound in both, Debind's is what fires. This reaches the addons Debind knows by name, which *Unit Frame Support* in Debind's settings lists.
