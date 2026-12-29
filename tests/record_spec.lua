-- Folding a binding's unit conditions, and the record that comes out of one.
--
-- **`"@"` is the reason this fold exists.** It names the action's own target, so a binding that
-- also carries an explicit condition on that same unit writes the same key twice -- and without a
-- fold, `pairs` order decides which of the two survives. A condition disappearing at random is
-- what that looks like from the outside.
--
-- **The fold is `BuildUnitStates`, and the record goes out with what it folded**
-- (`binding.unitConditions`). The solver's columns are read off the same table, so a fold that
-- leaves nothing is a binding `CannotStand` calls dead, and what is asked here is that answer.

return function(DebindPrivate)
    local Constants = DebindPrivate.Constants;
    local shim = require("wow_shim");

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
            error(msg or "check failed", 2);
        end
    end

    local HELP = Constants.REACTION_HELP;
    local HARM = Constants.REACTION_HARM;
    local OTHER = Constants.REACTION_OTHER;

    --- One binding's unit conditions, folded. nil where the fold leaves nothing.
    local function fold(unit, units)
        local binding = { unit = unit, conditions = { units = units } };
        DebindPrivate.BuildUnitStates(binding);
        if (DebindPrivate.CannotStand(binding)) then
            return nil;
        end
        return binding.unitConditions;
    end

    --- How many units the fold left.
    local function size(folded)
        local n = 0;
        for _ in pairs(folded) do n = n + 1; end
        return n;
    end

    ---------------------------------------------------------------------------
    -- "@" and the unit it names
    ---------------------------------------------------------------------------

    -- **The one this fold was written for.** Both conditions are about `target`, and both have to
    -- survive: dropping either is a restriction the reader set and cannot see gone.
    test("\"@\" merges with an explicit condition on the same unit", function()
        local folded = fold("target", {
            ["@"] = { reaction = HELP },
            target = { dead = false },
        });
        check(folded, "the fold refused a pair that can be satisfied");
        check(size(folded) == 1, "units left: " .. size(folded));
        check(folded.target.reaction == HELP, "the reaction was lost");
        check(folded.target.dead == false, "the life condition was lost");
    end);

    -- Narrower wins. Two reaction masks that overlap fold to the overlap, not to either one.
    test("two reaction masks fold to what they share", function()
        local folded = fold("target", {
            ["@"] = { reaction = HELP + OTHER },
            target = { reaction = HELP + HARM },
        });
        check(folded.target.reaction == HELP,
            "reaction: " .. tostring(folded.target.reaction));
    end);

    -- **A `"@"` on an action with no target is asked of `target`** (`Units.lua`'s `ResolvedUnitOf`,
    -- `implementing-focus-and-self-cast.md` §3-6). The record still carries no unit, so the
    -- game places the cast; only the condition lands on `target`, folding with one set there by name.
    test("\"@\" with no target lands on target and folds with it", function()
        for _, unit in ipairs({ false, "" }) do
            local folded = fold(unit or nil, {
                ["@"] = { reaction = HELP },
                target = { dead = false },
                focus = { reaction = HARM },
            });
            local label = "unit=" .. tostring(unit or nil) .. ": ";
            check(folded, label .. "the fold refused a pair that can be satisfied");
            check(size(folded) == 2, label .. "units left: " .. size(folded));
            check(folded.target.reaction == HELP, label .. "the resolved target's reaction was lost");
            check(folded.target.dead == false, label .. "the target's own condition was lost");
            check(folded.focus.reaction == HARM, label .. "the focus condition went with it");
        end
    end);

    -- Two units are two entries. Nothing folds across units.
    test("conditions on different units stay apart", function()
        local folded = fold("target", {
            ["@"] = { reaction = HELP },
            focus = { dead = true },
        });
        check(size(folded) == 2, "units left: " .. size(folded));
        check(folded.target.reaction == HELP, "the target condition is missing");
        check(folded.focus.dead == true, "the focus condition is missing");
    end);

    -- A binding with no unit conditions folds to nothing, which is **not** the same answer as a
    -- fold that failed. The caller emits the first and skips the second.
    test("no unit conditions is an empty fold, not a refusal", function()
        local folded = fold("target", nil);
        check(folded ~= nil, "an unconditional binding was refused");
        check(size(folded) == 0, "units left: " .. size(folded));
    end);

    -- **`BuildUnitStates` runs on every `FillBinding`**, the window's calls included, so a fold that
    -- met two rows or carried a group allocated a table each time. A binding keeps one per unit and
    -- every refill writes into it.
    test("a refill writes into the table the fill before it left", function()
        local binding = { unit = "target", conditions = { units = {
            ["@"] = { reaction = HELP },
            target = { dead = false, group = Constants.UNITGROUP_PARTY },
        } } };
        DebindPrivate.BuildUnitStates(binding);
        local first = binding.unitConditions.target;
        DebindPrivate.BuildUnitStates(binding);
        check(binding.unitConditions.target == first, "the refill made a table of its own");
        check(first.reaction == HELP and first.dead == false
                and first.group == DebindPrivate.UnitGroupToCells(Constants.UNITGROUP_PARTY),
            "the refill left the wrong values");
    end);

    ---------------------------------------------------------------------------
    -- Role and frame types: the pointed frame's unit only
    ---------------------------------------------------------------------------

    local TANK, HEALER = Constants.ROLE_TANK, Constants.ROLE_HEALER;
    local GROUP, PLAYER = Constants.FRAMETYPE_GROUP, Constants.FRAMETYPE_PLAYER;

    -- **Nothing measures either on `target`**, so they are not a condition there and two rows that do
    -- not meet on them do not empty the binding. The menu puts them on `"@"`, which lands here on an
    -- action with no target.
    test("role and frame types on another unit are dropped, and the rest stays", function()
        local folded = fold(nil, {
            ["@"] = { role = TANK, frameTypes = PLAYER },
            target = { role = HEALER, frameTypes = GROUP, reaction = HELP },
        });
        check(folded, "two rows on target emptied the binding over axes nothing measures there");
        check(folded.target.role == nil, "role: " .. tostring(folded.target.role));
        check(folded.target.frameTypes == nil, "frame types: " .. tostring(folded.target.frameTypes));
        check(folded.target.reaction == HELP, "the reaction went with them");
    end);

    test("\"@\" on the pointed frame's unit meets that row on role and frame types", function()
        local folded = fold("unitframe", {
            ["@"] = { role = TANK + HEALER, frameTypes = GROUP + PLAYER },
            unitframe = { role = HEALER, frameTypes = GROUP },
        });
        check(folded, "the fold refused a pair that can be satisfied");
        check(folded.unitframe.role == HEALER, "role: " .. tostring(folded.unitframe.role));
        check(folded.unitframe.frameTypes == GROUP,
            "frame types: " .. tostring(folded.unitframe.frameTypes));
    end);

    test("two picked roles that do not meet leave nothing", function()
        check(fold("unitframe", {
            ["@"] = { role = TANK },
            unitframe = { role = HEALER },
        }) == nil, "a contradiction folded to something");
    end);

    -- **A row with no role picked still runs over frames that are not party or raid frames**, where
    -- no role is measured (`RoleLeavesNothing`). Meeting a picked role keeps that.
    test("a row with no role picked meets another as no role, not as nothing", function()
        local folded = fold("unitframe", {
            ["@"] = { role = 0 },
            unitframe = { role = TANK },
        });
        check(folded, "a binding that runs over other frames was emptied");
        check(folded.unitframe.role == 0, "role: " .. tostring(folded.unitframe.role));
    end);

    ---------------------------------------------------------------------------
    -- Folds that leave nothing
    ---------------------------------------------------------------------------

    -- Reactions with nothing in common. There is no unit that is both only friendly and only
    -- hostile, so the binding can never fire.
    test("reactions that do not overlap leave nothing", function()
        check(fold("target", {
            ["@"] = { reaction = HELP },
            target = { reaction = HARM },
        }) == nil, "a contradiction folded to something");
    end);

    -- Alive and dead at once.
    test("life asked both ways leaves nothing", function()
        check(fold("target", {
            ["@"] = { dead = true },
            target = { dead = false },
        }) == nil, "a contradiction folded to something");
    end);

    -- **`false` is "this unit is absent", and the absent point sits on no axis.** So it cannot
    -- meet a condition that constrains one.
    test("absent and constrained leave nothing", function()
        check(fold("target", {
            ["@"] = false,
            target = { reaction = HELP },
        }) == nil, "absent folded with a reaction condition");
    end);

    -- **But two conditions that both say absent agree**, and that has to come back as `false`.
    -- Written out rather than with `and false or`, which cannot return `false` -- the idiom
    -- answered "never" for the one case it was there to let through, and the binding was dropped
    -- with no issue reported anywhere.
    test("both saying absent folds to absent", function()
        local folded = fold("target", { ["@"] = false, target = false });
        check(folded, "two units both said absent and the fold refused them");
        check(folded.target == false, "target: " .. tostring(folded.target));
    end);

    ---------------------------------------------------------------------------
    -- The record
    ---------------------------------------------------------------------------

    --- The value a record would emit under one name, and whether it names it at all.
    local function fieldOf(record, name)
        for i = 1, record.fieldCount do
            if (record.fieldNames[i] == name) then
                return record.fieldValues[i], true;
            end
        end
        return nil, false;
    end

    local function recordFor(binding, isClickCast, holdsKey)
        binding.conditions = binding.conditions or {};
        DebindPrivate.BuildUnitStates(binding);
        check(not DebindPrivate.CannotStand(binding), "the binding's units fold to nothing");
        return DebindPrivate.BuildKeyRecord(binding, isClickCast, holdsKey,
            { fieldNames = {}, fieldValues = {}, fieldCount = 0, switches = {}, undefinedSwitches = {},
                setsSwitches = {} });
    end

    --- The spells the `known` tests below read, **stood up before the first record is built.**
    --- `Spells` builds its table once per specialization, so the first record to carry a
    --- `known` condition is what settles the table for the rest of the file.
    ---
    --- `levelLearned` is the level the book dates the spell at, against a character the shim puts
    --- at 80; `knownSpells` is what `[known:]` itself answers.
    for spellID, spell in pairs({
        [1000] = { levelLearned = 10, known = true },
        [1001] = { levelLearned = 10, known = false },
        [1002] = { levelLearned = 90, known = false },
    }) do
        shim.world.spellbook[spellID] = true;
        shim.world.spells[spellID] = { name = "Spell " .. spellID,
            levelLearned = spell.levelLearned };
        shim.world.knownSpells[spellID] = spell.known or nil;
    end

    -- **Press and hold is not a field any more**; the press works it out from the spell, and which
    -- branch a record is on rides on `holdsKey`, which every record carries. A click-cast record
    -- arrives through `delegate:Click(button)`, which carries no edge, so the wrapper's `if (down)`
    -- branch never runs -- and turning it on anyway makes the gate force `useOnKeyDown`, which
    -- sends the release of a spell nobody pressed (`SecureBindings.lua`).
    test("no record carries press and hold", function()
        local binding = {
            type = Constants.SPELL, value = 271466, unit = "unitframe", hover = true,
            castSpell = "Will of the Necropolis",
            clickframe = true, clickbutton = "deb1",
        };

        local held = recordFor(binding, false, true);
        local _, named = fieldOf(held, "pressAndHold");
        check(not named, "the key branch carried press and hold");
        check(held.holdsKey == true, "the key branch did not say so");

        local clickCast = recordFor(binding, true, false);
        check(clickCast.holdsKey == false, "the click-cast branch said it holds the key");
    end);

    -- **The spell the press will cast rides the record**, as the very value `*spell-` was baked
    -- with. The click path asks the client about that spell at the press, and asking by name is
    -- what follows an override: the name resolves to whatever it names right now.
    --
    -- **Only where there is one.** An item or a macro has no spell, and a field that is absent is
    -- what tells the click path not to ask.
    test("a spell binding carries the spell it will cast", function()
        local spell = recordFor({
            type = Constants.SPELL, value = 585, castSpell = "Renew",
            clickframe = true, clickbutton = "deb1",
        }, false, true);
        check(fieldOf(spell, "spell") == "Renew", "the spell did not ride the record");

        local item = recordFor({
            type = Constants.ITEM, value = 6948,
            clickframe = true, clickbutton = "deb1",
        }, false, true);
        local _, named = fieldOf(item, "spell");
        check(not named, "an item carried a spell");
    end);

    -- A `known` condition bakes **the whole macro conditional, brackets and all**, naming the
    -- action's own value. The click path hands that string straight to `SecureCmdOptionParse` and
    -- the poll uses the same string as a key in `States`; splitting it would either join it on
    -- every click or write the same fact down twice.
    test("a known condition bakes the conditional it will be parsed as", function()
        local record = recordFor({
            type = Constants.SPELL, value = 8936,
            clickframe = true, clickbutton = "deb1",
            conditions = { known = true },
        }, false, true);
        check(fieldOf(record, "known") == "[known:8936]",
            "known: " .. tostring(fieldOf(record, "known")));
    end);

    ---------------------------------------------------------------------------
    -- A `known` whose answer cannot move before the next rebuild
    ---------------------------------------------------------------------------

    -- The three branches of `baking-the-known-condition.md` §5. The table says only that
    -- the answer is fixed; what it *is* gets measured here with the same string the snippet would
    -- have used, so the two cannot part.
    --
    -- **Fixed is the spellbook's answer and not the character's knowledge.** A spell the book
    -- dates at or below the character's level cannot be forgotten, so it is settled at the
    -- rebuild; one dated above it is still one level-up away from flipping and stays an axis.

    local function knownRecord(spellID)
        return recordFor({
            type = Constants.SPELL, value = spellID,
            clickframe = true, clickbutton = "deb1",
            conditions = { known = true },
        }, false, true);
    end

    test("a fixed known that holds carries no axis at all", function()
        local record = knownRecord(1000);
        check(record ~= nil, "the record was dropped");
        local value, named = fieldOf(record, "known");
        check(not named, "known was carried anyway: " .. tostring(value));
    end);

    -- **Only a true is settled** (2026-09-23, owner). A buff or a cast can teach a spell or put one
    -- over another for a while, and a false baked at the rebuild would stand through the fight
    -- where nothing can be rebuilt.
    test("a fixed known that does not hold stays an axis", function()
        local record = knownRecord(1001);
        check(record ~= nil, "the record was dropped");
        check(fieldOf(record, "known") == "[known:Spell 1001]",
            "known: " .. tostring(fieldOf(record, "known")));
    end);

    test("a known the book dates above the character stays an axis", function()
        local record = knownRecord(1002);
        check(record ~= nil, "the record was dropped");
        check(fieldOf(record, "known") == "[known:Spell 1002]",
            "known: " .. tostring(fieldOf(record, "known")));
    end);

    -- A spell the book does not carry at all is the third case, and the test above at "a known
    -- condition bakes the conditional it will be parsed as" is it: 8936 is in no world here.

    -- The same three branches asked in a **name**, which is what the condition will store
    -- (`making-known-a-spell-name.md` §3-2). The level that settles it comes off the
    -- walk's name index, and the answer is measured with the string that would be baked.
    -- **The condition's own value is the question.** A name is what it stores, and the action it
    -- sits on is not what it asks about any more: an action on the base spell can ask about the
    -- talent that replaces it (`making-known-a-spell-name.md`).
    test("a known bakes the value it carries and not the action's spell", function()
        local record = recordFor({
            type = Constants.SPELL, value = 8936,
            clickframe = true, clickbutton = "deb1",
            conditions = { known = "Spell 1002" },
        }, false, true);
        check(fieldOf(record, "known") == "[known:Spell 1002]",
            "known: " .. tostring(fieldOf(record, "known")));
    end);

    test("the three branches answer the same when the known is asked by name", function()
        local Spells = DebindPrivate.Spells;
        check(Spells.SettleKnown("Spell 1000") == true,
            "holds: " .. tostring(Spells.SettleKnown("Spell 1000")));
        check(Spells.SettleKnown("Spell 1001") == nil,
            "does not hold, settled anyway: " .. tostring(Spells.SettleKnown("Spell 1001")));
        check(Spells.SettleKnown("Spell 1002") == nil,
            "above the character's level, settled anyway: "
            .. tostring(Spells.SettleKnown("Spell 1002")));
    end);

    -- **An action whose spell is not there says so**, though the rebuild no longer settles that answer and
    -- the press asks it again (`Spells.KnownMissing`). The spell above the character's level is not
    -- missing: the book cannot date it as fixed, and that answer is the press's.
    test("a known that does not hold reads as no spell, and one that holds does not", function()
        local function NoSpell(value)
            return DebindPrivate.ActionHasNoSpell({ type = Constants.SPELL, value = value, key = "F1", seq = 1,
                conditions = { known = true } });
        end
        check(NoSpell(1001) == true, "the spell that is not known was not called missing");
        check(NoSpell(1000) == false, "the spell that is known was called missing");
        check(NoSpell(1002) == false, "a spell the book does not date as fixed was called missing");
    end);

    -- An axis set to "no restriction" is not carried. It would be a comparison that is always true
    -- on a path that runs at every press.
    test("an axis set to everything is not carried", function()
        local record = recordFor({
            type = Constants.SPELL, value = 585,
            clickframe = true, clickbutton = "deb1",
            conditions = { groups = Constants.GROUP_ALL, forms = Constants.FORM_ALL },
        }, false, true);
        local _, groups = fieldOf(record, "groups");
        local _, forms = fieldOf(record, "forms");
        check(not groups, "an unrestricted group condition was carried");
        check(not forms, "an unrestricted form condition was carried");
    end);

    return T;
end
