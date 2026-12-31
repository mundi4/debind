local _, Bench = ...;

--- **Both are taken at Debind's `ADDON_LOADED`, not here.** This addon loads ahead of Debind, so
--- when this file runs neither exists yet; the bridge hands Debind's private table over as Debind
--- starts loading (`Bench.debind`), and `Constants` is in it by the time that event comes.
local DebindPrivate, Constants;

--- The seed asked for, kept across the `/reload` that plants it.
Bench.Saves("devSeed");

--- What it is for: a client with no usable profile. Two of those, and they are the same shape. An
--- empty client, where what is missing is a designed set of bindings covering the places
--- the test kit cannot look (overview rows, all five layer tiers, menus, badges, tooltips). And a
--- worktree cut from an older release, where the client's profile was written by a newer build and
--- this one cannot read it.
---
--- **The seed is written, not captured.** No real name and no real GUID goes in, which is the
--- whole reason it can be committed at all.
---
--- `setting-up-a-dev-profile.md`.

--- One builder per `dbver`. **When `dbver` goes up, add the new one and leave the old ones where
--- they are.** Carrying all of them is what makes this file right wherever it is copied, so no
--- worktree ever has to be checked against its seed. It is also what `/debbench seed <dbver>` picks
--- from: an old builder plants what an upgrading user brings, and one newer than this build plants
--- what a downgrading user brings.

--- Every macrotext row below carries one, because **an action with no icon is a shape the addon
--- cannot otherwise produce**: the only way to make one is [New Custom Macro], and that goes through
--- the icon selector, which always hands back a texture. A seeded row without one came up blank in
--- the name/icon editor and looked like a bug in that window.
local QUESTION_MARK_ICON = 134400;

local SEEDS = {};

--- Everything here is class independent on purpose. A PTR client is whatever character happens to
--- exist on it, and a seed that named class spells would come up as a screen of spells it cannot
--- have on most of them. `Constants.SPELL` is left out for the same reason and nothing is lost: what these
--- rows are for is the window, not the cast.
---
--- The keys are the shifted and control function rows, which is where a PTR character has nothing
--- of its own. Five rows carry no real key: two share a synthetic number with a badge, two share one
--- without, and one has no key at all - the three shapes `dbver` 5 could hold, and what the step
--- that raises it has to tell apart.
SEEDS[5] = function(guid)
    local CLASS = Constants.PLAYER_CLASS;
    local HEARTHSTONE = 6948;

    return {
        dbver = 5,

        shared = {
            --- **The account layer is where the coverage lives**, and it is filled by walking three
            --- lists rather than by taste: every action type the picker can hand out, every field in
            --- `KEYS_TO_SAVE`, and every name `Constants.IsConditionField` answers yes to. A row
            --- goes in for anything none of the rows above it already reaches.
            ---
            --- Four of those are left out on purpose and each has a reason that is not "forgot":
            ---
            ---   * `SPELL`, `FLYOUT`, `PETACTION` name something a class has. Seeded, they come up
            ---     as rows nothing can use on every character that is not that class, which is the
            ---     one thing this seed exists to avoid.
            ---   * `known` is dropped on anything that is not a `SPELL` (`FillBinding`), so it cannot
            ---     be reached from here at all while `SPELL` is out.
            GENERAL = {
                { type = Constants.ITEM, value = HEARTHSTONE, key = "SHIFT-F1", seq = 1 },
                { type = Constants.MACROTEXT, icon = QUESTION_MARK_ICON,
                    value = "/say account", name = "Say account",
                    key = "SHIFT-F2", seq = 1 },
                -- Two on one key, so the overview has a group to order and the ordering menu has
                -- something to move.
                { type = Constants.WORLDMARKER, value = 1, key = "SHIFT-F3", seq = 1 },
                { type = Constants.WORLDMARKER, value = 2, key = "SHIFT-F3", seq = 2 },
                -- The issue badge: a `MACRO` naming one that does not exist is left out of the
                -- build entirely and the row says so (`Events.lua`'s UPDATE_MACROS comment).
                { type = Constants.MACRO, value = "DebindNoSuchMacro", key = "SHIFT-F4", seq = 1 },
                --- The quarantine badge as `dbver` 5 wrote it, and **this shape is why this builder
                --- is kept.** Back then an arriving set was renamed onto a number of ours and the
                --- sender's key was carried in `imported`; the step that raises 5 puts the key back
                --- and turns the badge into an arrival number (`Profile.lua`,
                --- `building-export-import.md` §12). Seeding 5 is what runs that step, so
                --- **the old field names are spelled out here on purpose** and nothing in this
                --- builder follows a rename made elsewhere.
                ---
                --- Two of them on the one number, because what the heading names is a **set**.
                ---
                --- **The counter is deliberately left out.** A profile with numbers in it and no
                --- counter is exactly the case the migration has to answer, and writing one here
                --- would step around it.
                { type = Constants.ITEM, value = HEARTHSTONE, key = 1, seq = 1,
                    imported = "CTRL-Q" },
                { type = Constants.MACROTEXT, icon = QUESTION_MARK_ICON,
                    value = "/say arrived", name = "Say arrived", key = 1, seq = 2,
                    imported = "CTRL-Q" },
                --- The other arrival shape 5 could hold: the sender left it on no key at all, so
                --- there was no key to move aside and the badge is `true`. **No key, no `seq`.**
                { type = Constants.MACROTEXT, icon = QUESTION_MARK_ICON,
                    value = "/say unplaced", name = "Say unplaced", imported = true },
                --- A set the reader unbound whole: a synthetic key **and no badge**, which is what
                --- tells it from the two above. The step turns this one into two keyless actions
                --- rather than into an arrival, and that difference is the whole of what it has to
                --- get right.
                { type = Constants.WORLDMARKER, value = 3, key = 2, seq = 1 },
                { type = Constants.WORLDMARKER, value = 4, key = 2, seq = 2 },
                { type = Constants.SETCUSTOM, value = 1, key = "SHIFT-F6", seq = 1 },
                --- Click casting, so a seeded profile has a row with a hover answer and frame types.
                --- Three fields ride along here because this is the only row they can sit on:
                --- `GetBindingInfoForAction` drops them outright on a binding that has no unit
                --- frame condition. `ignoreHoverUnit` is `dbver` 5's spelling of
                --- Cast as usual, and the ladder moves it into `casting`.
                ---
                --- `frameTypes` is short of every bit on purpose - all-on is normalised back to
                --- nil, so a full mask would draw no line at all. `dead` is the life axis, and
                --- `false` is its "alive" answer.
                { type = Constants.MACROTEXT, icon = QUESTION_MARK_ICON,
                    value = "/say hovered", name = "Say hovered",
                    key = "SHIFT-F7", seq = 1, ignoreHoverUnit = true,
                    frameTypes = Constants.FRAMETYPE_PLAYER + Constants.FRAMETYPE_GROUP,
                    checkedUnits = { hover = { reaction = Constants.REACTION_HELP, dead = false } } },
                -- Enough conditions on one action that its tooltip has to lay several out at once.
                { type = Constants.ITEM, value = HEARTHSTONE, key = "SHIFT-F8", seq = 1,
                    combat = true, groups = Constants.GROUP_PARTY,
                    priority = Constants.MAX_IMPORTANCE, ["$state1"] = true },
                --- **The target, which is `action.unit` and not a condition.** Without one of
                --- these the row's `@unit` suffix, the tooltip's target line and the target menu
                --- are all unreachable in a seeded profile. `TARGET` is used because it takes a
                --- unit and names no spell, so it stays class independent like everything else
                --- here.
                { type = Constants.TARGET, unit = "focus", key = "SHIFT-F9", seq = 1 },
                --- A target and the `"@"` unit condition on one action. `"@"` asks about the unit
                --- the action aims at (`ResolvedUnitOf`), so the two only mean something together,
                --- and no row above carries both.
                { type = Constants.ITEM, value = HEARTHSTONE, unit = "target",
                    key = "SHIFT-F10", seq = 1, checkedUnits = { ["@"] = {} } },
                -- A key on the binding-context path: it goes to the game while an editor holds it
                -- (`BindingContexts.lua`'s `BakeContextKeys`) and comes back when the editor closes.
                { type = Constants.MACROTEXT, icon = QUESTION_MARK_ICON,
                    value = "/say kept", name = "Say kept",
                    key = "SHIFT-F11", seq = 1 },
                --- Mount, on the one value that resolves for every character alive: `0` is the
                --- random favourite, named from a spell rather than the journal
                --- (`NameAndIconForAction`), so a client with nothing collected still gets a name
                --- and an icon. A real `mountID` would be a row nothing can use on any character
                --- that has not learned it.
                { type = Constants.MOUNT, value = 0, key = "SHIFT-F12", seq = 1 },
                --- The remaining two types that take a unit. Both come off the command tab with
                --- no `value` and only a unit, which is why these rows carry a unit and nothing
                --- else. The unit is not free either:
                --- `UNIT_INFO` bars `focus` from `FOCUS` and `mouseover` from `TOGGLEMENU`.
                { type = Constants.FOCUS, unit = "target", key = "CTRL-F1", seq = 1 },
                { type = Constants.TOGGLEMENU, unit = "player", key = "CTRL-F2", seq = 1 },
                --- The game's own keybinding commands, whose stored value is the command string.
                --- Only commands with a `BINDING_NAME_*` reach the picker, so the seed uses one
                --- that has had one for as long as the game has.
                { type = Constants.COMMAND, value = "TOGGLEBACKPACK", key = "CTRL-F3", seq = 1 },
                --- Switch flipping. **The old shape, spelled out.** `dbver` 5 packed the mode
                --- into the high bits over the state index, and neither that type name nor the
                --- mode flags survive in `Constants.lua` -- reaching for a constant would plant
                --- `dbver` 6 data under a `dbver` 5 stamp, and `/debbench seed 5` is what the step
                --- that unpacks it is verified against (`MigrateLayer` in `Migration.lua`).
                --- `0x400` is toggle, and state 2 is one the seed actually defines below.
                { type = "setstate", value = 0x400 + 2, key = "CTRL-F4", seq = 1 },
                --- [Unused], which carries no value at all: it stands on the key as a block, so the
                --- key is ours and a press does nothing. **The type string spelled out**: `"unused"` is
                --- what this version stored, and the constant for the type now says `"giveback"`.
                { type = "unused", key = "CTRL-F5", seq = 1 },
                --- The role units, which is the whole `UnitWatch.lua` half. Nothing else in the
                --- seed reaches it: a role unit is neither a basic unit nor a condition, it is
                --- what the addon resolves at the click.
                { type = Constants.ITEM, value = HEARTHSTONE, unit = "healer",
                    key = "CTRL-F6", seq = 1 },
                --- Unit conditions on units other than the hovered one and the aimed one, which
                --- is the third of the three menus that write `checkedUnits` and the only one
                --- with no row until now. `exists = false` is the "not there" answer, the one
                --- shape `"@"` is locked out of.
                { type = Constants.ITEM, value = HEARTHSTONE, key = "CTRL-F7", seq = 1,
                    checkedUnits = { tank = {}, custom1 = { exists = false } } },
                --- **`petbattle` here and `specialbar` below are `dbver` 5's names.** `bartakeover`
                --- is version 8's, made out of those two by the `dbver <= 7` step. No step moves a
                --- `bartakeover` planted under this stamp into `conditions`.
                { type = Constants.ITEM, value = HEARTHSTONE, key = "CTRL-F8", seq = 1,
                    stealth = true, petbattle = true },
                --- Shapeshift and the action bars. Both masks are one bit rather than several,
                --- and it is the bit that means the same thing on every class: `[form:0]` is "not
                --- shifted" and bonus bar `0` is the default bar. A mask naming a druid form
                --- would be a row nobody else can read. `specialbar` alone lands on two boxes of
                --- `bartakeover`, so its tooltip shows more than one line.
                { type = Constants.ITEM, value = HEARTHSTONE, key = "CTRL-F9", seq = 1,
                    forms = 1, bonusbars = 1, specialbar = true, extrabar = true },
            },

            --- The class tiers. `SHIFT-F1` is deliberately the account layer's key as well, so the
            --- overview has a row where a narrower layer wins and the wider one is shown losing.
            classes = {
                [CLASS] = {
                    [0] = {
                        { type = Constants.MACROTEXT, icon = QUESTION_MARK_ICON,
                            value = "/say class", name = "Say class",
                            key = "SHIFT-F1", seq = 1 },
                    },
                    -- Specs 1 and 2 only: every class has at least two, and no class has the same
                    -- number as every other.
                    [1] = {
                        { type = Constants.MACROTEXT, icon = QUESTION_MARK_ICON,
                            value = "/say spec one", name = "Say spec one",
                            key = "SHIFT-F2", seq = 1 },
                    },
                    [2] = {
                        { type = Constants.MACROTEXT, icon = QUESTION_MARK_ICON,
                            value = "/say spec two", name = "Say spec two",
                            key = "SHIFT-F2", seq = 1 },
                    },
                },
            },
        },

        --- **The GUID is read when the seed is planted, never carried in the file.** ptr and xptr
        --- hold different characters with different GUIDs and either can be deleted without anyone
        --- being surprised, so a GUID written into a seed would only ever sit there unreachable.
        --- Planting is inside the addon, where the GUID is available, so the two character tiers
        --- can be filled after all.
        ---
        --- **The class goes in with it**, as `RefreshIdentity` has written it on every login since
        --- the entry could exist. Without it the `dbver <= 7` step drops the entry's layers.
        characters = {
            [guid] = {
                class = Constants.PLAYER_CLASS,
                layers = {
                    [0] = {
                        { type = Constants.MACROTEXT, icon = QUESTION_MARK_ICON,
                            value = "/say character",
                            name = "Say character", key = "SHIFT-F3", seq = 1 },
                    },
                    [1] = {
                        { type = Constants.MACROTEXT, icon = QUESTION_MARK_ICON,
                            value = "/say character spec one",
                            name = "Say character spec one", key = "SHIFT-F4", seq = 1 },
                    },
                },
            },
        },

        --- **Answered, so the pre-rename question never comes up on a seeded client.** `false` is
        --- the value a fresh install reaches on its own first login (`Legacy.lua`), and without it
        --- the overlay would stand in front of the window this seed exists to look at.
        migrated = { [guid] = true },
        legacyNeeded = false,

        options = {
            blizzframes = {},
        },

        --- Three of the five set up differently, so the switches screen has both modes on it and
        --- `$state1` above has something to point at. **The other two are not here and do not
        --- appear**: nothing plants an empty definition any more, and the `dbver` 6 step throws
        --- away the untouched ones this seed's own migration walks past.
        ---
        --- **`$state3` is the one the migration has work to do on.** It is a switch somebody
        --- pressed and never configured, so the whole of it is a `savedValue` sitting on the
        --- account table - which is what the `dbver` 6 step moves onto the characters and what its
        --- pruning has to recognise from the other side (`MigrateSwitches`). Without a row like
        --- this, `/debbench seed 5` walks past that step with nothing to carry.
        ---
        --- **The old names and the old numbers, spelled out.** This is the shape `dbver` 5 stored,
        --- and `Constants.SWITCH_MODES` no longer holds a word for it -- reaching for the constant
        --- would plant `dbver` 6 data under a `dbver` 5 stamp, and `/debbench seed 5` is what a
        --- migration is verified against. `0` is manual and `3` is the expression mode
        --- (`MigrateSwitches` in `Migration.lua` is the other half of this pair).
        customStates = {
            [1] = { mode = 0, initialValue = true, displayMessage = true },
            [2] = { mode = 3, expr = "[combat]" },
            [3] = { mode = 0, savedValue = true },
        },
    };
end;

--- `dbver` 6. It differs from the seed above in two ways: the conditions moved down into
--- `conditions`, and the switch definitions sit under the name `switches` as a string `mode` and a
--- `resetValue`.
SEEDS[6] = function(guid)
    --- **One row per frame type, all on one mouse button.** The frame-type column is read only
    --- while a hover condition is on (`GetBindingInfoForAction` drops it outright otherwise), so
    --- every row carries one and the rows differ in nothing else: what the cursor is over is what
    --- decides which of them fires.
    ---
    --- A mouse button rather than a keyboard key, because that is the path click casting takes
    --- (`KeyRecords.lua`'s `isClickCast`), and `hover = {}` is the condition at its widest --
    --- no reaction, life or role axis narrowing it, so the frame type is the only thing left.
    local function Hover(seq, frameType, name)
        return {
            type = Constants.MACROTEXT, icon = QUESTION_MARK_ICON,
            value = format("/script print(\"hover-%s\")", name), name = "Hover " .. name,
            key = "ALT-BUTTON1", seq = seq,
            conditions = { frameTypes = frameType, units = { hover = {} } },
        };
    end

    --- A row carrying the old shape of a unit condition as it was. **This is the input `dbver <= 6`
    --- meets.**
    ---
    --- A seed has to carry the data its next step **actually meets**. Otherwise a profile raised from
    --- `/debbench seed 6` passes that step with nothing to meet, and nothing is measured in the game.
    --- This profile rides two steps in a row.
    local function OldUnitCondition(seq, name, condition)
        return {
            type = Constants.MACROTEXT, icon = QUESTION_MARK_ICON,
            value = format("/script print(\"unit-%s\")", name), name = "Unit " .. name,
            key = "CTRL-F9", seq = seq,
            conditions = { units = { target = condition } },
        };
    end

    return {
        dbver = 6,

        shared = {
            GENERAL = {
                Hover(1, Constants.FRAMETYPE_UNKNOWN, "unknown"),
                Hover(2, Constants.FRAMETYPE_PLAYER, "player"),
                Hover(3, Constants.FRAMETYPE_PET, "pet"),
                Hover(4, Constants.FRAMETYPE_GROUP, "group"),
                Hover(5, Constants.FRAMETYPE_TARGET, "target"),
                Hover(6, Constants.FRAMETYPE_BOSS, "boss"),
                Hover(7, Constants.FRAMETYPE_ARENA, "arena"),

                --- The four shapes of a unit condition. Once raised, the first three have to have
                --- gained `exists` and the fourth to have become `disabled`. It also shows whether the
                --- tooltip and the condition menu draw the four differently.
                OldUnitCondition(1, "exists", {}),
                OldUnitCondition(2, "axis only", { reaction = Constants.REACTION_HELP }),
                OldUnitCondition(3, "absent", { exists = false, dead = true }),
                OldUnitCondition(4, "off", { off = true, reaction = Constants.REACTION_HARM,
                    group = Constants.UNITGROUP_PARTY }),

                --- The one `dbver <= 6` meets. Once raised it is a `useslot`, and its row draws what is
                --- worn in that slot. **The type string is written out** - the constant is gone, and
                --- what this file carries is the old shape.
                {
                    type = "equipslot", value = 13, key = "CTRL-F10", seq = 1,
                },

                --- What the `dbver <= 6` command step meets. Once raised, the first three are action
                --- button actions, and the fourth and the `"unused"` stay as saved and wear the mark.
                { type = Constants.COMMAND, value = "ACTIONBUTTON3", key = "CTRL-F11", seq = 1 },
                { type = Constants.COMMAND, value = "MULTIACTIONBAR1BUTTON5", key = "CTRL-F12", seq = 1 },
                { type = Constants.COMMAND, value = "EXTRAACTIONBUTTON1", key = "ALT-F11", seq = 1 },
                { type = Constants.COMMAND, value = "TOGGLEWORLDMAP", key = "ALT-F12", seq = 1 },
                { type = "unused", key = "ALT-F10", seq = 1 },

                --- **A row on Escape, as an old profile could hold one.** The 7 -> 8 step takes the key
                --- off (`MigrateLayer`) and the row lands among the keyless ones; nothing else in here
                --- reaches that line.
                {
                    type = Constants.MACROTEXT, icon = QUESTION_MARK_ICON,
                    value = "/script print(\"escape\")", name = "Game menu key",
                    key = "ESCAPE", seq = 1,
                },
            },
        },

        --- **The GUID is read when the seed is planted, never carried in the file.** ptr and xptr
        --- hold different characters with different GUIDs and either can be deleted without anyone
        --- being surprised, so a GUID written into a seed would only ever sit there unreachable.
        --- Planting is inside the addon, where the GUID is available.
        ---
        --- **The remembered switch value, and it belongs to this character alone.** An alt on the
        --- same account comes up with `$state3` off, which is the whole point of it living here
        --- rather than next to the definition (§5 of
        --- `redesigning-custom-states.md`).
        characters = {
            [guid] = {
                class = Constants.PLAYER_CLASS,
                switches = { ["$state3"] = true },
            },
        },

        --- **Answered, so the pre-rename question never comes up on a seeded client.** `false` is
        --- the value a fresh install reaches on its own first login (`Legacy.lua`), and without it
        --- the overlay would stand in front of the window this seed exists to look at.
        migrated = { [guid] = true },
        legacyNeeded = false,

        options = {
            blizzframes = {},
        },

        --- Three of the five set up differently, so the switches screen has both modes on it.
        --- **The other two are simply absent** - a definition is a switch somebody made, and
        --- nothing plants empty ones (`BindDerivedTables`).
        ---
        --- **`$state3` looks like an empty definition and is not one.** It remembers rather than
        --- resetting (`resetValue` absent), and what says somebody used it is the value on the
        --- character above.
        ---
        --- **Filed by name, which is what `dbver` 6 stores.** The numbers this held are the shape
        --- `SEEDS[5]` carries, and the step between the two is the one that moves them
        --- (`MigrateSwitches`).
        ---
        --- **One of them answers differently on one tab**, so the Switches list has a switch with
        --- more than the account-wide row under it and the tick has somewhere to move to. It is on
        --- the class tab for specialization 1, which makes changing specialization the thing that
        --- moves it - the case §4-8 exists for and the one no check can see.
        ---
        --- **The key shape is `GetSwitchLayerKey`'s** and is written out here the way every other
        --- stored shape in this file is. A character tab's key would name a GUID, which is a
        --- character this seed cannot know; a class tab's key is the class of whoever plants it.
        switches = {
            ["$state1"] = { mode = Constants.SWITCH_MODES.MANUAL, resetValue = true,
                overrides = {
                    [Constants.PLAYER_CLASS .. ":1"] = {
                        mode = Constants.SWITCH_MODES.MANUAL, resetValue = false },
                },
            },
            ["$state2"] = { mode = Constants.SWITCH_MODES.EXPR, expr = "[combat]" },
            ["$state3"] = { mode = Constants.SWITCH_MODES.MANUAL },
        },
    };
end;


--- `dbver` 7. The seed above is the input of the step that raises it to here, and this one is the
--- input of the step above it, which lays the layers and the switches out by owner and class.
SEEDS[7] = function(guid)
    --- The same rows as the seed above, with different values. **Writing the same value twice is
    --- this file's rule** - a seed carries the whole shape its `dbver` stored. Referring to the one
    --- above would make 7 move whenever 6 is edited, and the two seeds would become one.
    local function UnitCondition(seq, name, condition)
        return {
            type = Constants.MACROTEXT, icon = QUESTION_MARK_ICON,
            value = format("/script print(\"unit-%s\")", name), name = "Unit " .. name,
            key = "CTRL-F9", seq = seq,
            conditions = { units = { target = condition } },
        };
    end

    --- The seven rows of the seed above, as they were. **What each prints is which frame type it
    --- matched on** - which row won shows on screen from which unit frame the cursor is over, and this
    --- is the one place the frame-type column is measured in the game. Cut to one row, that answer
    --- goes.
    local function Hover(seq, frameType, name)
        return {
            type = Constants.MACROTEXT, icon = QUESTION_MARK_ICON,
            value = format("/script print(\"hover-%s\")", name), name = "Hover " .. name,
            key = "ALT-BUTTON1", seq = seq,
            conditions = { units = { unitframe = { exists = true, frameTypes = frameType } } },
        };
    end

    return {
        dbver = 7,

        shared = {
            GENERAL = {
                UnitCondition(1, "exists", { exists = true }),
                UnitCondition(2, "axis only", { exists = true,
                    reaction = Constants.REACTION_HELP }),
                UnitCondition(3, "absent", { exists = false, dead = true }),
                --- A condition turned off carries no mode. The axes beside it are only remembered,
                --- to be handed back when it is turned on again.
                UnitCondition(4, "off", { disabled = true, reaction = Constants.REACTION_HARM,
                    group = Constants.UNITGROUP_PARTY }),

                Hover(1, Constants.FRAMETYPE_UNKNOWN, "unknown"),
                Hover(2, Constants.FRAMETYPE_PLAYER, "player"),
                Hover(3, Constants.FRAMETYPE_PET, "pet"),
                Hover(4, Constants.FRAMETYPE_GROUP, "group"),
                Hover(5, Constants.FRAMETYPE_TARGET, "target"),
                Hover(6, Constants.FRAMETYPE_BOSS, "boss"),
                Hover(7, Constants.FRAMETYPE_ARENA, "arena"),

                --- The name the row above is raised to. This version has no `equipslot`.
                {
                    type = Constants.USESLOT, value = 13, key = "CTRL-F10", seq = 1,
                },

                --- The commands above after the step. The two with nowhere to go are unchanged.
                { type = Constants.ACTIONBUTTON, value = "ACTIONBUTTON3", key = "CTRL-F11", seq = 1 },
                { type = Constants.ACTIONBUTTON, value = "MULTIACTIONBAR1BUTTON5", key = "CTRL-F12", seq = 1 },
                { type = Constants.ACTIONBUTTON, value = "EXTRAACTIONBUTTON1", key = "ALT-F11", seq = 1 },
                { type = Constants.COMMAND, value = "TOGGLEWORLDMAP", key = "ALT-F12", seq = 1 },
                { type = "unused", key = "ALT-F10", seq = 1 },

                --- The row above, which the 6 -> 7 step leaves alone. The 7 -> 8 step takes the key off
                --- (`MigrateLayer`).
                {
                    type = Constants.MACROTEXT, icon = QUESTION_MARK_ICON,
                    value = "/script print(\"escape\")", name = "Game menu key",
                    key = "ESCAPE", seq = 1,
                },
            },
        },

        characters = {
            [guid] = {
                class = Constants.PLAYER_CLASS,
                switches = { ["$state3"] = true },
            },
        },

        migrated = { [guid] = true },
        legacyNeeded = false,

        --- **The shape after the fold.** A profile seeded at the current version never rides the
        --- ladder (`MigrateDB` returns at once), so an old name left here would never be raised.
        options = {
            frameBlacklist = { blizzard = {}, addons = {} },
        },

        switches = {
            ["$state1"] = { mode = Constants.SWITCH_MODES.MANUAL, resetValue = true,
                overrides = {
                    [Constants.PLAYER_CLASS .. ":1"] = {
                        mode = Constants.SWITCH_MODES.MANUAL, resetValue = false },
                },
            },
            ["$state2"] = { mode = Constants.SWITCH_MODES.EXPR, expr = "[combat]" },
            ["$state3"] = { mode = Constants.SWITCH_MODES.MANUAL },
        },
    };
end;


--- `dbver` 8.
---
--- The seed above is that step's **input** and this one is its **result**: the same rows, with the
--- layers under `layers.account`, the override that hung off `$state1` in a cell of its own, and the
--- remembered value in `states` rather than on the character entry.
--- What only the window read (`ui`, `spellPicker`, `tipsSeen`) is in `DebindUIVars` now, and the
--- seed above had none of it.
SEEDS[8] = function(guid)
    --- The same rows as the seed above, written out again for the reason that one gives.
    local function UnitCondition(seq, name, condition)
        return {
            type = Constants.MACROTEXT, icon = QUESTION_MARK_ICON,
            value = format("/script print(\"unit-%s\")", name), name = "Unit " .. name,
            key = "CTRL-F9", seq = seq,
            conditions = { units = { target = condition } },
        };
    end

    local function Hover(seq, frameType, name)
        return {
            type = Constants.MACROTEXT, icon = QUESTION_MARK_ICON,
            value = format("/script print(\"hover-%s\")", name), name = "Hover " .. name,
            key = "ALT-BUTTON1", seq = seq,
            conditions = { units = { unitframe = { exists = true, frameTypes = frameType } } },
        };
    end

    return {
        dbver = 8,

        layers = {
            account = {
                GENERAL = {
                    [0] = {
                        UnitCondition(1, "exists", { exists = true }),
                        UnitCondition(2, "axis only", { exists = true,
                            reaction = Constants.REACTION_HELP }),
                        UnitCondition(3, "absent", { exists = false, dead = true }),
                        UnitCondition(4, "off", { disabled = true, reaction = Constants.REACTION_HARM,
                            group = Constants.UNITGROUP_PARTY }),

                        Hover(1, Constants.FRAMETYPE_UNKNOWN, "unknown"),
                        Hover(2, Constants.FRAMETYPE_PLAYER, "player"),
                        Hover(3, Constants.FRAMETYPE_PET, "pet"),
                        Hover(4, Constants.FRAMETYPE_GROUP, "group"),
                        Hover(5, Constants.FRAMETYPE_TARGET, "target"),
                        Hover(6, Constants.FRAMETYPE_BOSS, "boss"),
                        Hover(7, Constants.FRAMETYPE_ARENA, "arena"),

                        { type = Constants.USESLOT, value = 13, key = "CTRL-F10", seq = 1 },

                        { type = Constants.ACTIONBUTTON, value = "ACTIONBUTTON3", key = "CTRL-F11", seq = 1 },
                        { type = Constants.ACTIONBUTTON, value = "MULTIACTIONBAR1BUTTON5", key = "CTRL-F12", seq = 1 },
                        { type = Constants.ACTIONBUTTON, value = "EXTRAACTIONBUTTON1", key = "ALT-F11", seq = 1 },
                        { type = Constants.COMMAND, value = "TOGGLEWORLDMAP", key = "ALT-F12", seq = 1 },
                        { type = Constants.GIVEBACK, key = "ALT-F10", seq = 1 },

                        --- The Escape row of the seeds above, as the 7 -> 8 step leaves it
                        --- (`MigrateLayer`).
                        {
                            type = Constants.MACROTEXT, icon = QUESTION_MARK_ICON,
                            value = "/script print(\"escape\")", name = "Game menu key",
                        },
                    },
                },
            },
        },

        characters = {
            [guid] = { class = Constants.PLAYER_CLASS },
        },
        states = {
            [guid] = {
                switches = { ["$state3"] = true },
            },
        },

        migrated = { [guid] = true },
        legacyNeeded = false,

        --- The state driver period at 0, which the step above this version reads as the reader
        --- having chosen an update on every frame (`MigrateOptionValues`).
        options = {
            frameBlacklist = { blizzard = {}, addons = {} },
            stateDriverPeriod = 0,
        },

        switches = {
            account = {
                GENERAL = {
                    [0] = {
                        ["$state1"] = { mode = Constants.SWITCH_MODES.MANUAL, resetValue = true },
                        ["$state2"] = { mode = Constants.SWITCH_MODES.EXPR, expr = "[combat]" },
                        ["$state3"] = { mode = Constants.SWITCH_MODES.MANUAL },
                    },
                },
                [Constants.PLAYER_CLASS] = {
                    [1] = {
                        ["$state1"] = { mode = Constants.SWITCH_MODES.MANUAL, resetValue = false },
                    },
                },
            },
        },
    };
end;


--- `dbver` 9, the current version. `/debbench seed` with no argument stands this one up.
---
--- The seed above with its step taken: the state driver period it stored at 0 is the option that
--- took the period's place, turned on.
---
--- **And what is worth trying in 4.3** (`Prints` and what stands beside those rows), which no step
--- made. Each row is named for what a press of it has to do, and a macro prints that name, so the chat
--- says which one ran. A type drawn under the client's own name (a binding command, a key given back, a
--- slot) shows no stored one, and the row beside it on the key says it.
SEEDS[9] = function(guid)
    local CLASS = Constants.PLAYER_CLASS;

    --- A row that prints its own name. `key` and `seq` are nil for one with no key.
    local function Prints(key, seq, name, fields)
        local action = {
            type = Constants.MACROTEXT, icon = QUESTION_MARK_ICON,
            value = format("/script print(\"%s\")", name), name = name,
            key = key, seq = seq,
        };
        for field, value in pairs(fields or {}) do
            action[field] = value;
        end
        return action;
    end

    local function Manual(resetValue)
        return { mode = Constants.SWITCH_MODES.MANUAL, resetValue = resetValue };
    end

    --- **All five layers on one key, whatever specialization the character is in**, numbered from the one
    --- that runs first. Turning one off lets the next one run.
    local classLayers = { [0] = { Prints("CTRL-F1", 1, "4 Class: prints if 1-3 are off") } };
    local characterLayers = { [0] = { Prints("CTRL-F1", 1, "2 Character: prints if 1 is off") } };
    --- One Switch answered on four of them. The character's is the one in effect, so it is on.
    local classSwitches = { [0] = { ["$layers"] = Manual(false) } };
    for spec = 1, C_SpecializationInfo.GetNumSpecializationsForClassID((select(3, UnitClass("player")))) or 0 do
        classLayers[spec] = { Prints("CTRL-F1", 1, "3 Class spec: prints if 1-2 are off") };
        characterLayers[spec] = { Prints("CTRL-F1", 1, "1 Character spec: this one prints") };
        classSwitches[spec] = { ["$layers"] = { mode = Constants.SWITCH_MODES.EXPR, expr = "[combat]" } };
    end
    classSwitches[1] = classSwitches[1] or {};
    classSwitches[1]["$state1"] = Manual(false);

    --- The same rows as the seed above, written out again for the reason that one gives.
    local function UnitCondition(seq, name, condition)
        return {
            type = Constants.MACROTEXT, icon = QUESTION_MARK_ICON,
            value = format("/script print(\"unit-%s\")", name), name = "Unit " .. name,
            key = "CTRL-F9", seq = seq,
            conditions = { units = { target = condition } },
        };
    end

    local function Hover(seq, frameType, name)
        return {
            type = Constants.MACROTEXT, icon = QUESTION_MARK_ICON,
            value = format("/script print(\"hover-%s\")", name), name = "Hover " .. name,
            key = "ALT-BUTTON1", seq = seq,
            conditions = { units = { unitframe = { exists = true, frameTypes = frameType } } },
        };
    end

    return {
        dbver = 9,
        nextArrivalID = 3,

        --- What came from Storage and waits: on a key in use, on none, and one asking for a Switch only
        --- the snapshot below holds (`STORAGE_SEEDS`).
        pendingActions = {
            [guid] = {
                account = {
                    GENERAL = {
                        [0] = {
                            Prints("CTRL-F3", 1, "Accept me: prints instead",
                                { arrivalID = 1, conditions = { combat = false } }),
                            Prints(nil, nil, "Accept me, then give me a key", { arrivalID = 1 }),
                            Prints("CTRL-F4", 1, "Add its Switch from Storage",
                                { arrivalID = 2, conditions = { ["$from_snapshot"] = true } }),
                        },
                    },
                },
            },
        },

        layers = {
            [guid] = { [CLASS] = characterLayers },
            account = {
                [CLASS] = classLayers,
                GENERAL = {
                    [0] = {
                        --- Keys the driver moves ahead of the press, on the two changes only its poll sees:
                        --- a unit dying and the cursor leaving one. F12 because a key given back shows
                        --- only where the game has something on it, and there it opens the backpack.
                        { type = Constants.COMMAND, value = "TOGGLEWORLDMAP", key = "SHIFT-F1", seq = 1,
                            conditions = { units = { target = { exists = true, dead = true } } } },
                        Prints("SHIFT-F1", 2, "Prints. Target dead: map opens"),
                        { type = Constants.GIVEBACK, key = "F12", seq = 1,
                            conditions = { units = { mouseover = { exists = true } } } },
                        Prints("F12", 2, "Prints. Pointing at a unit: bag"),

                        --- Hover Cast's three values, the default being every row that names none.
                        { type = Constants.MACROTEXT, icon = QUESTION_MARK_ICON,
                            value = "/target [@@]", name = "Pointing at a unit: targets it",
                            key = "SHIFT-F2", seq = 1,
                            casting = { hoverCast = "cast", hoverCastMode = "mouseover", normalCast = false } },
                        Prints("SHIFT-F2", 2, "Not pointing: prints"),
                        Prints("SHIFT-F3", 1, "Not pointing: this one prints",
                            { casting = { hoverCast = "skip", hoverCastMode = "mouseover" } }),
                        Prints("SHIFT-F3", 2, "Pointing at a unit: this prints"),
                        Prints("ALT-BUTTON2", 1, "On a unit frame: its own menu",
                            { casting = { hoverCast = "skip", hoverCastMode = "unitframe" } }),

                        { type = Constants.MACROTEXT, icon = QUESTION_MARK_ICON,
                            value = "/target [@@]", name = "No friend targeted: targets you",
                            key = "SHIFT-F4", seq = 1,
                            casting = { fallbackToSelf = true },
                            conditions = { units = { ["@"] = { exists = true,
                                reaction = Constants.REACTION_HELP } } } },
                        --- What a conversion to macro text has to leave its Resolved Unit condition on.
                        { type = Constants.USESLOT, value = 14, unit = "target", key = "SHIFT-F5", seq = 1,
                            conditions = { units = { ["@"] = { exists = true,
                                reaction = Constants.REACTION_HELP } } } },

                        { type = Constants.SETSWITCH_TOGGLE, value = "$burst", key = "SHIFT-F6", seq = 1 },
                        Prints("SHIFT-F7", 1, "$burst is on: prints", { conditions = { ["$burst"] = true } }),
                        Prints("SHIFT-F7", 2, "$burst is off: prints", { conditions = { ["$burst"] = false } }),
                        --- The one place `$clicked` is named, so nothing else has the driver know it.
                        { type = Constants.MACROTEXT, icon = QUESTION_MARK_ICON,
                            value = "/click DebindSwitch $clicked-toggle", name = "1st press: $clicked goes off",
                            key = "SHIFT-F8", seq = 1 },
                        Prints("SHIFT-F9", 1, "$layers is on: this prints", { conditions = { ["$layers"] = true } }),
                        Prints("SHIFT-F9", 2, "$layers is off: this prints", { conditions = { ["$layers"] = false } }),
                        --- Two that come to ask opposite things of one Switch: by a merge, and by a rename
                        --- onto a name nothing defines, which marks the row before it as well.
                        Prints("SHIFT-F10", 1, "Merge $hold into $burst: marked",
                            { conditions = { ["$burst"] = true, ["$hold"] = false } }),
                        Prints("SHIFT-F10", 2, "Rename $old to $gone: warns",
                            { conditions = { ["$old"] = true, ["$gone"] = false } }),

                        Prints("SHIFT-F11", 1, "Edit me: prints what you save"),
                        --- The colour is the reader's own, typed into the name.
                        { type = Constants.MACROTEXT, icon = QUESTION_MARK_ICON,
                            value = "/script print(\"orange\")", name = "|cffff8000This name stays orange|r",
                            key = "SHIFT-F12", seq = 1 },

                        Prints("CTRL-F1", 1, "5 Account: prints if 1-4 are off"),
                        Prints("CTRL-F2", 1, "Prints until you Run it later"),
                        Prints("CTRL-F2", 2, "Never runs until it is first"),
                        Prints("CTRL-F2", 3, "Turned off", { disabled = true }),
                        Prints("CTRL-F2", 4, "Needs checking: skips all",
                            { casting = { hoverCast = "skip", normalCast = false } }),
                        Prints("CTRL-F3", 1, "Yours: prints until you accept"),

                        Prints(nil, nil, "No key: give me one"),
                        Prints(nil, nil, "No key either"),

                        UnitCondition(1, "exists", { exists = true }),
                        UnitCondition(2, "axis only", { exists = true,
                            reaction = Constants.REACTION_HELP }),
                        UnitCondition(3, "absent", { exists = false, dead = true }),
                        UnitCondition(4, "off", { disabled = true, reaction = Constants.REACTION_HARM,
                            group = Constants.UNITGROUP_PARTY }),

                        Hover(1, Constants.FRAMETYPE_UNKNOWN, "unknown"),
                        Hover(2, Constants.FRAMETYPE_PLAYER, "player"),
                        Hover(3, Constants.FRAMETYPE_PET, "pet"),
                        Hover(4, Constants.FRAMETYPE_GROUP, "group"),
                        Hover(5, Constants.FRAMETYPE_TARGET, "target"),
                        Hover(6, Constants.FRAMETYPE_BOSS, "boss"),
                        Hover(7, Constants.FRAMETYPE_ARENA, "arena"),

                        { type = Constants.USESLOT, value = 13, key = "CTRL-F10", seq = 1 },

                        { type = Constants.ACTIONBUTTON, value = "ACTIONBUTTON3", key = "CTRL-F11", seq = 1 },
                        { type = Constants.ACTIONBUTTON, value = "MULTIACTIONBAR1BUTTON5", key = "CTRL-F12", seq = 1 },
                        { type = Constants.ACTIONBUTTON, value = "EXTRAACTIONBUTTON1", key = "ALT-F11", seq = 1 },
                        { type = Constants.COMMAND, value = "TOGGLEWORLDMAP", key = "ALT-F12", seq = 1 },
                        { type = Constants.GIVEBACK, key = "ALT-F10", seq = 1 },

                        --- The Escape row of the seeds above, as the 7 -> 8 step leaves it
                        --- (`MigrateLayer`).
                        {
                            type = Constants.MACROTEXT, icon = QUESTION_MARK_ICON,
                            value = "/script print(\"escape\")", name = "Game menu key",
                        },
                    },
                },
            },
        },

        characters = {
            [guid] = { class = Constants.PLAYER_CLASS },
        },
        states = {
            [guid] = {
                switches = { ["$state3"] = true },
            },
        },

        migrated = { [guid] = true },
        legacyNeeded = false,

        options = {
            frameBlacklist = { blizzard = {}, addons = {} },
            updateKeysEveryFrame = true,
        },

        --- `$gone` and `$from_snapshot`, which rows above ask for, are defined nowhere here.
        switches = {
            [guid] = { [CLASS] = { [0] = { ["$layers"] = Manual(true) } } },
            account = {
                [CLASS] = classSwitches,
                GENERAL = {
                    [0] = {
                        ["$state1"] = Manual(true),
                        ["$state2"] = { mode = Constants.SWITCH_MODES.EXPR, expr = "[combat]" },
                        ["$state3"] = Manual(),
                        ["$burst"] = Manual(false),
                        ["$hold"] = Manual(false),
                        ["$old"] = Manual(false),
                        ["$clicked"] = Manual(true),
                        ["$layers"] = Manual(false),
                    },
                },
            },
        },
    };
end;


--- What `DebindStorageVars` holds beside a seed, by the same `dbver`. A version with none leaves Storage
--- as it is.
local STORAGE_SEEDS = {};

STORAGE_SEEDS[9] = function(guid)
    local CLASS = Constants.PLAYER_CLASS;

    local function Prints(key, name, conditions)
        return {
            type = Constants.MACROTEXT, icon = QUESTION_MARK_ICON,
            value = format("/script print(\"%s\")", name), name = name,
            key = key, seq = 1, conditions = conditions,
        };
    end

    return {
        version = 2,
        nextID = 4,
        entries = {
            --- A snapshot of an account, with a Switch the profile above lacks and one setting it lacks
            --- of a Switch it has.
            {
                id = 1, received = 1790000000, receivedFrom = "profile",
                payload = {
                    v = 3, dbver = 9, created = 1790000000, gameType = Constants.GAME_TYPE,
                    name = "Holds $from_snapshot",
                    layers = {
                        account = { GENERAL = { [0] = {
                            Prints("CTRL-F4", "$from_snapshot is on: prints", { ["$from_snapshot"] = true }),
                        } } },
                        [guid] = { [CLASS] = { [0] = { Prints("CTRL-F5", "From the character's layer") } } },
                    },
                    switches = {
                        account = {
                            GENERAL = { [0] = {
                                ["$from_snapshot"] = { mode = Constants.SWITCH_MODES.MANUAL, resetValue = true },
                                ["$burst"] = { mode = Constants.SWITCH_MODES.MANUAL, resetValue = false },
                            } },
                            [CLASS] = { [0] = {
                                ["$from_snapshot"] = { mode = Constants.SWITCH_MODES.EXPR, expr = "[nocombat]" },
                                ["$burst"] = { mode = Constants.SWITCH_MODES.EXPR, expr = "[combat]" },
                            } },
                        },
                    },
                    characters = { [guid] = { class = CLASS } },
                    options = { updateKeysEveryFrame = true },
                },
            },
            --- One from a share code, carrying a Switch none of its actions uses. Its colour is the
            --- sender's, and the list shows it as plain text.
            {
                id = 2, received = 1790100000, receivedFrom = "string",
                payload = {
                    v = 3, dbver = 9, created = 1790050000, gameType = Constants.GAME_TYPE,
                    name = "|cffff0000Not in red|r",
                    layers = {
                        account = { GENERAL = { [0] = { Prints("CTRL-F5", "From a share code") } } },
                    },
                    switches = {
                        account = { GENERAL = { [0] = {
                            ["$spare"] = { mode = Constants.SWITCH_MODES.MANUAL, resetValue = false },
                        } } },
                    },
                },
            },
            --- One nothing can read, for want of a `dbver`. All that is left to do with it is delete it.
            {
                id = 3, received = 1790200000, receivedFrom = "string",
                payload = { v = 3, name = "Broken: can only be deleted", layers = {} },
            },
        },
    };
end;


--- The profile for one `dbver`, built from code. **Built rather than read**, because the case this
--- has to stand up in is a client whose saved profile cannot be touched and whose disk holds
--- nothing else we could use.
local function MakeSeed(dbver)
    local build = SEEDS[dbver];
    if (not build) then
        error(format("DevSeed: no seed written for dbver %s", tostring(dbver)));
    end
    return build(UnitGUID("player"));
end

--- Run from `ADDON_LOADED` for Debind, ahead of Debind's own handler, and it answers three things
--- at once.
---
--- **The forced case is the one that matters.** With the addon at `dbver` 5 and the client's
--- profile at 6 there is no command to type, because typing one means being logged in and that
--- login is the problem. So the decision is made at load time, and it has to stand up with nothing
--- on disk at all.
---
--- **No reload needed.** `_G.DebindVars` is what came off disk and `InitDB` has not run yet, so
--- replacing it here means `MigrateDB` through `CleanUpDB` run as though this had always been the
--- data. That is exactly why the command below reloads instead of planting the seed where it was
--- typed.
---
--- **The displaced profile is not parked anywhere.** The seed lives in code and comes back on
--- demand, so there is nothing to lose by dropping it.
local function ApplyDevSeed()
    local db = _G.DebindVars;
    if (not db) then
        db = {};
        _G.DebindVars = db;
    end

    local settings = Bench.Settings("devSeed");
    local reason, dbver;
    if (settings.pending) then
        -- The request carries the `dbver` that was asked for, so an older one arrives here as an
        -- older one and `MigrateDB` runs on it for real. Cleared before the seed is built: if that
        -- dbver has no builder the `error` below kills this login, and a request left standing
        -- would kill every login after it too.
        dbver = settings.pending;
        settings.pending = nil;
        settings.pendingStorage = STORAGE_SEEDS[dbver] and dbver or nil;
        reason = format("asked for, dbver %d", dbver);
    elseif (db.dbver == nil) then
        reason = "nothing saved yet";
    elseif (db.dbver > Constants.DB_VERSION) then
        reason = "what is saved is newer than this build";
    else
        return;
    end

    _G.DebindVars = MakeSeed(dbver or Constants.DB_VERSION);
    DebindPrivate.DisplayMessage(format("Development seed planted (%s).", reason));
end

--- The Storage half, run from `ADDON_LOADED` for DebindStorage. **That addon loads on demand**, when a
--- window first needs it, and its saved table comes off disk only then: one put in place beside the
--- profile would be written over. So the request waits on disk (`pendingStorage`), for a later session
--- if no window opens in this one.
---
--- **Only the command asks for it.** A profile planted because nothing usable was saved leaves the
--- reader's snapshots alone.
local function ApplyStorageSeed()
    local settings = Bench.Settings("devSeed");
    local build = STORAGE_SEEDS[settings.pendingStorage];
    settings.pendingStorage = nil;
    if (build) then
        _G.DebindStorageVars = build(UnitGUID("player"));
    end
end

--- The `dbver`s this file has a builder for, low to high, as text for a message.
local function SeededVersions()
    local versions = {};
    for dbver in pairs(SEEDS) do
        tinsert(versions, dbver);
    end
    sort(versions);
    return table.concat(versions, ", ");
end

--- `/debbench seed`, or `/debbench seed <dbver>`.
---
--- **A `dbver` is asked for to reach a path only an old or a new profile reaches.** Without one
--- the seed is this build's own and `InitDB` has nothing to do with it. An older one lands where
--- an upgrading user's profile lands, so `MigrateDB` runs on data nobody hand wrote for the
--- occasion. A newer one lands where a downgrading user's lands and this build stands down
--- (`guarding-against-a-downgrade.md`), which is a state that otherwise takes two clients to
--- produce; a worktree cut from an older release can reach it because the later builders are still
--- in the copy of this file it carries.
---
--- **So the number is not clamped to what this build can read.** Both directions are the point,
--- and planting the current one is the way back out of either. This command is reachable while
--- Debind has stood down, because it is the bench's own and nothing in Debind gates it.
---
--- **The number is checked here rather than on the next login.** What is typed wrong is typed at
--- a prompt that can answer; the same mistake read back at load time comes out as an `error`
--- inside `InitDB`, with the window gone and the reason a line in the chat frame.
---
--- **The confirmation comes before the request is saved**, because that is the step that cannot be
--- taken back: what the request costs on the next login is whatever the client had.
local function HandleDevSeedCommand(rest)
    if (not Constants) then
        Bench.Print("Debind is not loaded, so there is nothing to seed.");
        return;
    end
    local dbver = Constants.DB_VERSION;
    if (rest ~= "") then
        dbver = tonumber(rest);
        if (not dbver or not SEEDS[dbver]) then
            Bench.Print(format("no seed written for dbver %s. Have: %s.", rest, SeededVersions()));
            return;
        end
    end

    StaticPopup_ShowCustomGenericConfirmation({
        text = format("Replace this account's Debind settings%s with the development seed for dbver %d?|n|nWhat is there now is deleted and cannot be brought back.",
            STORAGE_SEEDS[dbver] and " and everything in Storage" or "", dbver),
        callback = function()
            Bench.Settings("devSeed").pending = dbver;
            ReloadUI();
        end,
        acceptText = YES,
        cancelText = NO,
        showAlert = true,
        referenceKey = "DebindBenchSeed",
    });
end

Bench.AddCommand("seed", "replace this account's Debind settings with the development seed, at this build's dbver or the one given",
    HandleDevSeedCommand);

--- **This has to beat Debind's own `ADDON_LOADED` handler, and registration order is how.** The
--- client calls handlers in the order their frames registered, and this addon loads ahead of every
--- other one, so by the time the event for Debind arrives this frame has been listening since
--- before Debind existed and is called first -- which is the whole window, because Debind's handler
--- is what runs `InitDB`.
---
--- If that order ever came out the other way it would not be quiet: `InitDB` would build the
--- profile from what was on disk and the seeded one would never appear.
local loader = CreateFrame("Frame");
loader:RegisterEvent("ADDON_LOADED");
loader:SetScript("OnEvent", function(self, _, addonName)
    if (addonName == "DebindStorage") then
        self:UnregisterEvent("ADDON_LOADED");
        ApplyStorageSeed();
        return;
    end
    if (addonName ~= "Debind") then
        return;
    end

    -- Absent in a packaged Debind, which hands the bench nothing (`Debind/DebindBench.lua`): no
    -- profile of a build like that is this seed's to replace.
    DebindPrivate = Bench.debind;
    if (not DebindPrivate) then
        self:UnregisterEvent("ADDON_LOADED");
        return;
    end
    Constants = DebindPrivate.Constants;

    ApplyDevSeed();
end);
