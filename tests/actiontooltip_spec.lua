-- What the overview's action tooltip says (`DebindUI/Frames/ActionTooltip.lua`): the lines an action
-- gets, the lines of the row's two marks, and how `Show` and `Hide` put them on a tooltip. The lines
-- are a table, so what is asked here is the table itself: which lines, in which order, of which kind.
-- No WoW client needed.
--
-- **What is asked here is what the reader ends up looking at**, not which flag was set. The flags
-- have their own coverage (`issue_spec.lua`, `hovertwin_spec.lua`); what those cannot see is a
-- reason that is computed correctly and then not written down, or written down on the wrong line.

return function(DebindPrivate, _, ctx)
    local Constants = DebindPrivate.Constants;
    local L = DebindPrivate.L;
    local shim = require("wow_shim");
    local DebindUI = ctx.LoadDebindUI(DebindPrivate);
    local ActionTooltip = DebindUI.ActionTooltip;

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

    local ME = "Player-1-ACTIONTOOLTIP";

    --- Loads a profile holding `actions` in the account's General layer, or in `cell` of the account
    --- (`{ class, spec }`) when one is given, and rebuilds.
    local function Bind(actions, switches, cell)
        _G.UnitGUID = function() return ME; end
        local account = { GENERAL = { [0] = cell and {} or actions } };
        if (cell) then
            account[cell[1]] = { [cell[2]] = actions };
        end
        _G.DebindVars = {
            dbver = Constants.DB_VERSION,
            layers = { account = account, [ME] = { [Constants.PLAYER_CLASS] = {} } },
            characters = { [ME] = { switches = {} } },
            migrated = {},
            switches = { account = { GENERAL = { [0] = switches or {} } } },
        };
        DebindPrivate.InitDB();
        check(DebindPrivate.UpdateBindings(Constants.REBUILD.EVERYTHING, true) == true, "the rebuild declined");
    end

    --- The copy of the first action on `key`, the table the window holds it as.
    local function OnKey(key)
        local row = DebindPrivate.CollectCopiesForKey(key)[1];
        check(row, "no action stands on " .. key);
        return row.action;
    end

    local function Text(lines)
        local texts = {};
        for i = 1, #lines do
            texts[i] = lines[i].text or "";
        end
        return table.concat(texts, "\n");
    end

    --- The index and the line of the first line whose text holds `text`, or nil.
    local function Find(lines, text)
        for i = 1, #lines do
            if (lines[i].text and lines[i].text:find(text, 1, true)) then
                return i, lines[i];
            end
        end
    end

    local function Count(lines, text)
        local n = 0;
        for i = 1, #lines do
            if (lines[i].text and lines[i].text:find(text, 1, true)) then
                n = n + 1;
            end
        end
        return n;
    end

    local function Lines(copy, opts)
        return ActionTooltip.Lines(copy, opts or {});
    end

    --- The start of a labelled axis line, whatever its axis.
    local LABELLED = "|cnWHITE_FONT_COLOR:";

    ---------------------------------------------------------------------------
    -- The reader's own condition rows
    --
    -- **Edited under `Group`, so it is drawn under `Group`.** The value lives in `units.player`, which
    -- would put it under the `Units` label with the units the reader picked by name, and then the menu
    -- they change it in and the line they read it on are two different places.
    ---------------------------------------------------------------------------

    test("the reader's own life is drawn on its own line, not under Units", function()
        Bind({ { type = Constants.SPELL, value = 585, key = "F1", seq = 1,
            conditions = { units = { player = { dead = false } } } } });
        local lines = Lines(OnKey("F1"));
        check(Find(lines, L["LIFE_ALIVE"]), "the condition is not drawn at all: " .. Text(lines));
        check(not Find(lines, L["UNIT_PLAYER"] .. " - "), "it came out under the Units label: " .. Text(lines));
    end);

    test("the reader's own life is drawn after the group line", function()
        Bind({ { type = Constants.SPELL, value = 585, key = "F1", seq = 1,
            conditions = { groups = Constants.GROUP_PARTY, units = { player = { dead = false } } } } });
        local lines = Lines(OnKey("F1"));
        local groupAt, lifeAt = Find(lines, L["GROUP_PARTY"]), Find(lines, L["LIFE_ALIVE"]);
        check(groupAt and lifeAt, "one of the two lines is missing: " .. Text(lines));
        check(groupAt < lifeAt, "the life line came out above the group line: " .. Text(lines));
    end);

    test("a unit the reader picked by name is still drawn under Units", function()
        Bind({ { type = Constants.SPELL, value = 585, key = "F1", seq = 1,
            conditions = { units = { focus = { dead = false } } } } });
        local lines = Lines(OnKey("F1"));
        check(Find(lines, L["UNIT_FOCUS"] .. " - " .. L["LIFE_ALIVE"]), "the named unit lost its own block: " .. Text(lines));
    end);

    -- A resurrection names every branch this character has, since which one goes out is the press's.
    -- Restoration has all three.
    test("a resurrection's tooltip names each of its spells", function()
        shim.world.specIndex = 4;
        shim.world.spells[50769] = { name = "Revive" };
        shim.world.spells[212040] = { name = "Revitalize" };
        shim.world.spells[20484] = { name = "Rebirth" };
        Bind({ { type = Constants.RESURRECT, key = "F1", seq = 1 } });
        local lines = Lines(OnKey("F1"));
        shim.world.specIndex = nil;
        for _, name in ipairs({ "Revive", "Revitalize", "Rebirth" }) do
            check(Find(lines, name), name .. " is not named: " .. Text(lines));
        end
    end);

    ---------------------------------------------------------------------------
    -- The Resolved Unit, and the Target line
    ---------------------------------------------------------------------------

    -- The Target line says which unit was picked and nothing else.
    test("the resolved target's condition is drawn under Units, not on the Target line", function()
        Bind({ { type = Constants.SPELL, value = 585, key = "F1", seq = 1, unit = "focus",
            conditions = { units = { ["@"] = { reaction = Constants.REACTION_HELP } } } } });
        local lines = Lines(OnKey("F1"));
        local text = Text(lines);
        local at = text:find(L["RESOLVED_TARGET"] .. " - ", 1, true);
        check(at and text:find(L["REACTION_HELP"], at, true), "the condition is not drawn under the resolved target: " .. text);
        check(not text:find(L["UNIT_FOCUS"] .. " - ", 1, true), "the Target line still carries a condition: " .. text);
        check(Find(lines, L["UNIT_FOCUS"]), "the Target line does not name the unit: " .. text);
    end);

    -- An action that takes no unit has the row too, and so does `none`, which is aimed like an
    -- action with no target.
    test("a macro's and an Always Ask action's resolved unit condition is drawn under Units", function()
        for _, action in ipairs({
            { type = Constants.MACROTEXT, value = "/say hi", key = "F1", seq = 1 },
            { type = Constants.SPELL, value = 585, key = "F1", seq = 1, unit = "none" },
        }) do
            action.conditions = { units = { ["@"] = { reaction = Constants.REACTION_HELP } } };
            Bind({ action });
            local text = Text(Lines(OnKey("F1")));
            local at = text:find(L["RESOLVED_TARGET"] .. " - ", 1, true);
            check(at and text:find(L["REACTION_HELP"], at, true), action.type .. ": the condition is not drawn: " .. text);
        end
    end);

    ---------------------------------------------------------------------------
    -- Issues on the lines they belong to
    ---------------------------------------------------------------------------

    --- A contradiction belongs to the unit that carries it. The reader's own life line asks the same
    --- `units` category as the units picked by name, so an un-narrowed question puts one unit's
    --- contradiction on a line about somebody else.
    test("another unit's contradiction leaves the reader's own life line alone", function()
        Bind({ { type = Constants.SPELL, value = 585, key = "F1", seq = 1,
            conditions = { units = { player = { dead = false }, focus = { reaction = 0 } } } } });
        local lines = Lines(OnKey("F1"));
        local _, issue = Find(lines, L["BINDING_ERROR_REACTIONS_NONE_SELECTED"]);
        check(issue and issue.kind == "colored" and issue.color == ORANGE_FONT_COLOR,
            "the unit that carries the contradiction was not reported: " .. Text(lines));
        local lifeAt;
        for i = 1, #lines do
            if (lines[i].text == L["LIFE_ALIVE"]) then
                lifeAt = i;
            end
        end
        check(lifeAt and lines[lifeAt].kind == "normal", "the reader's own life line is missing: " .. Text(lines));
        check(lines[lifeAt + 1] == nil or lines[lifeAt + 1].kind ~= "colored",
            "the reader's own life line was marked for another unit's contradiction: " .. Text(lines));
        check(Count(lines, L["BINDING_ERROR_REACTIONS_NONE_SELECTED"]) == 1, "the contradiction is said more than once: " .. Text(lines));
    end);

    test("a sentence written in a value's place or with a name is in the issue colour", function()
        Bind({
            { type = Constants.SPELL, value = 585, key = "F1", seq = 1, conditions = { groups = 0 } },
            { type = Constants.MACRO, value = "DebindNoSuchMacro", key = "F2", seq = 2 },
        });
        local _, empty = Find(Lines(OnKey("F1")), L["BINDING_ERROR_GROUPS_NONE_SELECTED"]);
        check(empty and empty.kind == "colored" and empty.color == ORANGE_FONT_COLOR,
            "nothing picked came out as " .. tostring(empty and empty.kind));
        local _, missing = Find(Lines(OnKey("F2")), format(L["BINDING_ERROR_MISSING_MACRO"], "DebindNoSuchMacro"));
        check(missing and missing.kind == "colored" and missing.color == ORANGE_FONT_COLOR,
            "the missing macro came out as " .. tostring(missing and missing.kind));
    end);

    --- **Every name nothing defines is said once.** A macro body, the switch conditions and an on/off
    --- action's target each name a switch, and the problem is raised once for each place; one name in
    --- two places is still one thing to define. A switch action that names none yet has no name to say.
    test("each switch name nothing defines is said once, and a switch action naming none says nothing", function()
        Bind({
            { type = Constants.MACROTEXT, value = "/cast [$typo] Foo", key = "F1", seq = 1,
                conditions = { ["$other"] = true } },
            { type = Constants.MACROTEXT, value = "/cast [$same] Foo", key = "F2", seq = 1,
                conditions = { ["$same"] = true } },
            { type = Constants.SETSWITCH_ON, key = "F3", seq = 1 },
        });
        local lines = Lines(OnKey("F1"));
        for _, name in ipairs({ "$typo", "$other" }) do
            local sentence = format(L["BINDING_ERROR_UNDEFINED_SWITCH"], name);
            check(Count(lines, sentence) == 1, name .. " is said " .. Count(lines, sentence) .. " times: " .. Text(lines));
        end
        local same = Lines(OnKey("F2"));
        local sentence = format(L["BINDING_ERROR_UNDEFINED_SWITCH"], "$same");
        check(Count(same, sentence) == 1, "one name in two places is said " .. Count(same, sentence) .. " times: " .. Text(same));
        local unnamed = Lines(OnKey("F3"));
        check(not Find(unnamed, L["BINDING_ERROR_SWITCH_NONE_SELECTED"]) and not Find(unnamed, "%s"),
            "a switch action naming none said something: " .. Text(unnamed));
    end);

    --- A shared string can put any text behind the `$`, and in the target of an on/off action.
    test("a switch's name is text on the condition line, in the issue under it and in the action's name", function()
        local raw, plain = "$|cffff0000x|r", "$||cffff0000x||r";
        Bind({
            { type = Constants.SPELL, value = 585, key = "F1", seq = 1, conditions = { [raw] = true } },
            { type = Constants.SETSWITCH_ON, value = raw, key = "F2", seq = 1 },
        });
        for _, key in ipairs({ "F1", "F2" }) do
            local lines = Lines(OnKey(key));
            check(Count(lines, raw) == 0, key .. ": the name is drawn as markup: " .. Text(lines));
            check(Find(lines, format(L["BINDING_ERROR_UNDEFINED_SWITCH"], plain)), key .. ": the issue does not name it: " .. Text(lines));
        end
        local labels = 0;
        for _, line in ipairs(Lines(OnKey("F1"))) do
            if (line.text and line.text:find(plain, 1, true) and not line.text:find(format(L["BINDING_ERROR_UNDEFINED_SWITCH"], plain), 1, true)) then
                labels = labels + 1;
            end
        end
        check(labels == 1, "the condition line names it " .. labels .. " times: " .. Text(Lines(OnKey("F1"))));
    end);

    --- Both are any text in a shared string.
    test("a key and the spell of a known condition are text in the tooltip", function()
        local raw, plain = "|TInterface\\x:99|t", "||TInterface\\x:99||t";
        Bind({ { type = Constants.SPELL, value = 585, key = raw, seq = 1, conditions = { known = raw } } });
        local lines = Lines(OnKey(raw));
        check(Count(lines, raw) == 0, "drawn as markup: " .. Text(lines));
        check(Find(lines, format(L["CONDITION_KNOWN_VALUE"], plain)), "the condition does not name the spell: " .. Text(lines));
        check(Count(lines, plain) == 2, "the key and the spell are not both said: " .. Text(lines));
    end);

    --- Runs `fn` with DebindStorage switched off for this character, as `UI.StoreEnabled` asks it.
    local function WithoutStorageTab(fn)
        local shim = require("wow_shim");
        local kept = shim.world.addOnStates;
        shim.world.addOnStates = { DebindStorage = Enum.AddOnEnableState.None };
        local ok, err = pcall(fn);
        shim.world.addOnStates = kept;
        if (not ok) then
            error(err, 0);
        end
    end

    test("under the last switch nothing defines, one line says where to get it, and none without the Storage tab", function()
        Bind({
            { type = Constants.MACROTEXT, value = "/cast [$typo] Foo", key = "F1", seq = 1,
                conditions = { ["$other"] = true } },
            { type = Constants.SPELL, value = 585, key = "F2", seq = 1, conditions = { groups = 0 } },
        });
        local hint = format(L["BINDING_ERROR_UNDEFINED_SWITCH_HINT"], L["STORAGE_TITLE"]);
        for what, make in pairs({ row = Lines, mark = ActionTooltip.IssueLines }) do
            local lines = make(OnKey("F1"));
            check(Count(lines, hint) == 1, what .. ": the hint is said " .. Count(lines, hint) .. " times: " .. Text(lines));
            local at, line = Find(lines, hint);
            check(lines[at - 1].text:find(L["BINDING_ERROR_UNDEFINED_SWITCH"]:match("^[^|]+"), 1, true),
                what .. ": the hint does not stand under a sentence: " .. Text(lines));
            check(line.kind == "normal" and line.wrap, what .. ": the hint is drawn " .. line.kind);
            check(Count(make(OnKey("F2")), hint) == 0, what .. ": a hint over an action that names no switch");
            WithoutStorageTab(function()
                check(Count(make(OnKey("F1")), hint) == 0, what .. ": a hint with no Storage tab");
            end);
        end
    end);

    ---------------------------------------------------------------------------
    -- An axis with nothing picked is said once, where the axis's own line would stand
    ---------------------------------------------------------------------------

    local function UnitRow(condition, key)
        key = key or "BUTTON3";
        Bind({ { type = Constants.SPELL, value = 585, key = key, seq = 1, conditions = { units = condition } } });
        return Lines(OnKey(key));
    end

    test("no role with party frames only is said once, where the role line would be", function()
        local lines = UnitRow({ unitframe = { frameTypes = Constants.FRAMETYPE_GROUP, role = 0 } });
        local sentence = L["BINDING_ERROR_ROLES_NONE_SELECTED"];
        check(Count(lines, sentence) == 1, "the sentence came out " .. Count(lines, sentence) .. " times:\n" .. Text(lines));
        check(Count(lines, L["CONDITION_ROLE"] .. ":") == 0, "the empty value was drawn too:\n" .. Text(lines));
        check(Find(lines, L["CONDITION_FRAMETYPES"] .. ":") < Find(lines, sentence), "the sentence is above the frame types:\n" .. Text(lines));
    end);

    test("no role beside other frame types is said once, where the role line would be", function()
        local lines = UnitRow({ unitframe = { frameTypes = Constants.FRAMETYPE_GROUP + Constants.FRAMETYPE_PLAYER, role = 0 } });
        local sentence = L["BINDING_ERROR_ROLES_NONE_ON_GROUP_FRAMES"];
        check(Count(lines, sentence) == 1, "the sentence came out " .. Count(lines, sentence) .. " times:\n" .. Text(lines));
        check(Count(lines, L["CONDITION_ROLE"] .. ":") == 0, "the empty value was drawn too:\n" .. Text(lines));
        check(Find(lines, L["CONDITION_FRAMETYPES"] .. ":") < Find(lines, sentence), "the sentence is above the frame types:\n" .. Text(lines));
    end);

    -- Without party or raid frames the role narrows nothing, the way the menu locks it there.
    test("a role without party or raid frames draws nothing, and with them is drawn as its value", function()
        local lines = UnitRow({ unitframe = { frameTypes = Constants.FRAMETYPE_PLAYER, role = Constants.ROLE_TANK } });
        check(Count(lines, L["CONDITION_ROLE"] .. ":") == 0 and Count(lines, L["ROLE_TANK"]) == 0, "the role was drawn:\n" .. Text(lines));
        lines = UnitRow({ unitframe = { frameTypes = Constants.FRAMETYPE_GROUP, role = Constants.ROLE_TANK } });
        check(Count(lines, L["CONDITION_ROLE"] .. ":") == 1, "the role line is missing:\n" .. Text(lines));
    end);

    test("no frame type is said once, where the frame type line would be", function()
        local lines = UnitRow({ unitframe = { frameTypes = 0 } });
        local sentence = L["BINDING_ERROR_HOVER_NONE_SELECTED"];
        check(Count(lines, sentence) == 1, "the sentence came out " .. Count(lines, sentence) .. " times:\n" .. Text(lines));
        check(Count(lines, LABELLED) == 0, "an axis line was drawn beside the sentence:\n" .. Text(lines));
        check(lines[Find(lines, sentence) - 1].text == L["UNIT_HOVER"] .. " - " .. L["CONDITION_UNIT_EXISTS"],
            "the unit's line carries something more:\n" .. Text(lines));
    end);

    test("no reaction is said once, under the unit's line", function()
        local lines = UnitRow({ focus = { reaction = 0 } }, "F1");
        local sentence = L["BINDING_ERROR_REACTIONS_NONE_SELECTED"];
        check(Count(lines, sentence) == 1, "the sentence came out " .. Count(lines, sentence) .. " times:\n" .. Text(lines));
        local at = Find(lines, sentence);
        check(lines[at - 1].text == L["UNIT_FOCUS"] .. " - " .. L["CONDITION_UNIT_EXISTS"],
            "the sentence is not under a unit line that says nothing more:\n" .. Text(lines));
        check(lines[at].indent == lines[at - 1].indent + 1, "the sentence does not stand one step in from its unit");
    end);

    test("two empty axes on one unit are both said", function()
        local lines = UnitRow({ unitframe = { reaction = 0, frameTypes = 0 } });
        check(Count(lines, L["BINDING_ERROR_REACTIONS_NONE_SELECTED"]) == 1, "the reaction is not said:\n" .. Text(lines));
        check(Count(lines, L["BINDING_ERROR_HOVER_NONE_SELECTED"]) == 1, "the frame types are not said:\n" .. Text(lines));
    end);

    --- The Resolved Unit line carries its box where the box reaches a binding, and the empty reaction
    --- under it is the sentence that says the action still runs.
    test("the Resolved Unit line says its box is ticked, with the kept reaction under it", function()
        Bind({ { type = Constants.SPELL, value = 585, key = "F1", seq = 1, casting = { fallbackToSelf = true },
            conditions = { units = { ["@"] = { exists = true, reaction = 0 } } } } });
        local lines = Lines(OnKey("F1"));
        local sentence = L["BINDING_ERROR_REACTIONS_NONE_FALLS_BACK"];
        check(Count(lines, sentence) == 1, "the sentence came out " .. Count(lines, sentence) .. " times:\n" .. Text(lines));
        check(lines[Find(lines, sentence) - 1].text == L["RESOLVED_TARGET"] .. " - " .. L["CONDITION_UNIT_EXISTS"]
                .. " (" .. L["RESOLVED_TARGET_FALLBACK"] .. ")",
            "the sentence is not under the Resolved Unit line with its box:\n" .. Text(lines));

        lines = UnitRow({ ["@"] = { exists = true, reaction = Constants.REACTION_HELP } }, "F1");
        check(Count(lines, L["RESOLVED_TARGET_FALLBACK"]) == 0, "the box is said without being ticked:\n" .. Text(lines));

        -- Ticked on an action with a unit picked, where no binding goes out without one.
        Bind({ { type = Constants.SPELL, value = 585, key = "F1", seq = 1, unit = "target", casting = { fallbackToSelf = true },
            conditions = { units = { ["@"] = { exists = true, reaction = Constants.REACTION_HELP } } } } });
        lines = Lines(OnKey("F1"));
        check(Count(lines, L["RESOLVED_TARGET_FALLBACK"]) == 0, "the box is said on an action it does nothing for:\n" .. Text(lines));
    end);

    -- The unit lines come in the order the units are offered, the same on every draw: an order that
    -- moves between two looks at one action reads as two different conditions.
    test("the unit lines come in the order the units are offered", function()
        local units = {};
        for _, unit in ipairs({ "unitframe", "custom2", "mouseover", "focus", "target", "pet", "tank", "healer" }) do
            units[unit] = { dead = false };
        end
        local lines = UnitRow(units);
        local order = {};
        for _, unit in ipairs(DebindPrivate.SORTED_UNIT_LIST) do
            local at = units[unit] and Find(lines, DebindUI.ActionText.UNIT_LABELS[unit].name .. " - ");
            if (at) then
                order[#order + 1] = at;
            end
        end
        check(#order == 8, "units drawn: " .. #order .. "\n" .. Text(lines));
        for i = 2, #order do
            check(order[i - 1] < order[i], "the units are out of order:\n" .. Text(lines));
        end
    end);

    -- A picked role is named by its own word: the bit and the word are found by one prefix, and a pair
    -- that does not match raised while the tooltip was drawn.
    test("the tooltip names the chosen roles", function()
        local lines = UnitRow({ unitframe = { frameTypes = Constants.FRAMETYPE_GROUP,
            role = Constants.ROLE_TANK + Constants.ROLE_HEALER } });
        check(Find(lines, L["ROLE_TANK"]) and Find(lines, L["ROLE_HEALER"]), "a chosen role is not named:\n" .. Text(lines));
        check(not Find(lines, L["ROLE_DAMAGER"]), "a role not chosen is named:\n" .. Text(lines));
    end);

    ---------------------------------------------------------------------------
    -- Cast Options, and why an action does not run
    ---------------------------------------------------------------------------

    --- The usual target draws no Hover Cast line, stored or not, being the default; the two other
    --- values each draw theirs.
    test("only a Hover Cast value off the usual target draws its line", function()
        for _, case in ipairs({ { "usual", nil }, { "cast", "CASTING_POINTED_CAST" }, { "skip", "CASTING_SKIP" } }) do
            Bind({ { type = Constants.SPELL, value = 585, key = "F1", seq = 1, casting = { hoverCast = case[1] } } });
            local lines = Lines(OnKey("F1"));
            if (case[2]) then
                check(Find(lines, L[case[2]]), case[1] .. ": the value is set and nothing says so: " .. Text(lines));
            else
                check(not Find(lines, L["POINTED_UNIT_CAST"]), case[1] .. ": the default was drawn: " .. Text(lines));
            end
        end
    end);

    test("an action with Cast Options left alone has no Cast Options block", function()
        Bind({ { type = Constants.SPELL, value = 585, key = "F1", seq = 1 } });
        local lines = Lines(OnKey("F1"));
        check(not Find(lines, L["CASTING"]), "a block of defaults was drawn: " .. Text(lines));
    end);

    test("one Cast Options value changed draws that one line", function()
        Bind({ { type = Constants.SPELL, value = 585, key = "F1", seq = 1, casting = { selfCastKey = "skip" } } });
        local lines = Lines(OnKey("F1"));
        check(Find(lines, AUTO_SELF_CAST_KEY_TEXT .. ":|r " .. L["CASTING_SKIP"]), "the changed value is missing: " .. Text(lines));
        check(not Find(lines, FOCUS_CAST_KEY_TEXT), "an unchanged row was drawn: " .. Text(lines));
        check(not Find(lines, L["CASTING_NORMAL"]), "an unchanged row was drawn: " .. Text(lines));
    end);

    -- A held key the account turns off is not built at all, so the action's value there says nothing.
    test("a cast key the account turns off draws no line for the action's value there", function()
        Bind({ { type = Constants.SPELL, value = 585, key = "F1", seq = 1, casting = { selfCastKey = "skip" } } });
        DebindPrivate.Options.selfCast = false;
        local ok, lines = pcall(Lines, OnKey("F1"));
        DebindPrivate.Options.selfCast = nil;
        check(ok, lines);
        check(not Find(lines, AUTO_SELF_CAST_KEY_TEXT), "the value under a key turned off was drawn: " .. Text(lines));
    end);

    --- Values that leave no plain press are an issue on the Cast Options block, which is where the
    --- values that caused it are. The block stands right under the key.
    test("skip with Normal Cast off draws the block under the key and marks it", function()
        Bind({ { type = Constants.SPELL, value = 585, key = "F1", seq = 1, casting = { normalCast = false, hoverCast = "skip" } } });
        local lines = Lines(OnKey("F1"));
        local keyAt = Find(lines, "F1");
        check(keyAt, "the key line is missing: " .. Text(lines));
        local firstAt = Find(lines, L["POINTED_UNIT_CAST"] .. ":");
        for _, word in ipairs({ L["POINTED_UNIT_CAST"], L["CASTING_NORMAL"] }) do
            local at = Find(lines, word .. ":");
            check(at and keyAt < at, word .. " is not drawn under the key: " .. Text(lines));
        end
        check(firstAt == keyAt + 3, "something stands between the key and the block: " .. Text(lines));
        local _, issue = Find(lines, L["BINDING_ERROR_NOTHING_RUNS"]:sub(1, 20));
        check(issue and issue.kind == "colored", "the block is not marked: " .. Text(lines));
    end);

    --- **Turning the action off is the one reason it does not run; everything else is an issue.** The
    --- reason is said under the Cast Options block in the disabled colour, and nothing asks the reader
    --- to change anything. An action that stands still for any other cause gives no reason.
    test("only an action turned off gives a reason, and it carries no issue", function()
        local reason = L["LINE_TOOLTIP_NOT_RUNNING_DISABLED"];
        Bind({ { type = Constants.SPELL, value = 585, key = "F1", seq = 1, disabled = true,
            casting = { normalCast = false, hoverCast = "skip" } } });
        local lines = Lines(OnKey("F1"));
        local _, line = Find(lines, reason);
        check(line and line.kind == "disabled", "the reason is missing or not in the disabled colour: " .. Text(lines));
        check(not Find(lines, L["BINDING_ERROR_NOTHING_RUNS"]:sub(1, 20)), "the action turned off carries an issue: " .. Text(lines));

        for name, action in pairs({
            ["nothing left to run"] = { key = "F1", casting = { normalCast = false, hoverCast = "skip" } },
            ["a twin with nowhere to stand"] = { key = "F1", casting = { normalCast = false, hoverCastMode = "unitframe",
                hoverCast = "cast", selfCastKey = "skip", focusCastKey = "skip" },
                conditions = { units = { unitframe = { exists = false } } } },
            ["the bare click with [none]"] = { key = "BUTTON1", conditions = { units = { unitframe = { exists = false } } } },
            ["left on with Normal Cast off"] = { key = "F1", casting = { normalCast = false } },
        }) do
            action.type, action.value, action.seq = Constants.SPELL, 585, 1;
            Bind({ action });
            local others = Lines(OnKey(action.key));
            check(not Find(others, reason), name .. " gave a reason: " .. Text(others));
        end
    end);

    --- Hover Cast's value does not reach the bare left click, so the row runs. The line is drawn all
    --- the same, because what that key answers with is the pointed unit.
    test("Hover Cast left at its default on the bare left click draws the pointed unit anyway", function()
        Bind({ { type = Constants.SPELL, value = 585, key = "BUTTON1", seq = 1 } });
        local lines = Lines(OnKey("BUTTON1"));
        check(Find(lines, L["POINTED_UNIT_CAST"] .. ":"), "the Hover Cast line is missing: " .. Text(lines));
    end);

    --- **The mode named is the one the press uses.** The bare left and right click answer Unit Frames
    --- whatever the action stores, and a mode is named only where it differs from the account's.
    test("the Hover Cast mode named is the one the press uses, where it differs from the account's", function()
        local function Mode(key, stored, account)
            Bind({ { type = Constants.SPELL, value = 585, key = key, seq = 1, casting = stored and { hoverCastMode = stored } or nil } });
            DebindPrivate.Options.hoverCastMode = account;
            local ok, lines = pcall(Lines, OnKey(key));
            DebindPrivate.Options.hoverCastMode = nil;
            check(ok, lines);
            local _, line = Find(lines, L["POINTED_UNIT_CAST"] .. ":");
            return line and line.text or "";
        end
        local frames, mouseover = L["POINTED_UNIT_CAST_FRAMES"], L["POINTED_UNIT_CAST_MOUSEOVER"];
        local text = Mode("BUTTON1", "mouseover", nil);
        check(not text:find(mouseover, 1, true) and not text:find(frames, 1, true), "the bare click stored with Mouseover: " .. text);
        text = Mode("BUTTON1", nil, "mouseover");
        check(text:find(frames, 1, true), "the bare click under an account on Mouseover: " .. text);
        text = Mode("F1", "mouseover", nil);
        check(text:find(mouseover, 1, true), "a key stored with Mouseover: " .. text);
        text = Mode("F1", "unitframe", nil);
        check(not text:find(frames, 1, true), "a key stored with the account's own mode: " .. text);
    end);

    --- The contradiction on the bare click is said at the key and at the unit, a sentence each, and the
    --- one beside the condition names the mode the reader picked.
    test("the bare click with the pointed unit [none] says so at the key and at the unit", function()
        Bind({ { type = Constants.SPELL, value = 585, key = "BUTTON1", seq = 1,
            conditions = { units = { unitframe = { exists = false } } } } });
        local lines = Lines(OnKey("BUTTON1"));
        local atKey = L["BINDING_ERROR_KEY_RULED_OUT"];
        local atUnit = L["BINDING_ERROR_CONDITION_NEVER_ON_KEY"]:format(L["CONDITION_UNIT_DOES_NOT_EXIST"]);
        local seen = {};
        for i = 1, #lines do
            local text = lines[i].text or "";
            seen[text] = (seen[text] or 0) + 1;
        end
        check(seen[atKey] == 1 and seen[atUnit] == 1,
            "the two sentences came out " .. tostring(seen[atKey]) .. " / " .. tostring(seen[atUnit]) .. ": " .. Text(lines));
    end);

    ---------------------------------------------------------------------------
    -- Unreachable, and the row that covers it
    --
    -- Two records saying the same thing: the later one can never win, so the solver drops it. That the
    -- covering row stays quiet is what separates "this row is unreachable" from "this key has
    -- something wrong with it". Off-spec, unreachable is an answer out of a key map that row was never
    -- in, so it is not said there.
    ---------------------------------------------------------------------------

    test("an unreachable row says so, the row covering it does not, and off-spec neither", function()
        Bind({
            { type = Constants.SPELL, value = 585, key = "F1", seq = 1, conditions = { combat = true } },
            { type = Constants.SPELL, value = 586, key = "F1", seq = 2, conditions = { combat = true } },
        });
        local subject, cover;
        for _, row in ipairs(DebindPrivate.CollectActionsForKey("F1")) do
            if (DebindPrivate.IsUnreachableAction(row.action)) then subject = row; else cover = row; end
        end
        check(subject and cover, "the solver dropped nothing, so there is no pair to compare");
        local sentence = L["BINDING_ERROR_UNREACHABLE"];
        check(not Find(Lines(DebindPrivate.CopyOfAction(cover.action)), sentence), "the working row's tooltip called itself unreachable");
        local _, line = Find(Lines(DebindPrivate.CopyOfAction(subject.action)), sentence);
        check(line and line.kind == "disabled", "the dropped row's tooltip says nothing about why");
        check(not Find(Lines(DebindPrivate.CopyOfAction(subject.action), { offSpec = true }), sentence),
            "a row read from another specialization was still called unreachable");
    end);

    -- A META click over a unit frame is invalid wherever it is read from, so off-spec must not swallow it.
    test("a key that is invalid anywhere is still called invalid off-spec", function()
        Bind({ { type = Constants.SPELL, value = 585, key = "META-BUTTON2", seq = 1, conditions = { units = { unitframe = {} } } } });
        local lines = Lines(OnKey("META-BUTTON2"), { offSpec = true });
        check(Find(lines, L["BINDING_ERROR_NOT_SUPPORTED_META_CLICK"]), "being off-spec turned off the key validity check: " .. Text(lines));
    end);

    -- A key the bind mode holds stands where the stored one did, and the stored one's problem is not told.
    test("a key the bind mode holds is said in green with what it has until then, and the stored key's problem is left out", function()
        Bind({ { type = Constants.SPELL, value = 585, key = "META-BUTTON2", seq = 1, conditions = { units = { unitframe = {} } } } });
        local copy = OnKey("META-BUTTON2");
        local sentence = L["BINDING_ERROR_NOT_SUPPORTED_META_CLICK"];
        check(Find(Lines(copy), sentence), "the stored key has no problem to leave out");
        local lines = Lines(copy, { pending = { key = "F5", was = "META-BUTTON2" } });
        local at, held = Find(lines, DebindPrivate.GetKeyDisplayText("F5"));
        check(held and held.kind == "colored" and held.color == DebindUI.ActionText.PENDING_FONT_COLOR, "the held key is not in the held colour");
        local _, said = Find(lines, DebindPrivate.GetKeyDisplayText("META-BUTTON2"));
        check(said and said.kind == "normal" and said.text == string.format(L["LINE_TOOLTIP_BIND_PENDING"], L["BIND_MODE_STOP"],
            DebindPrivate.GetKeyDisplayText("META-BUTTON2")), "what it has until then reads " .. tostring(said and said.text));
        check(Find(lines, L["KEY"]) < at, "the held key does not stand after the Key label");
        check(not Find(lines, sentence), "the stored key's problem is told of the held key");
        local cleared = Lines(copy, { pending = { key = nil, was = "META-BUTTON2" } });
        check(Find(cleared, L["OVERVIEW_NO_KEY"]), "a cleared key is not said to be none");
        local none = Lines(copy, { pending = { key = "F5", was = nil } });
        check(select(2, Find(none, L["OVERVIEW_NO_KEY"])).kind == "normal", "an action with no key is not said to have none until then");
    end);

    -- An arrival and an off-spec action reach no key now: the key is drawn grey and the arrival says why.
    test("an arrival's and an off-spec action's key is grey, and only the arrival says it came in", function()
        Bind({ { type = Constants.SPELL, value = 585, key = "F1", seq = 1 } });
        local copy = OnKey("F1");
        local _, key = Find(Lines(copy), "F1");
        check(key.kind == "normal", "a live key is drawn as " .. key.kind);
        _, key = Find(Lines(copy, { offSpec = true }), "F1");
        check(key.kind == "colored" and key.color == INACTIVE_COLOR, "an off-spec key is drawn as " .. key.kind);
        check(not Find(Lines(copy, { offSpec = true }), L["LINE_TOOLTIP_IMPORTED"]), "an off-spec action is said to have come in");
    end);

    ---------------------------------------------------------------------------
    -- An action in another specialization's layer
    ---------------------------------------------------------------------------

    -- Playing Restoration, Feral's layer casts Remove Corruption.
    test("an off-spec layer's action names that specialization's spells", function()
        shim.world.spells[2782] = { name = "Remove Corruption" };
        shim.world.spells[88423] = { name = "Nature's Cure" };
        shim.world.specIndex = 4;
        Bind({ { type = Constants.DISPEL, key = "F1", seq = 1 } }, nil, { Constants.PLAYER_CLASS, 2 });
        local copy = DebindPrivate.CopiesOfLayer(DebindPrivate.GetLayerID(2, false))[1];
        local ok, lines = pcall(Lines, copy, { offSpec = true, spec = 2 });
        local mine = ok and Lines(copy, {});
        shim.world.specIndex = nil;
        check(ok, lines);
        check(Find(lines, "Feral:|r Remove Corruption") and not Find(lines, "Nature's Cure"), "the played specialization's: " .. Text(lines));
        check(Find(mine, "Nature's Cure") and not Find(mine, "Remove Corruption"), "on-spec, the played specialization's is not named: " .. Text(mine));
    end);

    -- The reader opened that layer on purpose, and "not this specialization" is about the one they stand in.
    test("an off-spec layer's specialization condition is not called the one not being played", function()
        shim.world.specIndex = 4;
        Bind({ { type = Constants.SPELL, value = 585, key = "F1", seq = 1,
            conditions = { specs = { [Constants.CLASS_IDS[Constants.PLAYER_CLASS]] = Constants.SpecIndexFlag(2) } } } });
        local copy = OnKey("F1");
        local onSpec, offSpec = Lines(copy, {}), Lines(copy, { offSpec = true, spec = 2 });
        shim.world.specIndex = nil;
        check(Find(onSpec, L["LINE_TOOLTIP_SPEC_INACTIVE"]), "on-spec, the inactive line is missing: " .. Text(onSpec));
        check(not Find(offSpec, L["LINE_TOOLTIP_SPEC_INACTIVE"]), "off-spec, the inactive line: " .. Text(offSpec));
    end);

    -- Talents are stored per specialization, so an off-spec layer's are that specialization's.
    test("an off-spec layer's action names that specialization's talents", function()
        shim.world.spells[5001] = { name = "Balance Talent" };
        shim.world.spells[5002] = { name = "Feral Talent" };
        shim.world.specIndex = 4;
        Bind({ { type = Constants.SPELL, value = 585, key = "F1", seq = 1, conditions = { talents = {
            [102] = { taken = { 5001 } }, [103] = { notTaken = { 5002 } } } } } });
        local lines = Lines(OnKey("F1"), { offSpec = true, spec = 2 });
        shim.world.specIndex = nil;
        local line = "|cnWHITE_FONT_COLOR:Feral:|r " .. format(L["CONDITION_TALENT_VALUE_NOT_TAKEN"], "Feral Talent");
        check(Find(lines, line), "Feral's talent: " .. Text(lines));
        check(not Find(lines, "Balance:|r"), "another specialization's talent: " .. Text(lines));
    end);

    -- Two hero trees on one list are judged on the specialization being played only
    -- (TalentConditionContradicts), so that answer is not put under another specialization's talents.
    test("the talent contradiction of the specialization being played is not said under an off-spec layer's talents", function()
        shim.world.spells[5001] = { name = "Balance Talent" };
        shim.world.spells[5002] = { name = "Feral Talent" };
        shim.world.specIndex = 4;
        local real = DebindPrivate.TalentConditionContradicts;
        DebindPrivate.TalentConditionContradicts = function() return true; end;
        local ok, err = pcall(function()
            Bind({ { type = Constants.SPELL, value = 585, key = "F1", seq = 1, conditions = { talents = {
                [105] = { taken = { 5001 } }, [103] = { taken = { 5002 } } } } } });
            local copy = OnKey("F1");
            local sentence = DebindUI.ActionText.IssueSentence(Constants.BINDING_ISSUE_CONDITIONS_NEVER);
            local onSpec = Lines(copy, {});
            check(Find(onSpec, sentence), "on-spec, the contradiction is not said: " .. Text(onSpec));
            local offSpec = Lines(copy, { offSpec = true, spec = 2 });
            check(Find(offSpec, "Feral Talent"), "off-spec, the layer's talent is not named: " .. Text(offSpec));
            check(not Find(offSpec, sentence), "off-spec, the played specialization's contradiction: " .. Text(offSpec));
        end);
        DebindPrivate.TalentConditionContradicts = real;
        shim.world.specIndex = nil;
        check(ok, err);
    end);

    ---------------------------------------------------------------------------
    -- An action stored where this character's world does not reach (the Storage panel)
    --
    -- **offWorld skips the judgments, and the class and specialization of the cell say what is described.**
    -- A snapshot's action is a field copy no layer holds, which the door's judgments raise on; an unloaded
    -- cell's is not in any key map. What a mage's cell says about specializations is a mage's.
    ---------------------------------------------------------------------------

    local MAGE_ID = Constants.CLASS_IDS.MAGE;

    --- The five judgments a tooltip makes, counted. Answers the counts and the call that puts the real ones back.
    local function CountJudgments()
        local names = { "GetBindingIssue", "ListBindingIssues", "IsUnreachableAction", "SpecConditionHolds", "FallbackStands" };
        local counts, real = {}, {};
        for _, name in ipairs(names) do
            counts[name], real[name] = 0, DebindUI.Core[name];
            DebindUI.Core[name] = function(...)
                counts[name] = counts[name] + 1;
                return real[name](...);
            end;
        end
        return counts, function()
            for _, name in ipairs(names) do
                DebindUI.Core[name] = real[name];
            end
        end;
    end

    --- One action that makes every judgment: a problem of its own (no group is selected), a key, a
    --- specialization condition and a resolved unit.
    local function JudgedAction()
        Bind({ { type = Constants.SPELL, value = 585, key = "F1", seq = 1, conditions = {
            groups = 0,
            specs = { [Constants.CLASS_IDS[Constants.PLAYER_CLASS]] = Constants.SpecIndexFlag(2) },
            units = { ["@"] = { exists = true }, focus = { dead = false } } } } });
        return OnKey("F1");
    end

    test("an action outside this character's world is not judged, a registered copy or a field copy", function()
        local copy = JudgedAction();
        local counts, restore = CountJudgments();
        local ok, err = pcall(function()
            Lines(copy, {});
            for name, count in pairs(counts) do
                check(count > 0, "the plain tooltip never made " .. name .. ", so the case below shows nothing");
                counts[name] = 0;
            end
            Lines(copy, { offWorld = true, class = Constants.PLAYER_CLASS, spec = 0 });
            local field = CopyTable(copy);
            check(DebindPrivate.OriginalOfAction(field) == nil, "the field copy is registered");
            local lines = Lines(field, { offWorld = true, class = "MAGE", spec = 2 });
            for name, count in pairs(counts) do
                check(count == 0, "an action outside the world was judged by " .. name .. " " .. count .. " times");
            end
            check(not Find(lines, L["LINE_TOOLTIP_SPEC_INACTIVE"]), "the inactive line: " .. Text(lines));
            check(not Find(lines, L["BINDING_ERROR_UNREACHABLE"]), "the unreachable line: " .. Text(lines));
        end);
        restore();
        check(ok, err);
    end);

    -- A question the real judge answers and the neutral one does not is a call that raises at the first off-world
    -- row drawn, and only if a spec happens to reach it: the two are held to the same names here.
    test("the judge of an action outside the world answers every question the real one does, and no other", function()
        local real = ActionTooltip.JudgmentOf(JudgedAction());
        local none = ActionTooltip.NO_JUDGMENT;
        local n = 0;
        for name in pairs(real) do
            n = n + 1;
            check(type(none[name]) == "function", "the neutral judge does not answer " .. name);
        end
        for name in pairs(none) do
            check(type(real[name]) == "function", "the real judge does not answer " .. name);
        end
        check(n == 5, "the judge asks " .. n .. " questions");
    end);

    test("an action outside this character's world has its key drawn grey, as an off-spec one does", function()
        local copy = JudgedAction();
        local _, key = Find(Lines(copy, { offWorld = true, class = "MAGE", spec = 0 }), "F1");
        check(key.kind == "colored" and key.color == INACTIVE_COLOR, "the key is drawn as " .. key.kind);
        _, key = Find(Lines(copy, {}), "F1");
        check(key.kind ~= "colored" or key.color ~= INACTIVE_COLOR, "the plain tooltip's key is grey");
    end);

    test("a cell's class and specialization name the spells, the class as a whole every specialization of it", function()
        shim.world.spells[475] = { name = "Remove Curse" };
        shim.world.spells[88423] = { name = "Nature's Cure" };
        Bind({ { type = Constants.DISPEL, key = "F1", seq = 1 } });
        local copy = CopyTable(OnKey("F1"));
        local fire = Lines(copy, { offWorld = true, class = "MAGE", spec = 2 });
        check(Find(fire, L["LINE_TOOLTIP_SPELLS_BY_SPEC"]), "no by-specialization label: " .. Text(fire));
        check(Find(fire, "Fire:|r Remove Curse") and not Find(fire, "Arcane:") and not Find(fire, "Nature's Cure"),
            "the fire cell: " .. Text(fire));
        local whole = Lines(copy, { offWorld = true, class = "MAGE", spec = 0 });
        check(Find(whole, "Arcane:|r Remove Curse") and Find(whole, "Fire:|r Remove Curse") and Find(whole, "Frost:|r Remove Curse"),
            "the whole class: " .. Text(whole));
        check(not Find(whole, L["LINE_TOOLTIP_SPEC_SPELL"]), "this character's label over a mage's cell: " .. Text(whole));
        -- The account's General has no class and is read by whoever plays.
        local general = Lines(copy, { offWorld = true, spec = 0 });
        check(Find(general, L["LINE_TOOLTIP_SPEC_SPELL"]) and not Find(general, "Arcane:"), "General: " .. Text(general));
    end);

    test("a cell's class names its specializations in the specialization condition", function()
        Bind({ { type = Constants.SPELL, value = 585, key = "F1", seq = 1,
            conditions = { specs = { [MAGE_ID] = Constants.SpecIndexFlag(2) } } } });
        local copy = OnKey("F1");
        local mage = Lines(CopyTable(copy), { offWorld = true, class = "MAGE", spec = 0 });
        check(Find(mage, "Fire"), "a mage's cell does not name the specialization: " .. Text(mage));
        local druid = Lines(copy, {});
        check(not Find(druid, "Fire") and Find(druid, "Mage"), "this character's reading names the class: " .. Text(druid));
    end);

    test("a cell's class and specialization name the talents, the class as a whole each specialization's", function()
        shim.world.spells[5001] = { name = "Fire Talent" };
        shim.world.spells[5002] = { name = "Frost Talent" };
        shim.world.spells[5003] = { name = "Balance Talent" };
        Bind({ { type = Constants.SPELL, value = 585, key = "F1", seq = 1, conditions = { talents = {
            [63] = { taken = { 5001 } }, [64] = { notTaken = { 5002 } }, [102] = { taken = { 5003 } } } } } });
        local copy = CopyTable(OnKey("F1"));
        local fire = Lines(copy, { offWorld = true, class = "MAGE", spec = 2 });
        check(Find(fire, "Fire:|r " .. format(L["CONDITION_TALENT_VALUE_TAKEN"], "Fire Talent")), "fire's talent: " .. Text(fire));
        check(not Find(fire, "Frost Talent") and not Find(fire, "Balance Talent"), "another specialization's talent: " .. Text(fire));
        check(Find(fire, L["LINE_TOOLTIP_TALENT_ALSO_OTHERS"]), "the others are not said: " .. Text(fire));
        local whole = Lines(copy, { offWorld = true, class = "MAGE", spec = 0 });
        check(Find(whole, "Fire Talent") and Find(whole, "Frost Talent") and not Find(whole, "Balance Talent"),
            "the whole class: " .. Text(whole));
        local only = Lines(copy, { offWorld = true, class = "WARRIOR", spec = 0 });
        check(Find(only, L["LINE_TOOLTIP_TALENT_ONLY_ELSEWHERE"]) and not Find(only, "Fire Talent"),
            "a warrior's cell: " .. Text(only));
    end);

    test("a bonus bar is named for the cell's class", function()
        shim.world.spells[768] = { name = "Cat Form" };
        shim.world.spells[1784] = { name = "Stealth" };
        Bind({ { type = Constants.SPELL, value = 585, key = "F1", seq = 1, conditions = { bonusbars = 2 } } });
        local copy = OnKey("F1");
        local rogue = Lines(CopyTable(copy), { offWorld = true, class = "ROGUE", spec = 0 });
        check(Find(rogue, "Stealth") and not Find(rogue, "Cat Form"), "a rogue's cell: " .. Text(rogue));
        local played = Lines(copy, {});
        check(Find(played, "Cat Form") and not Find(played, "Stealth"), "as played: " .. Text(played));
    end);

    ---------------------------------------------------------------------------
    -- The foot of the tooltip: the layer and the instruction lines
    ---------------------------------------------------------------------------

    -- A list that mixes layers says which one an action is in; one that shows a single layer does not.
    test("a layer label draws a Layer line, and no label draws none", function()
        Bind({ { type = Constants.SPELL, value = 585, key = "F1", seq = 1 } });
        local copy = OnKey("F1");
        local lines = Lines(copy, { layerLabel = "Druid / Feral" });
        local labelAt = Find(lines, format(L["LINE_TOOLTIP_CONDITION_LABEL"], L["SCOPE"]));
        check(labelAt and lines[labelAt + 1].text == "Druid / Feral", "the layer is not named under its label: " .. Text(lines));
        check(not Find(Lines(copy, {}), format(L["LINE_TOOLTIP_CONDITION_LABEL"], L["SCOPE"])), "a Layer line with no label given");
    end);

    -- **No instruction line unless the caller names it**: a line naming a click the list does not
    -- take would send the reader to press for nothing.
    test("the instruction lines are the ones given, and none when none are", function()
        Bind({ { type = Constants.SPELL, value = 585, key = "F1", seq = 1 } });
        local copy = OnKey("F1");
        local lines = Lines(copy, { instructionKeys = { "LINE_TOOLTIP_INSTRUCTION_MESSAGE1" } });
        local last = lines[#lines];
        check(last.kind == "instruction" and last.text == L["LINE_TOOLTIP_INSTRUCTION_MESSAGE1"], "the last line: " .. Text(lines));
        check(Count(lines, L["LINE_TOOLTIP_INSTRUCTION_MESSAGE2"]) == 0, "a line not given was drawn");
        for _, opts in ipairs({ {}, { instructionKeys = {} } }) do
            for _, line in ipairs(Lines(copy, opts)) do
                check(line.kind ~= "instruction", "an instruction line nobody gave: " .. tostring(line.text));
            end
        end
    end);

    ---------------------------------------------------------------------------
    -- The row's marks
    ---------------------------------------------------------------------------

    --- The mark says what the action tooltip's Hover Cast line says, in the same words.
    test("the Hover Cast mark draws the action tooltip's Hover Cast line", function()
        Bind({ { type = Constants.SPELL, value = 585, key = "F1", seq = 1, casting = { hoverCast = "usual", hoverCastMode = "mouseover" } } });
        local copy = OnKey("F1");
        local _, line = Find(Lines(copy), L["POINTED_UNIT_CAST"] .. ":");
        check(line, "the action tooltip has no Hover Cast line");
        local mark = ActionTooltip.HoverCastLines(copy);
        check(#mark == 1 and mark[1].text == line.text, "the mark says something else: " .. Text(mark) .. "\nagainst: " .. line.text);
    end);

    --- The conditional mark says that conditions are set and nothing of which: the action tooltip lists them.
    test("the conditional mark says one line, that the action runs only while its conditions hold", function()
        local lines = ActionTooltip.ConditionalLines();
        check(#lines == 1 and lines[1].kind == "normal" and lines[1].text == L["MARK_TOOLTIP_CONDITIONAL"] and lines[1].wrap == true,
            "the mark says: " .. Text(lines));
    end);

    --- The row's issue mark: the same title for any issue, what an issue costs under it, and every
    --- problem written once under the name of the group that fixes it.
    test("the row's issue mark has one title and every problem once", function()
        Bind({
            { type = Constants.SPELL, value = 585, key = "BUTTON3", seq = 1,
                conditions = { units = { unitframe = { frameTypes = Constants.FRAMETYPE_GROUP + Constants.FRAMETYPE_PLAYER, role = 0 } } } },
            { type = Constants.SPELL, value = 586, key = "BUTTON3", seq = 2,
                conditions = { units = { focus = { reaction = 0 }, unitframe = { reaction = 0 } } } },
        });
        for _, row in ipairs(DebindPrivate.CollectActionsForKey("BUTTON3")) do
            local issues = DebindPrivate.ListBindingIssues(row.action);
            check(#issues > 0, "a row carries no issue");
            local lines = ActionTooltip.IssueLines(DebindPrivate.CopyOfAction(row.action));
            check(lines[1].kind == "title" and lines[1].text == L["ORDER_FLAG_ISSUE"], "the title is not the issue flag: " .. Text(lines));
            check(lines[2].text == L["MARK_TOOLTIP_ISSUE_DESC"], "the description is not second: " .. Text(lines));
            check(Count(lines, L["ORDER_FLAG_ISSUE"]) == 1, "the flag is written more than once: " .. Text(lines));
            check(Count(lines, format(L["LINE_TOOLTIP_CONDITION_LABEL"], L["CONDITION_UNITS"])) == 1,
                "the group's name is written more than once: " .. Text(lines));
            for _, issue in ipairs(issues) do
                local sentence = DebindUI.ActionText.IssueSentence(issue.code, issue.arg);
                check(Count(lines, sentence) >= 1, "a problem is missing: " .. Text(lines));
            end
        end
    end);

    -- The groups come in the order the action menu draws them (ActionMenuTree.GROUP_ORDER): Cast
    -- Options stands under the key there, ahead of the conditions.
    test("the issue mark names the groups in the order the menu draws them", function()
        Bind({ { type = Constants.SPELL, value = 585, key = "BUTTON3", seq = 1,
            casting = { normalCast = false, hoverCast = "skip" },
            conditions = { units = { focus = { reaction = 0 } } } } });
        local copy = OnKey("BUTTON3");
        local codes = {};
        for _, issue in ipairs(DebindPrivate.ListBindingIssues(DebindPrivate.OriginalOfAction(copy))) do
            codes[issue.label] = true;
        end
        check(codes.CASTING and codes.CONDITION_UNITS, "the action does not carry both problems this measures");
        local lines = ActionTooltip.IssueLines(copy);
        local casting = Find(lines, format(L["LINE_TOOLTIP_CONDITION_LABEL"], L["CASTING"]));
        local units = Find(lines, format(L["LINE_TOOLTIP_CONDITION_LABEL"], L["CONDITION_UNITS"]));
        check(casting and units and casting < units, "Cast Options is not ahead of Units:\n" .. Text(lines));
    end);

    --- A Broken Action's tooltip says what to do about it, the sentence naming the [Replace] item.
    test("a broken action's issue mark says what to do", function()
        Bind({ { type = Constants.MACRO, value = 4, key = "F1", seq = 1 } });
        local copy = OnKey("F1");
        check(copy.type == Constants.INVALID, "the action did not load as a broken one");
        local lines = ActionTooltip.IssueLines(copy);
        check(Find(lines, L["BINDING_ERROR_INVALID_ACTION"]:format(L["REPLACE_ACTION"])), "the sentence is missing: " .. Text(lines));
    end);

    ---------------------------------------------------------------------------
    -- A key heading's tooltip
    ---------------------------------------------------------------------------

    local function Kinds(lines)
        local kinds = {};
        for i = 1, #lines do
            kinds[i] = lines[i].kind;
        end
        return table.concat(kinds, ",");
    end

    test("a heading's tooltip names the key without colour, then one sentence about where the key goes, then the clicks", function()
        local plain = ActionTooltip.HeaderLines({ label = "F1" }, false);
        check(Kinds(plain) == "title,blank,instruction" and plain[1].text == "F1" and plain[1].color == nil
            and plain[3].text == L["KEY_HEADER_TOOLTIP_SELECT"], "a plain heading: " .. Kinds(plain));
        local arrival = ActionTooltip.HeaderLines({ label = "F1", arrival = true }, false);
        check(Kinds(arrival) == "title,normal,blank,instruction" and arrival[2].text == L["KEY_HEADER_TOOLTIP_NOT_ACCEPTED"],
            "an arrival's heading: " .. Kinds(arrival));
        local left = ActionTooltip.HeaderLines({ label = "F1", leftToGame = true }, false);
        check(Kinds(left) == "title,normal,blank,instruction" and left[2].text == L["KEY_HEADER_TOOLTIP_KEY_LEFT_TO_GAME"],
            "a key left to the game: " .. Kinds(left));
        local pile = ActionTooltip.HeaderLines({ label = "No key", pile = true }, false);
        check(Kinds(pile) == "title,blank,instruction", "the pile says neither: " .. Kinds(pile));
        -- An arrival group that is also marked left to the game is told one thing, never both.
        local both = ActionTooltip.HeaderLines({ label = "F1", arrival = true, leftToGame = true }, false);
        check(Kinds(both) == "title,normal,blank,instruction" and both[2].text == L["KEY_HEADER_TOOLTIP_NOT_ACCEPTED"], "both: " .. Kinds(both));
    end);

    test("a heading's tooltip names the right click only when the heading has a menu", function()
        local with = ActionTooltip.HeaderLines({ label = "F1" }, true);
        check(#with == 4 and with[4].kind == "instruction" and with[4].text == L["KEY_HEADER_TOOLTIP_INSTRUCTION"], "with a menu: " .. Kinds(with));
        check(#ActionTooltip.HeaderLines({ label = "F1" }, false) == 3, "without one");
    end);

    test("ShowHeader asks the heading's own menu: a key's has one, the pile of plain actions has none", function()
        Bind({ { type = Constants.SPELL, value = 585, key = "F1", seq = 1 }, { type = Constants.SPELL, value = 586 } });
        local keyed = { OnKey("F1") };
        local pile = DebindPrivate.CopiesOfKeyless();
        check(#pile == 1, "the pile holds " .. #pile);
        local owner = {};
        ActionTooltip.ShowHeader(owner, "ANCHOR_LEFT", { label = "F1", key = "F1", GroupActions = function() return keyed; end });
        local last = GameTooltip.lines[#GameTooltip.lines];
        check(GameTooltip:IsOwned(owner) and GameTooltip.anchor == "ANCHOR_LEFT" and last.text == L["KEY_HEADER_TOOLTIP_INSTRUCTION"],
            "a key's heading did not name the menu");
        ActionTooltip.ShowHeader(owner, "ANCHOR_LEFT", { label = "No key", pile = true, GroupActions = function() return pile; end });
        last = GameTooltip.lines[#GameTooltip.lines];
        check(last.text == L["KEY_HEADER_TOOLTIP_SELECT"], "the pile promised a menu: " .. tostring(last.text));
        ActionTooltip.Hide(GameTooltip);
    end);

    test("HideIfOwned puts the width back for the owner's tooltip and leaves another owner's alone", function()
        local owner, other = {}, {};
        GameTooltip:SetOwner(owner, "ANCHOR_RIGHT");
        GameTooltip:SetMinimumWidth(140, true);
        GameTooltip:Show();
        ActionTooltip.HideIfOwned(other);
        check(GameTooltip.shown and GameTooltip.minimumWidth > 0, "another owner's leave hid the tooltip");
        ActionTooltip.HideIfOwned(owner);
        check(not GameTooltip.shown and GameTooltip.minimumWidth == 0, "the owner's leave left the tooltip or its width");
    end);

    ---------------------------------------------------------------------------
    -- Show and Hide
    ---------------------------------------------------------------------------

    -- Each line goes through the client's function for its kind, a step in being ten pixels, and the
    -- minimum width the content needs is put back by Hide: left set, every tooltip after it in the
    -- session would come out as wide.
    test("Show writes each line through its kind's function on the owner's tooltip, and Hide puts the width back", function()
        Bind({ { type = Constants.SPELL, value = 585, key = "F1", seq = 1, conditions = { units = { focus = { reaction = 0 } } } } });
        local copy, owner = OnKey("F1"), {};
        local opts = { instructionKeys = { "LINE_TOOLTIP_INSTRUCTION_MESSAGE1" } };
        local lines = Lines(copy, opts);
        ActionTooltip.Show(owner, "ANCHOR_RIGHT", copy, opts);
        check(GameTooltip:IsOwned(owner) and GameTooltip.anchor == "ANCHOR_RIGHT" and GameTooltip.shown, "the tooltip is not up for the owner");
        check(GameTooltip.minimumWidth > 0 and GameTooltip.minimumWidthForced, "no minimum width was set");
        check(#GameTooltip.lines == #lines, "written " .. #GameTooltip.lines .. " lines of " .. #lines);
        local kinds = {};
        for i, line in ipairs(lines) do
            local written = GameTooltip.lines[i];
            check(written.text == line.text or line.kind == "blank", "line " .. i .. " reads " .. tostring(written.text));
            check(written.kind == line.kind, "line " .. i .. " of kind " .. line.kind .. " was written as " .. written.kind);
            check(written.color == line.color, "line " .. i .. " was written in another colour");
            check((written.leftOffset or 0) == (line.indent or 0) * 10, "line " .. i .. " stands at " .. tostring(written.leftOffset));
            check(written.wrap == line.wrap, "line " .. i .. " wraps " .. tostring(written.wrap));
            kinds[line.kind] = true;
        end
        for _, kind in ipairs({ "title", "highlight", "normal", "colored", "blank", "instruction" }) do
            check(kinds[kind], "no " .. kind .. " line was measured");
        end
        ActionTooltip.Hide(GameTooltip);
        check(not GameTooltip.shown and GameTooltip.minimumWidth == 0 and not GameTooltip.minimumWidthForced,
            "Hide left the tooltip up or the width set");
    end);

    return T;
end
