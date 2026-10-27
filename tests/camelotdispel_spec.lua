-- **Camelot's two dispels, each with a lower and an upper spell** (`splitting-the-camelot-dispel.md`).
-- Run in the camelot world, whose character is a druid: `dispel2` is Abolish Poison then Cure
-- Poison there, the one type on this client with two entries a spec can stand up.
--
-- What is measured is what the key does, what the row says and what the tooltip lists, one entry per
-- binding: each binding asks about the spell it casts, the upper one is tried first, the row names
-- the spell a press would cast, and the tooltip names both.

return function(DebindPrivate, _, ctx)
    local Constants = DebindPrivate.Constants;
    local shim = require("wow_shim");
    --- The press is reached through the DEBUG eval hook, which the shipped shape does not carry
    --- (`eval_spec`); the checks that press a key stand down there and the rest still run.
    local shipped = ctx and ctx.shipped;
    local frames = require("wow_frames");
    local restricted = require("restricted");
    local castmod = require("castmod");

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

    local GUID = "Player-1-TESTGUID";
    local interp;
    local seq = 0;

    local function action(t)
        seq = seq + 1;
        t.seq = seq;
        return t;
    end

    local function Bind(actions)
        _G.DebindVars = {
            dbver = Constants.DB_VERSION,
            layers = { account = { GENERAL = { [0] = actions } } },
            characters = { [GUID] = { switches = {} } },
            migrated = {},
            switches = {},
        };
        DebindPrivate.InitDB();

        local mark = frames.mark();
        check(DebindPrivate.UpdateBindings(DebindPrivate.Constants.REBUILD.EVERYTHING, true) == true, "the rebuild declined");

        if (not interp) then
            interp = restricted.new(DebindPrivate, shim.world);
        else
            interp:replay(frames.since(mark));
        end
        interp:resetState();
        return interp;
    end

    --- Indexed without the self and focus twins, which ride on every action.
    local function recordField(key, index, field)
        local records = castmod.without(Constants, interp:recordsFor(key));
        check(records and records[index], key .. " has no record " .. index);
        return records[index][field];
    end

    --- The spell the winning record casts, nil for one that holds the key and casts nothing.
    local function firedSpell(key)
        local _, _, record = interp:evalKey(key);
        return record and record.spell;
    end

    local ABOLISH, CURE, REGROWTH = 2893, 8946, 8936;

    --- **Stood up whole at the start of every case**, so one that fails before its last line leaves
    --- nothing known or in the book for the next.
    local function druidWorld()
        shim.world.specIndex = 1;
        shim.world.spells[ABOLISH] = { name = "Abolish Poison", iconID = 136068 };
        shim.world.spells[CURE] = { name = "Cure Poison", iconID = 136067 };
        shim.world.spells[REGROWTH] = { name = "Regrowth" };
        for _, spellID in ipairs({ ABOLISH, CURE }) do
            shim.world.knownSpells[spellID] = nil;
            shim.world.spellbook[spellID] = nil;
        end
    end

    -- **The upper spell first, the lower behind it, and the key held behind both** while the reader
    -- has not asked for it to be handed on. Each binding asks about the spell it casts, so a press
    -- casts the upper one where it is known and the lower one where only that is.
    test("the second dispel casts the upper spell first, then the lower", function()
        druidWorld();
        Bind({
            action({ type = Constants.DISPEL2, key = "F1" }),
            action({ type = Constants.SPELL, key = "F1", value = REGROWTH }),
        });
        check(recordField("F1", 1, "known") == "[known:Abolish Poison]",
            "record 1 known: " .. tostring(recordField("F1", 1, "known")));
        check(recordField("F1", 2, "known") == "[known:Cure Poison]",
            "record 2 known: " .. tostring(recordField("F1", 2, "known")));
        check(recordField("F1", 3, "known") == nil,
            "the holding record asks: " .. tostring(recordField("F1", 3, "known")));
        check(recordField("F1", 3, "spell") == nil,
            "the holding record casts: " .. tostring(recordField("F1", 3, "spell")));

        if (not shipped) then
            check(firedSpell("F1") == nil, "with neither known the key was not held: "
                .. tostring(firedSpell("F1")));
            interp.state.known["Cure Poison"] = true;
            check(firedSpell("F1") == "Cure Poison",
                "with the lower known: " .. tostring(firedSpell("F1")));
            interp.state.known["Abolish Poison"] = true;
            check(firedSpell("F1") == "Abolish Poison",
                "with both known: " .. tostring(firedSpell("F1")));
            interp:resetState();
        end
        shim.world.specIndex = nil;
    end);

    -- **Handed on, the original is the lower spell's binding even while the row shows the upper.**
    -- It takes the last entry, since every derived binding stands ahead of it and the upper one
    -- has to come first. The row names what a press would cast now, the upper one once it is
    -- known; the original still asks about and casts the lower, or a press would cast the lower
    -- spell under the upper one's `known`.
    test("handed on, the upper spell comes first and each binding asks about its own", function()
        druidWorld();
        shim.world.knownSpells[ABOLISH] = true;
        local a = action({ type = Constants.DISPEL2, key = "F2", skipWhenUnusable = true });
        local binding = DebindPrivate.GetBindingInfoForAction(a);
        check(binding.spell == ABOLISH, "the row shows " .. tostring(binding.spell));
        check(binding.spellToCast == CURE, "the original casts " .. tostring(binding.spellToCast));
        check(DebindPrivate.KnownSpellAsked(binding) == "Cure Poison",
            "the original asks about " .. tostring(DebindPrivate.KnownSpellAsked(binding)));
        shim.world.knownSpells[ABOLISH] = nil;

        if (not shipped) then
            Bind({ a, action({ type = Constants.SPELL, key = "F2", value = REGROWTH }) });
            check(firedSpell("F2") == "Regrowth",
                "with neither known the key was not handed on: " .. tostring(firedSpell("F2")));
            interp.state.known["Cure Poison"] = true;
            check(firedSpell("F2") == "Cure Poison",
                "with the lower known: " .. tostring(firedSpell("F2")));
            interp.state.known["Cure Poison"] = nil;
            interp.state.known["Abolish Poison"] = true;
            check(firedSpell("F2") == "Abolish Poison",
                "with the upper known: " .. tostring(firedSpell("F2")));
            -- **Both known is the case that tells the order.** An original that took the upper
            -- spell put the lower one in front of it.
            interp.state.known["Cure Poison"] = true;
            check(firedSpell("F2") == "Abolish Poison",
                "with both known: " .. tostring(firedSpell("F2")));
            interp:resetState();
        end
        shim.world.specIndex = nil;
    end);

    -- **The row names the first spell known, and the last where none is** (2026-09-29, owner): the
    -- last is the one the character learns first.
    test("the row shows the first spell known, the last where none is", function()
        druidWorld();
        local a = action({ type = Constants.DISPEL2, key = "F3" });
        check(DebindPrivate.SpecSpells.SpellForType(Constants.DISPEL2) == CURE,
            "with neither known: " .. tostring(DebindPrivate.SpecSpells.SpellForType(Constants.DISPEL2)));
        local _, icon = DebindPrivate.NameAndIconForAction(a);
        check(icon == 136067, "row icon with neither known: " .. tostring(icon));

        shim.world.knownSpells[ABOLISH] = true;
        check(DebindPrivate.SpecSpells.SpellForType(Constants.DISPEL2) == ABOLISH,
            "with the upper known: " .. tostring(DebindPrivate.SpecSpells.SpellForType(Constants.DISPEL2)));
        _, icon = DebindPrivate.NameAndIconForAction(a);
        check(icon == 136068, "row icon with the upper known: " .. tostring(icon));
        shim.world.specIndex = nil;
    end);

    -- **The overview says the spell is not there only while no entry is known.** The original asks about
    -- the lower spell, and a druid who knows only the upper one still casts it from this key.
    --
    -- The world is stood up before the rebuild: `Spells` builds its table once, and a spell it
    -- cannot date is never called missing.
    test("the action is not called spell-less while another entry is known", function()
        druidWorld();
        shim.world.spells[ABOLISH].levelLearned = 26;
        shim.world.spells[CURE].levelLearned = 14;
        shim.world.spellbook[ABOLISH] = true;
        shim.world.spellbook[CURE] = true;

        shim.world.knownSpells[ABOLISH] = true;
        Bind({ action({ type = Constants.DISPEL2, key = "F4", skipWhenUnusable = true }) });
        local stored = DebindPrivate.CollectActionsForKey("F4")[1].action;
        check(DebindPrivate.ActionHasNoSpell(stored) == false, "called spell-less with the upper spell known");

        shim.world.knownSpells[ABOLISH] = nil;
        Bind({ action({ type = Constants.DISPEL2, key = "F4", skipWhenUnusable = true }) });
        stored = DebindPrivate.CollectActionsForKey("F4")[1].action;
        check(DebindPrivate.ActionHasNoSpell(stored) == true, "not called spell-less with neither known");
        shim.world.specIndex = nil;
    end);

    -- **The tooltip names every spell the action can cast** (2026-10-11, owner), whichever is known:
    -- the row draws one, and a tooltip naming only that one read as the key never casting the other.
    test("the tooltip names both dispels, known or not", function()
        druidWorld();
        local ActionTooltip = ctx.LoadDebindUI(DebindPrivate).ActionTooltip;
        local ok, err = pcall(function()
            Bind({ action({ type = Constants.DISPEL2, key = "F3" }) });
            local copy = DebindPrivate.CollectCopiesForKey("F3")[1].action;
            for _, known in ipairs({ false, true }) do
                shim.world.knownSpells[ABOLISH] = known or nil;
                local texts = {};
                for i, line in ipairs(ActionTooltip.Lines(copy, {})) do
                    texts[i] = line.text or "";
                end
                local text = table.concat(texts, " | ");
                check(text:find("Abolish Poison", 1, true) and text:find("Cure Poison", 1, true),
                    "upper known " .. tostring(known) .. ": " .. text);
            end
        end);
        shim.world.knownSpells[ABOLISH] = nil;
        shim.world.specIndex = nil;
        if (not ok) then
            error(err, 0);
        end
    end);

    return T;
end
