-- Putting another entry (type, value, props) onto stored actions: `ReplaceActions` in `Profile.lua`.
--
-- **What this file guards is the line between what stays and what goes**
-- (`changing-what-an-action-does.md`). The key, the place in the key group and the other conditions stay;
-- `known` and a unit the new type cannot take go. Both can be wrong without the screen showing it: a
-- condition left behind is drawn on the row and does not go out with the key, and what should have gone
-- and did not leaves an old name standing on the new type.
--
-- The other half is the write itself: one call is one write however many actions it names, nothing is
-- written when any item is refused, and the key groups are numbered again.

return function(DebindPrivate)
    local T = { passed = 0, failures = {} };

    local function test(name, fn)
        local ok, err = pcall(fn);
        if (ok) then
            T.passed = T.passed + 1;
        else
            T.failures[#T.failures + 1] = name .. ": " .. tostring(err);
        end
    end

    local function check(cond, msg)
        if (not cond) then
            error(msg or "assertion failed", 2);
        end
    end

    local function Raises(fn, fragment)
        local ok, err = pcall(fn);
        check(not ok, "it did not raise");
        check(tostring(err):find(fragment, 1, true), "it raised something else: " .. tostring(err));
    end

    local Constants = DebindPrivate.Constants;
    local Copies = require("copies")(DebindPrivate);
    local Signals = DebindPrivate.Signals;

    local ME = "Player-1-REPLACE";
    _G.UnitGUID = function() return ME; end

    local announced = 0;
    local listener = {};
    Signals:RegisterCallback(Signals.Event.OnProfileChanged, function()
        announced = announced + 1;
    end, listener);

    --- A fresh profile with `actions` in layer 1. Answers the stored array.
    local function Load(actions)
        _G.DebindVars = {
            dbver = Constants.DB_VERSION,
            options = {},
            layers = { account = { GENERAL = { [0] = actions } } },
            characters = { [ME] = { switches = {} } },
            migrated = {},
            switches = { account = { GENERAL = { [0] = {} } } },
        };
        DebindPrivate.InitDB();
        announced = 0;
        return DebindPrivate.GetProfileLayer(1).actions;
    end

    --- A spell bound with everything a replacement must not touch, on a key shared with one more action
    --- so its place in the group can be told. Answers the stored action.
    local function BoundSpell()
        local actions = Load({
            { type = Constants.SPELL, value = 5185, key = "SHIFT-Q", seq = 1, arrivalID = 3,
                conditions = { combat = true } },
            {
                type = Constants.SPELL,
                value = 774,
                name = "Rejuvenation",
                icon = 136081,
                key = "SHIFT-Q",
                seq = 2,
                unit = "focus",
                priority = 7,
                arrivalID = 3,
                casting = { hoverCast = "cast" },
                conditions = { combat = true, known = "Nature's Call" },
            },
        });
        return actions[2];
    end

    --- One stored action alone in layer 1.
    local function Stored(action)
        return Load({ action })[1];
    end

    local function Replace(...)
        return Copies.Replace(...);
    end

    ---------------------------------------------------------------------------
    -- What stays and what goes
    ---------------------------------------------------------------------------

    test("the key, the place and the other conditions stay", function()
        local action = BoundSpell();
        Replace(action, Constants.ITEM, 5512);

        check(action.key == "SHIFT-Q", "key: " .. tostring(action.key));
        check(action.seq == 2, "seq: " .. tostring(action.seq));
        check(action.priority == 7, "priority: " .. tostring(action.priority));
        check(action.arrivalID == 3, "arrivalID: " .. tostring(action.arrivalID));
        check(action.casting.hoverCast == "cast", "casting changed");
        check(action.conditions.combat == true, "the combat condition went");
    end);

    test("the type and the value are overwritten", function()
        local action = BoundSpell();
        Replace(action, Constants.ITEM, 5512);

        check(action.type == Constants.ITEM, "type: " .. tostring(action.type));
        check(action.value == 5512, "value: " .. tostring(action.value));
    end);

    test("the name and the icon go when none are given", function()
        local action = BoundSpell();
        Replace(action, Constants.ITEM, 5512);

        check(action.name == nil, "name stayed: " .. tostring(action.name));
        check(action.icon == nil, "icon stayed: " .. tostring(action.icon));
    end);

    test("a type that has to store its name and icon gets them from props", function()
        local action = BoundSpell();
        Replace(action, Constants.PETACTION, "Growl", { name = "Growl!", icon = 132270 });

        check(action.name == "Growl!", "name: " .. tostring(action.name));
        check(action.icon == 132270, "icon: " .. tostring(action.icon));
    end);

    -- The catalog's name and icon are what a list draws and are not stored (`changing-what-an-action-does.md`):
    -- spells, mounts and macros are resolved when drawn, and a stored one would go stale. A name dropped
    -- without a word would leave a pet command stored with none, so the entry refuses it and says where a
    -- type that stores one puts it.
    test("an entry carrying a key of its own besides type, value and props is refused by name", function()
        local action = BoundSpell();
        for _, field in ipairs({ "name", "icon", "subName", "spellID", "tooltipText", "key", "conditions" }) do
            Raises(function()
                DebindPrivate.ReplaceActions({ {
                    copy = DebindPrivate.CopyOfAction(action),
                    entry = { type = Constants.SPELL, value = 8936, [field] = 1 },
                } });
            end, "entry cannot carry " .. field);
        end
        Raises(function()
            DebindPrivate.ReplaceActions({ {
                copy = DebindPrivate.CopyOfAction(action),
                entry = { type = Constants.SPELL, value = 8936, name = "Regrowth" },
            } });
        end, "puts them in props");
        check(action.value == 774 and action.name == "Rejuvenation", "something was written");
        check(announced == 0, "announced " .. announced .. " times");
    end);

    test("known goes even from one spell to another", function()
        local action = BoundSpell();
        Replace(action, Constants.SPELL, 8936);

        check(action.conditions.known == nil, "known stayed: " .. tostring(action.conditions.known));
    end);

    test("the conditions table goes with its last condition", function()
        local action = Stored({ type = Constants.SPELL, value = 774, key = "F1", seq = 1,
            conditions = { known = "Nature's Call" } });
        Replace(action, Constants.SPELL, 8936);

        check(action.conditions == nil, "an empty conditions table stayed");
    end);

    test("a unit stays on a type that can take it", function()
        local action = BoundSpell();
        Replace(action, Constants.ITEM, 5512);

        check(action.unit == "focus", "unit: " .. tostring(action.unit));
    end);

    test("a unit goes from a type that cannot take one", function()
        local action = BoundSpell();
        Replace(action, Constants.MOUNT, 6);

        check(Constants.TYPES_WITH_UNIT[Constants.MOUNT] == nil, "the mount premise is broken");
        check(action.unit == nil, "unit stayed: " .. tostring(action.unit));
    end);

    test("replacing with a type that refuses the unit drops it", function()
        local action = BoundSpell();
        action.unit = "none";
        Replace(action, Constants.PETACTION, "PET_ATTACK");

        check(action.unit == nil, "unit left: " .. tostring(action.unit));
    end);

    -- The type alone does not settle it: an action button takes a unit, and a stance button is pressed by
    -- a click that carries none. The binding asks `ActionTakesUnit`, and so does this.
    test("a unit goes when the same type holds a value that cannot carry one", function()
        local action = BoundSpell();
        Replace(action, Constants.ACTIONBUTTON, "SHAPESHIFTBUTTON1");

        check(Constants.TYPES_WITH_UNIT[Constants.ACTIONBUTTON] == true, "the action button premise is broken");
        check(action.unit == nil, "unit stayed: " .. tostring(action.unit));
    end);

    -- **This case measures only that values are not merged.** `ReplaceActions` does not read
    -- `SPEC_RESOLVED_TYPES`: those three have no value because the catalog sends none, and what is
    -- asked here is that a value not sent leaves no old one behind.
    test("a value not given leaves no old value", function()
        local action = BoundSpell();
        Replace(action, Constants.DISPEL);

        check(action.type == Constants.DISPEL, "type: " .. tostring(action.type));
        check(action.value == nil, "value stayed: " .. tostring(action.value));
    end);

    -- **What the new type cannot hold goes the moment the type changes**, not at the next logout: the
    -- action can be exported before then, and the string carries whatever it holds.
    test("a resurrection replaced by a spell keeps none of its switches", function()
        local action = Stored({ type = Constants.RESURRECT, key = "F1", seq = 1,
            noTargetMassRez = false, battleRezOutOfCombat = true });
        Replace(action, Constants.SPELL, 8936);

        check(action.noTargetMassRez == nil, "noTargetMassRez: " .. tostring(action.noTargetMassRez));
        check(action.battleRezOutOfCombat == nil, "battleRezOutOfCombat: " .. tostring(action.battleRezOutOfCombat));
    end);

    test("a dispel replaced by a spell keeps no Spell to Cast", function()
        local action = Stored({ type = Constants.DISPEL, key = "F1", seq = 1, skipWhenUnusable = true });
        Replace(action, Constants.SPELL, 8936);

        check(action.skipWhenUnusable == nil, "skipWhenUnusable: " .. tostring(action.skipWhenUnusable));
    end);

    -- The negative half: a type that holds the field keeps the reader's answer.
    test("a dispel replaced by a resurrection keeps Spell to Cast", function()
        local action = Stored({ type = Constants.DISPEL, key = "F1", seq = 1, skipWhenUnusable = true });
        Replace(action, Constants.RESURRECT);

        check(action.skipWhenUnusable == true, "skipWhenUnusable: " .. tostring(action.skipWhenUnusable));
    end);

    -- The pin belongs to the spell it was set on. Another spell in the action's place keeps everything else
    -- about the action, and a pin carried across would hold the new spell at another spell's rank.
    test("another spell in the action's place drops the pin and the stored id", function()
        local action = Stored({ type = Constants.SPELL, value = "Regrowth", key = "F1", seq = 1,
            pinnedSpell = 5186, resolvedSpellID = 8936 });
        Replace(action, Constants.SPELL, 774);

        check(action.pinnedSpell == nil, "the pin stayed on the new spell");
        check(action.resolvedSpellID == nil, "the stored id stayed: " .. tostring(action.resolvedSpellID));
    end);

    -- **A spell goes in on its first rank** (`keeping-a-pinned-rank-apart-from-the-spell.md` section 5),
    -- whichever rank it was picked or dropped as, so two actions of one spell store one id.
    test("a spell goes in on its first rank", function()
        local spells = DebindPrivate.CamelotSpells;
        DebindPrivate.CamelotSpells = { [686] = { 1 }, [705] = 686 };
        local stored = Load({
            { type = Constants.SPELL, value = 1, key = "F1", seq = 1 },
            { type = Constants.SPELL, value = 1, key = "F2", seq = 1 },
            { type = Constants.SPELL, value = 1, key = "F3", seq = 1 },
            { type = Constants.SPELL, value = 1, key = "F4", seq = 1 },
        });
        local ok, err = pcall(function()
            Replace(stored[1], Constants.SPELL, 705);
            Replace(stored[2], Constants.SPELL, 686);
            Replace(stored[3], Constants.SPELL, 424242);
            Replace(stored[4], Constants.ITEM, 705);
        end);
        DebindPrivate.CamelotSpells = spells;
        check(ok, tostring(err));
        check(stored[1].value == 686, "a higher rank: " .. tostring(stored[1].value));
        check(stored[2].value == 686, "the first rank: " .. tostring(stored[2].value));
        check(stored[3].value == 424242, "an id the table does not know: " .. tostring(stored[3].value));
        check(stored[4].value == 705, "an item: " .. tostring(stored[4].value));
    end);

    test("the unit in props is written onto the action", function()
        local action = Stored({ type = Constants.SPELL, value = 1, key = "F1", seq = 1 });
        Replace(action, Constants.SPELL, 585, { unit = "mouseover" });

        check(action.unit == "mouseover", "unit: " .. tostring(action.unit));
    end);

    -- The conditions, the importance and the casting options belong to the action and not to the entry:
    -- an entry replaces what the action does, so it can only bring what that type has to store.
    test("an action keeps its conditions, importance and casting options, whatever the entry's props say", function()
        local action = BoundSpell();
        for _, field in ipairs({ "conditions", "priority", "casting" }) do
            Raises(function()
                Replace(action, Constants.ITEM, 5512, { [field] = {} });
            end, "props cannot carry " .. field);
        end
        check(action.conditions.combat == true and action.priority == 7 and action.casting.hoverCast == "cast",
            "something was written");
        check(announced == 0, "announced " .. announced .. " times");
    end);

    ---------------------------------------------------------------------------
    -- The write
    ---------------------------------------------------------------------------

    --- `value=seq` for each action in the array, so a failure shows the numbers.
    local function Seqs(actions)
        local list = {};
        for i = 1, #actions do
            list[i] = tostring(actions[i].value) .. "=" .. tostring(actions[i].seq);
        end
        return table.concat(list, ",");
    end

    test("several actions are one write, each with the entry of its own", function()
        local stored = Load({
            { type = Constants.SPELL, value = 1, key = "F1", seq = 1 },
            { type = Constants.SPELL, value = 2, key = "F2", seq = 1 },
        });
        local copies = { DebindPrivate.CopyOfAction(stored[1]), DebindPrivate.CopyOfAction(stored[2]) };
        DebindPrivate.ReplaceActions({
            { copy = copies[1], entry = { type = Constants.ITEM, value = 10 } },
            { copy = copies[2], entry = { type = Constants.SPELL, value = 20 } },
        });

        check(stored[1].type == Constants.ITEM and stored[1].value == 10, "the first: " .. tostring(stored[1].value));
        check(stored[2].type == Constants.SPELL and stored[2].value == 20, "the second: " .. tostring(stored[2].value));
        check(announced == 1, "announced " .. announced .. " times");
    end);

    test("the copies follow the write", function()
        local action = BoundSpell();
        local copy = DebindPrivate.CopyOfAction(action);
        Replace(action, Constants.ITEM, 5512);

        check(copy.type == Constants.ITEM and copy.value == 5512, "the copy did not follow");
        check(copy.conditions.known == nil, "the copy kept known");
    end);

    -- A type that leaves a condition behind moves the action between the bands the order is made of, and
    -- the numbers are only right once the group is numbered again.
    test("the key group is numbered again, once, after the whole write", function()
        local stored = Load({
            { type = Constants.SPELL, value = 1, key = "F1", seq = 1, conditions = { known = "Alpha" } },
            { type = Constants.SPELL, value = 2, key = "F1", seq = 2, conditions = { combat = true } },
            { type = Constants.SPELL, value = 3, key = "F1", seq = 3 },
        });
        check(Seqs(stored) == "1=1,2=2,3=3", "the setup: " .. Seqs(stored));
        Replace(stored[1], Constants.ITEM, 9);

        local bySeq = {};
        for i = 1, #stored do
            bySeq[stored[i].seq] = stored[i].value;
        end
        check(bySeq[1] == 2 and bySeq[2] == 9 and bySeq[3] == 3, "numbers: " .. Seqs(stored));
    end);

    test("a bad entry writes nothing at all, not even for the items before it", function()
        local stored = Load({
            { type = Constants.SPELL, value = 1, key = "F1", seq = 1 },
            { type = Constants.SPELL, value = 2, key = "F2", seq = 1 },
        });
        local copies = { DebindPrivate.CopyOfAction(stored[1]), DebindPrivate.CopyOfAction(stored[2]) };
        Raises(function()
            DebindPrivate.ReplaceActions({
                { copy = copies[1], entry = { type = Constants.ITEM, value = 10 } },
                { copy = copies[2], entry = { type = "no such type", value = 20 } },
            });
        end, "ReplaceActions: not in the stored shape");

        check(stored[1].type == Constants.SPELL and stored[1].value == 1, "the first item was written");
        check(stored[2].type == Constants.SPELL and stored[2].value == 2, "the second item was written");
        check(announced == 0, "announced " .. announced .. " times");
    end);

    test("an action deleted since the copy was made is skipped and the rest is written", function()
        local stored = Load({
            { type = Constants.SPELL, value = 1, key = "F1", seq = 1 },
            { type = Constants.SPELL, value = 2, key = "F2", seq = 1 },
        });
        local gone, live = DebindPrivate.CopyOfAction(stored[1]), DebindPrivate.CopyOfAction(stored[2]);
        DebindPrivate.DeleteActions({ gone });
        announced = 0;
        DebindPrivate.ReplaceActions({
            { copy = gone, entry = { type = Constants.ITEM, value = 10 } },
            { copy = live, entry = { type = Constants.ITEM, value = 20 } },
        });

        check(stored[1].type == Constants.ITEM and stored[1].value == 20, "the live action was not written");
        check(announced == 1, "announced " .. announced .. " times");
    end);

    -- Whether a call raises must not depend on a race with deletion: a menu defect that shows only when the
    -- action under the menu happened to be deleted a moment before would show once in a hundred presses.
    test("a bad entry for an action deleted since the copy was made raises, and nothing is written for the rest", function()
        local stored = Load({
            { type = Constants.SPELL, value = 1, key = "F1", seq = 1 },
            { type = Constants.SPELL, value = 2, key = "F2", seq = 1 },
        });
        local liveAction = stored[2];
        local gone, live = DebindPrivate.CopyOfAction(stored[1]), DebindPrivate.CopyOfAction(stored[2]);
        DebindPrivate.DeleteActions({ gone });
        announced = 0;
        local function Replacing(bad)
            return function()
                DebindPrivate.ReplaceActions({
                    { copy = gone, entry = bad },
                    { copy = live, entry = { type = Constants.ITEM, value = 20 } },
                });
            end;
        end
        Raises(Replacing({ type = Constants.ITEM, value = 10, props = { key = "F1" } }), "props cannot carry key");
        Raises(Replacing({ type = Constants.ITEM, value = 10, name = "x" }), "entry cannot carry name");
        Raises(Replacing({ value = 10 }), "ReplaceActions: not in the stored shape");
        check(liveAction.type == Constants.SPELL and liveAction.value == 2, "the live action was written");
        check(announced == 0, "announced " .. announced .. " times");
    end);

    -- A press on a menu whose every action was deleted ends like a press that changes nothing.
    test("a list of actions all deleted since the copies were made writes nothing and announces nothing", function()
        local stored = Load({ { type = Constants.SPELL, value = 1, key = "F1", seq = 1 } });
        local gone = DebindPrivate.CopyOfAction(stored[1]);
        DebindPrivate.DeleteActions({ gone });
        announced = 0;
        DebindPrivate.ReplaceActions({ { copy = gone, entry = { type = Constants.ITEM, value = 10 } } });
        check(announced == 0, "announced " .. announced .. " times");
    end);

    test("an empty list writes nothing and announces nothing", function()
        Load({ { type = Constants.SPELL, value = 1, key = "F1", seq = 1 } });
        DebindPrivate.ReplaceActions({});
        check(announced == 0, "announced " .. announced .. " times");
    end);

    ---------------------------------------------------------------------------
    -- What it refuses, before anything is written
    ---------------------------------------------------------------------------

    test("an item that is not a copy with an entry raises", function()
        local stored = Load({ { type = Constants.SPELL, value = 1, key = "F1", seq = 1 } });
        local copy = DebindPrivate.CopyOfAction(stored[1]);
        Raises(function() DebindPrivate.ReplaceActions(nil); end, "ReplaceActions: the list is no table");
        Raises(function() DebindPrivate.ReplaceActions({ copy }); end, "ReplaceActions: item 1 is not");
        Raises(function() DebindPrivate.ReplaceActions({ { copy = copy } }); end, "ReplaceActions: item 1 is not");
        check(stored[1].value == 1 and announced == 0, "something was written");
    end);

    test("a table CopyOfAction did not hand out raises", function()
        local stored = Load({ { type = Constants.SPELL, value = 1, key = "F1", seq = 1 } });
        Raises(function()
            DebindPrivate.ReplaceActions({ { copy = stored[1], entry = { type = Constants.ITEM, value = 2 } } });
        end, "ReplaceActions: a table CopyOfAction did not hand out");
        check(stored[1].value == 1 and announced == 0, "something was written");
    end);

    test("one action named twice raises, since the last entry would win without anyone saying so", function()
        local stored = Load({ { type = Constants.SPELL, value = 1, key = "F1", seq = 1 } });
        local copy = DebindPrivate.CopyOfAction(stored[1]);
        Raises(function()
            DebindPrivate.ReplaceActions({
                { copy = copy, entry = { type = Constants.ITEM, value = 2 } },
                { copy = copy, entry = { type = Constants.ITEM, value = 3 } },
            });
        end, "ReplaceActions: an action appears twice");
        check(stored[1].value == 1 and announced == 0, "something was written");
    end);

    test("props that are no table, or carry anything but a name, an icon and a unit, are refused by name", function()
        local stored = Load({ { type = Constants.SPELL, value = 1, key = "F1", seq = 1 } });
        local copy = DebindPrivate.CopyOfAction(stored[1]);
        local function Replacing(props)
            return function()
                DebindPrivate.ReplaceActions({ { copy = copy, entry = { type = Constants.ITEM, value = 2, props = props } } });
            end;
        end
        Raises(Replacing("unit"), "ReplaceActions: props is no table");
        for _, field in ipairs({ "key", "seq", "arrivalID", "layerID", "type", "value", "conditions", "priority", "casting",
                "disabled", "pinnedSpell" }) do
            Raises(Replacing({ [field] = 1 }), "props cannot carry " .. field);
        end
        for _, field in ipairs({ "name", "icon", "unit" }) do
            check(pcall(Replacing({ [field] = field == "icon" and 1 or "x" })), field .. " was refused");
        end
        check(announced == 3, "announced " .. announced .. " times");
    end);

    ---------------------------------------------------------------------------
    -- What replacing would take (ReplaceLosses), asked before it is written
    ---------------------------------------------------------------------------

    local function Losses(action, type, value, props)
        local lost = DebindPrivate.UIDoor.ReplaceLosses(DebindPrivate.CopyOfAction(action), { type = type, value = value, props = props });
        table.sort(lost);
        return table.concat(lost, ",");
    end

    test("losses: a spell's known condition goes when it becomes an item and its unit stays, and nothing is written", function()
        local action = BoundSpell();
        check(Losses(action, Constants.ITEM, 5512) == "known", Losses(action, Constants.ITEM, 5512));
        check(action.type == Constants.SPELL and action.unit == "focus" and action.conditions.known == "Nature's Call",
            "asking wrote");
        check(announced == 0, "asking announced a write");
    end);

    --- Runs `fn` as on a client whose spells have ranks, where a pinned rank is read
    --- (`PinnedSpellOf`). The world here is retail's.
    local function WithRanks(fn)
        DebindPrivate.Client.SPELLS_HAVE_RANKS = true;
        local ok, err = pcall(fn);
        DebindPrivate.Client.SPELLS_HAVE_RANKS = false;
        if (not ok) then
            error(err, 0);
        end
    end

    test("losses: a spell becoming a spell loses its pinned rank and its known, and keeps its unit", function()
        local action = Stored({ type = Constants.SPELL, value = 774, key = "F1", seq = 1, unit = "focus", pinnedSpell = 774,
            conditions = { known = 774 } });
        WithRanks(function()
            check(Losses(action, Constants.SPELL, 5185) == "known,pinnedSpell", Losses(action, Constants.SPELL, 5185));
        end);
        -- Where no pin is read there is no menu the reader could have found it in.
        check(Losses(action, Constants.SPELL, 5185) == "known", "without ranks: " .. Losses(action, Constants.SPELL, 5185));
    end);

    test("losses: the unit goes to a type that cannot take it", function()
        local action = Stored({ type = Constants.SPELL, value = 774, key = "F1", seq = 1, unit = "focus" });
        check(Losses(action, Constants.GIVEBACK) == "unit", Losses(action, Constants.GIVEBACK));
    end);

    -- The case a copy of the rule would get wrong: DropFieldsTheTypeCannotHold would keep a known of true on
    -- a spec-resolved type as skipWhenUnusable, but the write clears it first.
    test("losses: a known of true is lost to a spec-resolved type too, and no skip appears in its place", function()
        local action = Stored({ type = Constants.SPELL, value = 774, key = "F1", seq = 1, conditions = { known = true } });
        check(Losses(action, Constants.DISPEL) == "known", Losses(action, Constants.DISPEL));
        Replace(action, Constants.DISPEL);
        check(action.skipWhenUnusable == nil, "the write kept it as a skip");
    end);

    test("losses: the resurrect options and the skip go to a type that holds neither", function()
        local action = Stored({ type = Constants.RESURRECT, key = "F1", seq = 1, noTargetMassRez = true,
            battleRezOutOfCombat = true, skipWhenUnusable = true });
        check(Losses(action, Constants.SPELL, 774) == "battleRezOutOfCombat,noTargetMassRez,skipWhenUnusable",
            Losses(action, Constants.SPELL, 774));
        check(Losses(action, Constants.RESURRECT) == "", "to its own type: " .. Losses(action, Constants.RESURRECT));
    end);

    -- What the action does is what a replace changes: a custom macro's text, name and icon are not settings it loses.
    test("losses: a custom macro replaced by another type loses nothing named, its text, name and icon included", function()
        local action = Stored({ type = Constants.MACROTEXT, value = "/cast A", key = "F1", seq = 1, name = "Burst", icon = 135000 });
        check(Losses(action, Constants.SPELL, 774) == "", Losses(action, Constants.SPELL, 774));
        check(Losses(action, Constants.MACROTEXT, "/cast B") == "", Losses(action, Constants.MACROTEXT, "/cast B"));
    end);

    -- The fields of a stored action that are no setting of the reader's: the entry, which is what a replace
    -- changes, and what the core keeps for itself. Every other field the core stores (KEYS_TO_SAVE) counts as a
    -- setting, a field added there included, until it is put here.
    local NOT_SETTINGS = { type = true, value = true, name = true, icon = true, resolvedSpellID = true, formerly = true };

    test("losses: what is taken for no setting is a field the core stores", function()
        for field in pairs(NOT_SETTINGS) do
            check(DebindPrivate.KEYS_TO_SAVE[field], field .. " is not stored");
        end
    end);

    --- Every field `action` holds, and every field inside its `conditions` and `casting`, as a set of names:
    --- `field`, or `conditions.name`.
    local function FieldsOf(action)
        local fields = {};
        for field, value in pairs(action) do
            if (type(value) == "table" and (field == "conditions" or field == "casting")) then
                for name in pairs(value) do
                    fields[field .. "." .. name] = name;
                end
            else
                fields[field] = field;
            end
        end
        return fields;
    end

    -- Actions holding the settings their types keep, and what each is replaced by. A setting the write takes
    -- that the question does not name is what goes red here, whichever function took it.
    local FROM = {
        { type = Constants.SPELL, value = 774, pinnedSpell = 774, unit = "focus", conditions = { combat = true, known = "Nature's Call" } },
        { type = Constants.SPELL, value = "Rejuvenation", resolvedSpellID = 774 },
        { type = Constants.DISPEL, skipWhenUnusable = true, unit = "focus" },
        { type = Constants.RESURRECT, noTargetMassRez = true, battleRezOutOfCombat = true, skipWhenUnusable = true },
        { type = Constants.MACROTEXT, value = "/cast A", name = "Burst", icon = 135000 },
        { type = Constants.ITEM, value = 5512, unit = "focus" },
    };
    local TO = {
        { Constants.SPELL, 5185 }, { Constants.ITEM, 5512 }, { Constants.DISPEL }, { Constants.RESURRECT },
        { Constants.GIVEBACK }, { Constants.MACROTEXT, "/cast B" },
    };

    local function EverySettingIsNamed()
        for i, from in ipairs(FROM) do
            for _, to in ipairs(TO) do
                local template = { key = "F1", seq = 1, priority = 7, arrivalID = 3, disabled = true,
                    casting = { hoverCast = "cast" }, conditions = { combat = true } };
                for field, value in pairs(from) do
                    template[field] = value;
                end
                local action = Stored(template);
                local before = FieldsOf(action);
                local named = {};
                for _, code in ipairs(DebindPrivate.UIDoor.ReplaceLosses(DebindPrivate.CopyOfAction(action), { type = to[1], value = to[2] })) do
                    check(not named[code], "named twice: " .. code);
                    named[code] = true;
                end
                Replace(action, to[1], to[2]);
                local after = FieldsOf(action);
                local case = "from " .. i .. " to " .. tostring(to[1]) .. ": ";
                local gone = {};
                for path, name in pairs(before) do
                    if (after[path] == nil and not NOT_SETTINGS[path] and path ~= "conditions" and path ~= "casting") then
                        gone[name] = true;
                        check(named[name], case .. path .. " went and was not named");
                    end
                end
                for code in pairs(named) do
                    check(gone[code], case .. code .. " was named and did not go");
                end
            end
        end
    end

    test("losses: every setting the write takes is named, and nothing it keeps is", function()
        WithRanks(EverySettingIsNamed);
    end);

    test("losses: an entry outside the contract and a table that is no copy raise", function()
        local action = Stored({ type = Constants.SPELL, value = 774, key = "F1", seq = 1 });
        local UI = DebindPrivate.UIDoor;
        Raises(function() UI.ReplaceLosses(DebindPrivate.CopyOfAction(action), { type = Constants.ITEM, value = 1, key = "x" }); end,
            "the entry cannot carry key");
        Raises(function() UI.ReplaceLosses(action, { type = Constants.ITEM, value = 1 }); end, "CopyOfAction");
    end);

    return T;
end
