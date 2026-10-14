-- **What the reader is shown about an action.** No WoW client needed, which it used to be.
--
-- `ActionDisplay.lua` names an action and `ActionTooltip.lua` writes the block that hangs off it,
-- and both were out of reach here for one reason: they are `DebindUI.xml`'s files. Neither needs a
-- frame -- the first resolves a name, the second takes the tooltip as an argument and puts its
-- lines through the client's `GameTooltip_Add…` functions -- so `tests/run.lua` reads them now and
-- the words a reader sees are a value like any other.
--
-- **What is asked here is what the reader ends up looking at**, not which flag was set. The flags
-- have their own coverage (`issue_spec.lua`, `hovertwin_spec.lua`); what those cannot see is a
-- reason that is computed correctly and then not written down, or written down on the wrong row.

return function(DebindPrivate)
    local Constants = DebindPrivate.Constants;
    local LLL = DebindPrivate.L;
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

    local ME = "Player-1-DISPLAY";

    local function Bind(actions, switches)
        _G.UnitGUID = function() return ME; end
        _G.DebindVars = {
            dbver = Constants.DB_VERSION,
            layers = {
                account = { GENERAL = { [0] = actions } },
                [ME] = { [Constants.PLAYER_CLASS] = {} },
            },
            characters = { [ME] = { switches = {} } },
            migrated = {},
            switches = { account = { GENERAL = { [0] = switches or {} } } },
        };
        DebindPrivate.InitDB();
        check(DebindPrivate.UpdateBindings(DebindPrivate.Constants.REBUILD.EVERYTHING, nil, true) == true, "the rebuild declined");
    end

    --- One row's tooltip, as text.
    ---
    --- `suppressInactive` is on because the order list is the caller that draws unreachable rows at
    --- all: with it off, an action the solver dropped reads as inactive and the key line is greyed
    --- instead of carrying the reason.
    local function Tooltip(row)
        local tooltip = shim.newTooltip();
        DebindPrivate.AddActionToTooltip(tooltip, row.action, {
            offWorld = row.offWorld,
            suppressInactive = true,
        });
        return tooltip:text();
    end

    local function Says(row, key)
        return Tooltip(row):find(LLL[key], 1, true) ~= nil;
    end

    ---------------------------------------------------------------------------
    -- The reader's own condition rows
    ---------------------------------------------------------------------------

    -- **Edited under `Group`, so it is drawn under `Group`.** The value lives in `units.player`,
    -- which would put it under the `Units` label with the units the reader picked by name -- and
    -- then the menu they change it in and the line they read it on are two different places.
    -- `hover` and `"@"` are skipped there for the same reason.
    --
    -- **Its label carries no subject**, so whichever rows it sits between say whose life it is.
    -- Among the reader's own conditions it reads as the reader's; among the units they named it
    -- reads as theirs. That is what fixes the order, in both places, to the same one.
    --- **라벨이 아니라 값의 모양으로 잰다.** `addLabelLine`이 라벨을 서식 문자열에 넣어
    --- 내보내므로 툴팁 텍스트에는 라벨 키가 안 남는다. 대신 `Units` 묶음은 값 앞에
    --- 유닛 이름을 붙이고 제 줄은 안 붙이므로, 그 접두사가 있느냐가 곧 어느 묶음이냐다.
    test("the reader's own life is drawn on its own line, not under Units", function()
        Bind({
            { type = Constants.SPELL, value = 585, key = "F1", seq = 1,
                conditions = { units = { player = { dead = false } } } },
        }, {});

        local row = DebindPrivate.CollectActionsForKey("F1")[1];
        check(row, "the action is not on the key");
        local text = Tooltip(row);
        check(text:find(LLL["LIFE_ALIVE"], 1, true),
            "the condition is not drawn at all: " .. text);
        check(not text:find(LLL["UNIT_PLAYER"] .. " - ", 1, true),
            "it came out under the Units label: " .. text);
    end);

    -- **A resurrection names every branch this character has**, since which one goes out is the
    -- press's (§6-5 of `adding-spec-resolved-actions.md`). Restoration has all three.
    test("a resurrection's tooltip names each of its spells", function()
        shim.world.specIndex = 4;
        shim.world.spells[50769] = { name = "Revive" };
        shim.world.spells[212040] = { name = "Revitalize" };
        shim.world.spells[20484] = { name = "Rebirth" };
        Bind({ { type = Constants.RESURRECT, key = "F1", seq = 1 } }, {});

        local text = Tooltip(DebindPrivate.CollectActionsForKey("F1")[1]);
        for _, name in ipairs({ "Revive", "Revitalize", "Rebirth" }) do
            check(text:find(name, 1, true), name .. " is not named: " .. text);
        end
        shim.world.specIndex = nil;
    end);

    -- 순서까지 잰다. 위 테스트는 `Units` 묶음에서 빠졌다는 것만 말하는데, 이 줄의 뜻은
    -- **어느 줄들 사이에 있느냐**로 정해지므로 그것만으로는 모자란다.
    test("the reader's own life is drawn after the group line", function()
        Bind({
            { type = Constants.SPELL, value = 585, key = "F1", seq = 1,
                conditions = { groups = Constants.GROUP_PARTY,
                    units = { player = { dead = false } } } },
        }, {});

        local text = Tooltip(DebindPrivate.CollectActionsForKey("F1")[1]);
        local groupAt = text:find(LLL["GROUP_PARTY"], 1, true);
        local lifeAt = text:find(LLL["LIFE_ALIVE"], 1, true);
        check(groupAt and lifeAt, "one of the two lines is missing: " .. text);
        check(groupAt < lifeAt, "the life line came out above the group line: " .. text);
    end);

    -- 이름으로 고른 유닛은 그대로 `Units` 아래다. 위 갈래가 그 묶음까지 가져가면 안 된다.
    test("a unit the reader picked by name is still drawn under Units", function()
        Bind({
            { type = Constants.SPELL, value = 585, key = "F1", seq = 1,
                conditions = { units = { focus = { dead = false } } } },
        }, {});

        local row = DebindPrivate.CollectActionsForKey("F1")[1];
        local text = Tooltip(row);
        check(text:find(LLL["UNIT_FOCUS"] .. " - " .. LLL["LIFE_ALIVE"], 1, true),
            "the named unit lost its own block: " .. text);
    end);

    -- **The condition on the resolved target is drawn under `Units`**, where the menu that edits it
    -- lists it. The `Target` line says which unit was picked and nothing else.
    test("the resolved target's condition is drawn under Units, not on the Target line", function()
        Bind({
            { type = Constants.SPELL, value = 585, key = "F1", seq = 1, unit = "focus",
                conditions = { units = { ["@"] = { reaction = Constants.REACTION_HELP } } } },
        }, {});

        local row = DebindPrivate.CollectActionsForKey("F1")[1];
        check(row, "the action is not on the key");
        local text = Tooltip(row);
        local at = text:find(LLL["RESOLVED_TARGET"] .. " - ", 1, true);
        check(at and text:find(LLL["REACTION_HELP"], at, true),
            "the condition is not drawn under the resolved target: " .. text);
        check(not text:find(LLL["UNIT_FOCUS"] .. " - ", 1, true),
            "the Target line still carries a condition: " .. text);
    end);

    -- An action that takes no unit has the row too, so its condition is drawn the same way.
    test("a macro's resolved unit condition is drawn under Units", function()
        Bind({
            { type = Constants.MACROTEXT, value = "/say hi", key = "F1", seq = 1,
                conditions = { units = { ["@"] = { reaction = Constants.REACTION_HELP } } } },
        }, {});

        local text = Tooltip(DebindPrivate.CollectActionsForKey("F1")[1]);
        local at = text:find(LLL["RESOLVED_TARGET"] .. " - ", 1, true);
        check(at and text:find(LLL["REACTION_HELP"], at, true),
            "the condition is not drawn: " .. text);
    end);

    -- `none` has the row as well: it is aimed like an action with no target (2026-09-15, owner).
    test("an Always Ask action's resolved unit condition is drawn under Units", function()
        Bind({
            { type = Constants.SPELL, value = 585, key = "F1", seq = 1, unit = "none",
                conditions = { units = { ["@"] = { reaction = Constants.REACTION_HELP } } } },
        }, {});

        local text = Tooltip(DebindPrivate.CollectActionsForKey("F1")[1]);
        local at = text:find(LLL["RESOLVED_TARGET"] .. " - ", 1, true);
        check(at and text:find(LLL["REACTION_HELP"], at, true),
            "the condition is not drawn: " .. text);
    end);

    --- The kind of line one piece of text came out on, so a spec can tell "the reason is written"
    --- from "the reason is written in the colour that says the key is dead".
    local function LineKind(row, text)
        local tooltip = shim.newTooltip();
        DebindPrivate.AddActionToTooltip(tooltip, row.action, {
            offWorld = row.offWorld,
            suppressInactive = true,
        });
        for i = 1, #tooltip.lines do
            if (tooltip.lines[i].text and tooltip.lines[i].text:find(text, 1, true)) then
                return tooltip.lines[i].kind, tooltip.lines[i].color;
            end
        end
    end

    --- **A contradiction belongs to the unit that carries it.** The reader's own life line asks the
    --- same `units` category as the units they picked by name, so an un-narrowed question puts one
    --- unit's contradiction on a line about somebody else -- and the reader goes and edits a
    --- condition that was never wrong.
    test("another unit's contradiction leaves the reader's own life line alone", function()
        Bind({
            { type = Constants.SPELL, value = 585, key = "F1", seq = 1,
                conditions = { units = { player = { dead = false }, focus = { reaction = 0 } } } },
        }, {});

        local row = DebindPrivate.CollectActionsForKey("F1")[1];
        check(row, "the action is not on the key");
        local kind, color = LineKind(row, LLL["BINDING_ERROR_REACTIONS_NONE_SELECTED"]);
        check(kind == "colored" and color == ORANGE_FONT_COLOR,
            "the unit that carries the contradiction was not reported: " .. Tooltip(row));
        check(LineKind(row, LLL["LIFE_ALIVE"]) == "normal",
            "the reader's own life line was marked for another unit's contradiction");
    end);

    --- **The sentences the tooltip writes by name are drawn as issues too**: an axis with nothing
    --- picked, written in the value's place, and a macro nothing is named, written with its name.
    test("a sentence written in a value's place or with a name is in the issue colour", function()
        Bind({
            { type = Constants.SPELL, value = 585, key = "F1", seq = 1, conditions = { groups = 0 } },
            { type = Constants.MACRO, value = "DebindNoSuchMacro", key = "F2", seq = 2 },
        }, {});

        local kind, color = LineKind(DebindPrivate.CollectActionsForKey("F1")[1],
            LLL["BINDING_ERROR_GROUPS_NONE_SELECTED"]);
        check(kind == "colored" and color == ORANGE_FONT_COLOR,
            "nothing picked came out as " .. tostring(kind));
        kind, color = LineKind(DebindPrivate.CollectActionsForKey("F2")[1],
            format(LLL["BINDING_ERROR_MISSING_MACRO"], "DebindNoSuchMacro"));
        check(kind == "colored" and color == ORANGE_FONT_COLOR,
            "the missing macro came out as " .. tostring(kind));
    end);

    ---------------------------------------------------------------------------
    -- An axis with nothing picked is said once (`reorganizing-binding-issues.md` §3-6)
    --
    -- **The sentence stands where the axis's own line would**, and the value is not drawn beside it.
    -- The two used to come from two pieces of code that did not know about each other, so the same
    -- empty axis was said as "Not Selected" and again as a sentence under the unit's line.
    ---------------------------------------------------------------------------

    --- The tooltip's lines, in order, with the index of the first that contains `text`.
    local function Lines(row)
        local tooltip = shim.newTooltip();
        DebindPrivate.AddActionToTooltip(tooltip, row.action, { suppressInactive = true });
        local texts = {};
        for i = 1, #tooltip.lines do
            texts[i] = tooltip.lines[i].text or "";
        end
        local function at(text)
            for i = 1, #texts do
                if (texts[i]:find(text, 1, true)) then
                    return i;
                end
            end
        end
        local function count(text)
            local n = 0;
            for i = 1, #texts do
                if (texts[i]:find(text, 1, true)) then
                    n = n + 1;
                end
            end
            return n;
        end
        return at, count, table.concat(texts, "\n"), texts;
    end

    --- The start of a labelled axis line (`LabelledValue` in `ActionTooltip.lua`), whatever its axis.
    local LABELLED = "|cnWHITE_FONT_COLOR:";

    local function unitFrameRow(condition, key)
        Bind({ { type = Constants.SPELL, value = 585, key = key or "BUTTON3", seq = 1,
            conditions = { units = condition } } }, {});
        local row = DebindPrivate.CollectActionsForKey(key or "BUTTON3")[1];
        check(row, "the action is not on the key");
        return row;
    end

    test("no role with party frames only is said once, where the role line would be", function()
        local at, count, text = Lines(unitFrameRow({ unitframe = {
            frameTypes = Constants.FRAMETYPE_GROUP, role = 0 } }));
        local sentence = LLL["BINDING_ERROR_ROLES_NONE_SELECTED"];
        check(count(sentence) == 1, "the sentence came out " .. count(sentence) .. " times:\n" .. text);
        check(count(LLL["CONDITION_ROLE"] .. ":") == 0, "the empty value was drawn too:\n" .. text);
        check(at(LLL["CONDITION_FRAMETYPES"] .. ":") < at(sentence), "the sentence is above the frame types:\n" .. text);
    end);

    test("no role beside other frame types is said once, where the role line would be", function()
        local at, count, text = Lines(unitFrameRow({ unitframe = {
            frameTypes = Constants.FRAMETYPE_GROUP + Constants.FRAMETYPE_PLAYER, role = 0 } }));
        local sentence = LLL["BINDING_ERROR_ROLES_NONE_ON_GROUP_FRAMES"];
        check(count(sentence) == 1, "the sentence came out " .. count(sentence) .. " times:\n" .. text);
        check(count(LLL["CONDITION_ROLE"] .. ":") == 0, "the empty value was drawn too:\n" .. text);
        check(at(LLL["CONDITION_FRAMETYPES"] .. ":") < at(sentence), "the sentence is above the frame types:\n" .. text);
    end);

    -- **Without party or raid frames the role narrows nothing**, the way the menu locks it there.
    test("a role without party or raid frames draws nothing", function()
        local _, count, text = Lines(unitFrameRow({ unitframe = {
            frameTypes = Constants.FRAMETYPE_PLAYER, role = Constants.ROLE_TANK } }));
        check(count(LLL["CONDITION_ROLE"] .. ":") == 0, "the role line was drawn:\n" .. text);
        check(count(LLL["ROLE_TANK"]) == 0, "the role was drawn:\n" .. text);
    end);

    -- The other half: with party frames a picked role is an ordinary value line.
    test("a role with party or raid frames is drawn as its value", function()
        local _, count, text = Lines(unitFrameRow({ unitframe = {
            frameTypes = Constants.FRAMETYPE_GROUP, role = Constants.ROLE_TANK } }));
        check(count(LLL["CONDITION_ROLE"] .. ":") == 1, "the role line is missing:\n" .. text);
    end);

    test("no frame type is said once, where the frame type line would be", function()
        local at, count, text, texts = Lines(unitFrameRow({ unitframe = { frameTypes = 0 } }));
        local sentence = LLL["BINDING_ERROR_HOVER_NONE_SELECTED"];
        check(count(sentence) == 1, "the sentence came out " .. count(sentence) .. " times:\n" .. text);
        -- **Whatever word it would be drawn in**: no axis line at all stands beside the sentence.
        check(count(LABELLED) == 0, "an axis line was drawn beside the sentence:\n" .. text);
        check(texts[at(sentence) - 1] == LLL["UNIT_HOVER"] .. " - " .. LLL["CONDITION_UNIT_EXISTS"],
            "the unit's line carries something more:\n" .. text);
    end);

    test("no reaction is said once, under the unit's line", function()
        local at, count, text, texts = Lines(unitFrameRow({ focus = { reaction = 0 } }, "F1"));
        local sentence = LLL["BINDING_ERROR_REACTIONS_NONE_SELECTED"];
        check(count(sentence) == 1, "the sentence came out " .. count(sentence) .. " times:\n" .. text);
        -- **The whole line**, so any word for the empty reaction joined onto it fails here.
        check(texts[at(sentence) - 1] == LLL["UNIT_FOCUS"] .. " - " .. LLL["CONDITION_UNIT_EXISTS"],
            "the sentence is not under a unit line that says nothing more:\n" .. text);
    end);

    --- **The Resolved Unit line carries its box where the box reaches a binding**, and the empty
    --- reaction under it is the sentence that says the action still runs
    --- (`falling-back-when-the-resolved-unit-fails.md` §7).
    test("the Resolved Unit line says its box is ticked, with the kept reaction under it", function()
        Bind({ { type = Constants.SPELL, value = 585, key = "F1", seq = 1,
            casting = { fallbackToSelf = true },
            conditions = { units = { ["@"] = { exists = true, reaction = 0 } } } } }, {});
        local row = DebindPrivate.CollectActionsForKey("F1")[1];
        check(row, "the action is not on the key");
        local at, count, text, texts = Lines(row);
        local sentence = LLL["BINDING_ERROR_REACTIONS_NONE_FALLS_BACK"];
        check(count(sentence) == 1, "the sentence came out " .. count(sentence) .. " times:\n" .. text);
        check(texts[at(sentence) - 1] == LLL["RESOLVED_TARGET"] .. " - " .. LLL["CONDITION_UNIT_EXISTS"]
                .. " (" .. LLL["RESOLVED_TARGET_FALLBACK"] .. ")",
            "the sentence is not under the Resolved Unit line with its box:\n" .. text);

        local plain = unitFrameRow({ ["@"] = { exists = true, reaction = Constants.REACTION_HELP } }, "F1");
        local _, plainCount, plainText = Lines(plain);
        check(plainCount(LLL["RESOLVED_TARGET_FALLBACK"]) == 0, "the box is said without being ticked:\n" .. plainText);

        -- Ticked on an action with a unit picked, where no binding goes out without one.
        Bind({ { type = Constants.SPELL, value = 585, key = "F1", seq = 1, unit = "target",
            casting = { fallbackToSelf = true },
            conditions = { units = { ["@"] = { exists = true, reaction = Constants.REACTION_HELP } } } } }, {});
        local _, pickedCount, pickedText = Lines(DebindPrivate.CollectActionsForKey("F1")[1]);
        check(pickedCount(LLL["RESOLVED_TARGET_FALLBACK"]) == 0,
            "the box is said on an action it does nothing for:\n" .. pickedText);
    end);

    -- **Two axes empty on one unit are two sentences.** The unit's line used to carry the first issue
    -- the check folded to, and the second was not said anywhere.
    test("two empty axes on one unit are both said", function()
        local _, count, text = Lines(unitFrameRow({ unitframe = { reaction = 0, frameTypes = 0 } }));
        check(count(LLL["BINDING_ERROR_REACTIONS_NONE_SELECTED"]) == 1, "the reaction is not said:\n" .. text);
        check(count(LLL["BINDING_ERROR_HOVER_NONE_SELECTED"]) == 1, "the frame types are not said:\n" .. text);
    end);

    --- **The usual target draws no Hover Cast line, stored or not**, being the default
    --- (`taking-off-out-of-hover-cast.md` §4-1); the two other values each draw theirs.
    test("only a Hover Cast value off the usual target draws its line", function()
        for _, case in ipairs({ { "usual", nil }, { "cast", "CASTING_POINTED_CAST" },
                { "skip", "CASTING_SKIP" } }) do
            Bind({
                { type = Constants.SPELL, value = 585, key = "F1", seq = 1,
                    casting = { hoverCast = case[1] } },
            }, {});
            local row = DebindPrivate.CollectActionsForKey("F1")[1];
            check(row, case[1] .. ": the action is not on the key");
            local text = Tooltip(row);
            if (case[2]) then
                check(Says(row, case[2]), case[1] .. ": the value is set and nothing says so: " .. text);
            else
                check(not Says(row, "POINTED_UNIT_CAST"), case[1] .. ": the default was drawn: " .. text);
            end
        end
    end);

    --- Where in the tooltip one piece of text first comes out, or nil.
    local function LineIndex(row, text)
        local tooltip = shim.newTooltip();
        DebindPrivate.AddActionToTooltip(tooltip, row.action, { suppressInactive = true });
        for i = 1, #tooltip.lines do
            if (tooltip.lines[i].text and tooltip.lines[i].text:find(text, 1, true)) then
                return i, tooltip.lines[i];
            end
        end
    end

    --- **An action nobody changed has no Cast Options block.** The tooltip draws a value only where
    --- it narrows something, and four lines of defaults on every action narrow nothing.
    test("an action with Cast Options left alone has no Cast Options block", function()
        Bind({ { type = Constants.SPELL, value = 585, key = "F1", seq = 1 } }, {});

        local row = DebindPrivate.CollectActionsForKey("F1")[1];
        check(row, "the action is not on the key");
        check(not Says(row, "CASTING"), "a block of defaults was drawn: " .. Tooltip(row));
    end);

    --- **Values that leave no plain press are an issue on the Cast Options block**, which is where
    --- the values that caused it are. The block stands right under the key.
    test("skip with Normal Cast off draws the block under the key and marks it", function()
        Bind({
            { type = Constants.SPELL, value = 585, key = "F1", seq = 1,
                casting = { normalCast = false, hoverCast = "skip" } },
        }, {});

        local row = DebindPrivate.CollectActionsForKey("F1")[1];
        check(row, "the action is not on the key");
        check(row.issue == Constants.BINDING_ISSUE_NOTHING_RUNS,
            "the row carries " .. tostring(row.issue));
        check(row.notRunning == nil, "the row carries a reason: " .. tostring(row.notRunning));
        local text = Tooltip(row);
        -- The label line is a format string with the label in it, so the value lines are what can be
        -- found; the key's own value line (`F1`) is what they have to come after.
        local keyAt = LineIndex(row, "F1");
        check(keyAt, "the key line is missing: " .. text);
        local firstAt = LineIndex(row, LLL["POINTED_UNIT_CAST"] .. ":");
        for _, word in ipairs({ LLL["POINTED_UNIT_CAST"], LLL["CASTING_NORMAL"] }) do
            local at = LineIndex(row, word .. ":");
            check(at and keyAt < at, word .. " is not drawn under the key: " .. text);
        end
        check(firstAt == keyAt + 3, "something stands between the key and the block: " .. text);
    end);

    --- **An action the reader turned off says so as a reason, in the disabled colour**, the way the
    --- specialization line does. Nothing asks them to change anything, and the issue above is gone
    --- because turning it off is how that one is answered.
    test("an action turned off draws its reason and no issue", function()
        Bind({
            { type = Constants.SPELL, value = 585, key = "F1", seq = 1, disabled = true,
                casting = { normalCast = false, hoverCast = "skip" } },
        }, {});

        local row = DebindPrivate.CollectActionsForKey("F1")[1];
        check(row, "the action is not on the key");
        check(row.issue == nil, "the row carries an issue: " .. tostring(row.issue));
        check(row.notRunning == "DISABLED", "the row carries no reason: " .. tostring(row.notRunning));
        local text = Tooltip(row);
        local reasonAt, reason = LineIndex(row, LLL["LINE_TOOLTIP_NOT_RUNNING_DISABLED"]);
        check(reasonAt, "the reason is missing: " .. text);
        check(reason.kind ~= "colored" and reason.text:find(DISABLED_FONT_COLOR:WrapTextInColorCode(""):sub(1, 10), 1, true),
            "the reason is not in the disabled colour: " .. text);
    end);

    --- **Hover Cast's value does not reach the bare left click** (`HoverCastChoiceOf`,
    --- `deciding-what-a-press-runs.md` §5), so the row runs and has no reason to give. The line
    --- is drawn all the same, because what that key answers with is the pointed unit.
    test("Hover Cast left at its default on the bare left click draws the pointed unit anyway", function()
        Bind({
            { type = Constants.SPELL, value = 585, key = "BUTTON1", seq = 1 },
        }, {});

        local row = DebindPrivate.CollectActionsForKey("BUTTON1")[1];
        check(row, "the action is not on the key");
        check(row.issue == nil, "the row carries an issue: " .. tostring(row.issue));
        check(row.castingOff == nil, "the row carries a reason: " .. tostring(row.castingOff));
        local text = Tooltip(row);
        check(LineIndex(row, LLL["POINTED_UNIT_CAST"] .. ":"), "the Hover Cast line is missing: " .. text);
        check(not Says(row, "LINE_TOOLTIP_CASTING_NONE_LEFT"), "every press was called off: " .. text);
    end);

    --- **The contradiction on the bare click is said at the key and at the unit**, since Cast Options
    --- has nothing off to draw a block for and a reason line would have nowhere to stand.
    test("the bare click with the pointed unit [none] says so at the key and at the unit", function()
        Bind({
            { type = Constants.SPELL, value = 585, key = "BUTTON1", seq = 1,
                conditions = { units = { unitframe = { exists = false } } } },
        }, {});

        local row = DebindPrivate.CollectActionsForKey("BUTTON1")[1];
        check(row, "the action is not on the key");
        check(row.issue == Constants.BINDING_ISSUE_KEY_RULED_OUT,
            "the row's issue: " .. tostring(row.issue));
        check(row.notRunning == nil, "also given as a reason: " .. tostring(row.notRunning));
        local tooltip = shim.newTooltip();
        DebindPrivate.AddActionToTooltip(tooltip, row.action, { suppressInactive = true });
        -- **A sentence each, and the one beside the condition names the mode the reader picked.**
        -- Printed unfilled it would carry a bare `%s` onto the screen.
        local atKey = LLL["BINDING_ERROR_KEY_RULED_OUT"];
        local atUnit = LLL["BINDING_ERROR_CONDITION_NEVER_ON_KEY"]:format(
            LLL["CONDITION_UNIT_DOES_NOT_EXIST"]);
        local seen = {};
        for i = 1, #tooltip.lines do
            seen[tooltip.lines[i].text] = (seen[tooltip.lines[i].text] or 0) + 1;
        end
        check(seen[atKey] == 1 and seen[atUnit] == 1,
            "the two sentences came out " .. tostring(seen[atKey]) .. " / " .. tostring(seen[atUnit])
            .. ": " .. tooltip:text());
    end);

    --- **A Broken Action's row says what it was, and its tooltip what to do about it** (`SanitizeAction`,
    --- §6-6 item 2 of `sanitizing-actions-with-one-function.md`). The sentence names the [Replace]
    --- item; printed unfilled it would carry a bare `%s` onto the screen.
    test("a broken action says what it was and what to do", function()
        Bind({
            { type = Constants.MACRO, value = 4, key = "F1", seq = 1 },
        }, {});

        local row = DebindPrivate.CollectActionsForKey("F1")[1];
        check(row and row.action.type == Constants.INVALID, "the action did not load as a broken one");
        local _, _, name = DebindPrivate.DebindUI.NameAndIconForAction(row.action);
        check(name == LLL["TYPE_MACRO"] .. " 4", "the row's name: " .. name);
        local sentence = LLL["BINDING_ERROR_INVALID_ACTION"]:format(LLL["REPLACE_ACTION"]);
        local tooltip = shim.newTooltip();
        DebindPrivate.AddIssueMarkToTooltip(tooltip, row.action);
        check(tooltip:text():find(sentence, 1, true), "the sentence is missing: " .. tooltip:text());
    end);

    --- **What it was came from somebody else's string**, so it is drawn as text: a `|` is the client's
    --- markup, and a long body would stretch the row.
    test("a broken action's old type and value are drawn as text, on one short line", function()
        Bind({
            { type = "|cffff0000bad", value = "|Hitem:1|h[x]|h", key = "F1", seq = 1 },
            { type = "zz", value = string.rep("a", 200) .. "\nsecond line", key = "F2", seq = 1 },
        }, {});

        local _, _, name = DebindPrivate.DebindUI.NameAndIconForAction(
            DebindPrivate.CollectActionsForKey("F1")[1].action);
        check(name == "||cffff0000bad ||Hitem:1||h[x]||h", "markup reached the row: " .. name);

        _, _, name = DebindPrivate.DebindUI.NameAndIconForAction(
            DebindPrivate.CollectActionsForKey("F2")[1].action);
        check(#name < 100, "a long value stretched the row: " .. #name .. " bytes");
        check(not name:find("\n", 1, true), "the row's name broke onto a second line");
    end);

    --- **Only what differs is drawn.** One value changed is one line, in the menu's own words.
    test("one Cast Options value changed draws that one line", function()
        Bind({
            { type = Constants.SPELL, value = 585, key = "F1", seq = 1,
                casting = { selfCastKey = "skip" } },
        }, {});

        local row = DebindPrivate.CollectActionsForKey("F1")[1];
        local text = Tooltip(row);
        check(text:find(LLL["CASTING_SKIP"], 1, true), "the changed value is missing: " .. text);
        check(not text:find(FOCUS_CAST_KEY_TEXT, 1, true), "an unchanged row was drawn: " .. text);
        check(not text:find(LLL["CASTING_NORMAL"], 1, true), "an unchanged row was drawn: " .. text);
        check(not Says(row, "LINE_TOOLTIP_CASTING_NONE_LEFT"), "a reason with presses left: " .. text);
        check(row.castingOff == nil, "a reason with presses left: " .. tostring(row.castingOff));
    end);


    ---------------------------------------------------------------------------
    -- The Hover Cast mark
    ---------------------------------------------------------------------------

    --- **The mark says what the action tooltip's Hover Cast line says, in the same words.** Two
    --- wordings of one setting on one row leave the reader to work out whether they agree.
    test("the Hover Cast mark draws the action tooltip's Hover Cast line", function()
        Bind({
            { type = Constants.SPELL, value = 585, key = "F1", seq = 1,
                casting = { hoverCast = "usual", hoverCastMode = "mouseover" } },
        }, {});

        local row = DebindPrivate.CollectActionsForKey("F1")[1];
        check(row, "the action is not on the key");
        local _, line = LineIndex(row, LLL["POINTED_UNIT_CAST"] .. ":");
        check(line, "the action tooltip has no Hover Cast line: " .. Tooltip(row));

        local tooltip = shim.newTooltip();
        DebindPrivate.AddHoverCastMarkToTooltip(tooltip, row.action);
        check(#tooltip.lines == 1 and tooltip.lines[1].text == line.text,
            "the mark says something else: " .. tooltip:text() .. "\nagainst: " .. line.text);
    end);

    ---------------------------------------------------------------------------
    -- The group heading's issue mark
    ---------------------------------------------------------------------------

    --- **The heading says that something is wrong, never what.** A group holds several actions and
    --- each can hold several problems, and a list of sentences under the heading cannot say which
    --- action each belongs to. What they are is the row mark's tooltip, which the heading points at.
    ---
    --- **One title whatever the issue is** (owner, 2026-10-07): an issue that keeps its action and
    --- one that leaves it out are both an action sometimes or always skipped.
    local function TwoIssueRows()
        Bind({
            { type = Constants.SPELL, value = 585, key = "BUTTON3", seq = 1,
                conditions = { units = { unitframe = {
                    frameTypes = Constants.FRAMETYPE_GROUP + Constants.FRAMETYPE_PLAYER, role = 0 } } } },
            { type = Constants.SPELL, value = 586, key = "BUTTON3", seq = 2,
                conditions = { units = { focus = { reaction = 0 } } } },
        }, {});

        local rows = DebindPrivate.CollectActionsForKey("BUTTON3");
        local kept, omitted;
        for _, row in ipairs(rows) do
            check(not DebindPrivate.IsInactiveAction(row.action),
                "a row is inactive, so the heading would not ask it: " .. tostring(row.issue));
            if (row.issue == Constants.BINDING_ISSUE_ROLES_NONE_ON_GROUP_FRAMES) then
                kept = row;
            elseif (row.issue == Constants.BINDING_ISSUE_REACTIONS_NONE_SELECTED) then
                omitted = row;
            end
        end
        check(kept and omitted, "the key does not hold the two issue rows");
        return rows, kept, omitted;
    end

    test("the heading's issue mark has one title and points at the rows", function()
        local rows, kept, omitted = TwoIssueRows();
        check(DebindPrivate.GroupHasIssue(rows), "the heading carries no mark");
        check(DebindPrivate.GroupHasIssue({ kept }), "a group with a kept issue carries no mark");

        local tooltip = shim.newTooltip();
        DebindPrivate.AddGroupIssuesToTooltip(tooltip);
        local text = tooltip:text();
        check(tooltip.lines[1].kind == "title" and tooltip.lines[1].text == LLL["ORDER_FLAG_ISSUE"],
            "the title is not the issue flag: " .. text);
        check(text:find(LLL["MARK_TOOLTIP_GROUP_ISSUE_DESC"], 1, true), "the description is missing: " .. text);
        for _, row in ipairs({ kept, omitted }) do
            for _, issue in ipairs(DebindPrivate.GetBindingIssues(row.action)) do
                check(not text:find(DebindPrivate.IssueSentence(issue.code, issue.arg), 1, true),
                    "a row's own problem is written on the heading: " .. text);
            end
        end
        check(text:find(LLL["MARK_TOOLTIP_GROUP_ISSUE_INSTRUCTION"], 1, true),
            "nothing points at the rows: " .. text);
    end);

    --- The row's own mark: the same title for either issue, the description under it, and every
    --- problem written once.
    test("the row's issue mark has one title for either issue", function()
        local _, kept, omitted = TwoIssueRows();
        for _, row in ipairs({ kept, omitted }) do
            local tooltip = shim.newTooltip();
            DebindPrivate.AddIssueMarkToTooltip(tooltip, row.action);
            local text = tooltip:text();
            check(tooltip.lines[1].kind == "title" and tooltip.lines[1].text == LLL["ORDER_FLAG_ISSUE"],
                "the title is not the issue flag: " .. text);
            check(tooltip.lines[2].text == LLL["MARK_TOOLTIP_ISSUE_DESC"], "the description is not second: " .. text);
            local titles = 0;
            for i = 1, #tooltip.lines do
                if (tooltip.lines[i].text == LLL["ORDER_FLAG_ISSUE"]) then
                    titles = titles + 1;
                end
            end
            check(titles == 1, "the flag is written " .. titles .. " times: " .. text);
            for _, issue in ipairs(DebindPrivate.GetBindingIssues(row.action)) do
                check(text:find(DebindPrivate.IssueSentence(issue.code, issue.arg), 1, true),
                    "a problem is missing: " .. text);
            end
        end
    end);

    ---------------------------------------------------------------------------
    -- Unreachable, and the row that covers it
    ---------------------------------------------------------------------------

    -- **Two records saying exactly the same thing.** The later one can never win, so the solver
    -- drops it, and it is the one with something to report.
    --
    -- **Three readings, and the middle one is the only one that looks like the point.** That the
    -- dropped row says so is the obvious half; that the row which covered it stays quiet is what
    -- separates "this row is unreachable" from "this key has something wrong with it", and a reader
    -- told the wrong one of those goes and edits the record that was working.
    --
    -- **The third is the order list's other-specialization view.** Unreachable is an answer out of
    -- a key map this record was never in, so the tooltip has to drop it there -- otherwise every
    -- row a reader looks at from another specialization is marked unreachable and none of them is.
    test("an unreachable row says so, the row covering it does not, and off-spec neither", function()
        Bind({
            { type = Constants.SPELL, value = 585, key = "F1", seq = 1,
                conditions = { combat = true } },
            { type = Constants.SPELL, value = 586, key = "F1", seq = 2,
                conditions = { combat = true } },
        }, {});

        local subject, cover;
        for _, row in ipairs(DebindPrivate.CollectActionsForKey("F1")) do
            if (row.unreachable) then subject = row; else cover = row; end
        end
        check(subject and cover, "the solver dropped nothing, so there is no pair to compare");
        check(cover.issue == nil, "the covering row picked up an issue: " .. tostring(cover.issue));

        check(not Says(cover, "BINDING_ERROR_UNREACHABLE"),
            "the working row's tooltip called itself unreachable");
        check(Says(subject, "BINDING_ERROR_UNREACHABLE"),
            "the dropped row's tooltip says nothing about why");

        -- Only the flag is set here: the real path recomputes `issue` from it, and the record's
        -- shape is what the tooltip reads.
        subject.offWorld = true;
        check(not Says(subject, "BINDING_ERROR_UNREACHABLE"),
            "a row read from another specialization was still called unreachable");
    end);

    -- **Suppression reaches one branch and must not reach the next.** A META click over a unit
    -- frame is invalid wherever it is read from -- nothing about that comes out of a key map -- so
    -- an off-spec view that swallowed it would leave a reader with a key that cannot work and a
    -- tooltip that says nothing is wrong.
    test("a key that is invalid anywhere is still called invalid off-spec", function()
        Bind({ { type = Constants.SPELL, value = 585, key = "META-BUTTON2", seq = 1,
            conditions = { units = { unitframe = {} } } } }, {});

        local row = DebindPrivate.CollectActionsForKey("META-BUTTON2")[1];
        check(row, "no row stood on META-BUTTON2");
        check(row.issue == Constants.BINDING_ISSUE_NOT_SUPPORTED_META_CLICK,
            "the row is not carrying the META click issue: " .. tostring(row.issue));

        row.offWorld = true;
        check(Says(row, "BINDING_ERROR_NOT_SUPPORTED_META_CLICK"),
            "being read from another specialization turned off the key validity check too");
    end);

    ---------------------------------------------------------------------------
    -- What the picker offers for a switch
    ---------------------------------------------------------------------------

    -- **One row, whatever the profile holds.** The special tab offered three per defined switch
    -- until 3c; it offers one that names no switch, and which switch is chosen in the action's own
    -- menu afterwards (§6-C of `redesigning-custom-states.md`).
    --
    -- **The name is asked for, because a row that cannot be named is not drawn at all.**
    -- `NameAndIconForAction` formats the switch name into the label, and a target-less row has none
    -- -- so a resolver that raised or answered `"?"` would take the row out of the list and the
    -- count above would read zero rather than three.
    --
    -- **The second half is the key.** An action that names no switch must not bind: it is finished
    -- in the menu, and binding it half-made would fire a switch nobody chose. Without picking one
    -- afterwards, "it did not bind" also describes a row that never binds.
    test("the picker offers one switch row, unnamed, and it binds nothing until told which",
        function()
            Bind({}, { ["$picked"] = { mode = Constants.SWITCH_MODES.MANUAL } });

            local special;
            for _, category in ipairs(DebindPrivate.ActionCatalog.GetCategories()) do
                if (category.key == "special") then special = category; end
            end
            check(special, "the special category is not in the catalog");

            local rows, sample = 0, nil;
            for _, entry in ipairs(DebindPrivate.ActionCatalog.GetEntries(special)) do
                if (Constants.SETSWITCH_MODES[entry.type]) then
                    rows = rows + 1;
                    sample = entry;
                end
            end
            check(rows == 1, "the picker draws " .. rows .. " switch rows, not one");
            check(sample.value == nil,
                "the row already names a switch: " .. tostring(sample.value));
            check(sample.name and sample.name ~= "?",
                "the row could not be named: " .. tostring(sample.name));

            local action = { type = sample.type, value = sample.value, key = "F1", seq = 1 };
            Bind({ action }, { ["$picked"] = { mode = Constants.SWITCH_MODES.MANUAL } });
            check(DebindPrivate.KeyMap["F1"] == nil,
                "an action that names no switch bound anyway");

            action.value = "$picked";
            check(DebindPrivate.UpdateBindings(DebindPrivate.Constants.REBUILD.EVERYTHING, nil, true) == true, "the second rebuild declined");
            check(DebindPrivate.KeyMap["F1"],
                "picking a switch was not enough to make the action bind");
        end);

    --- **An icon is a file id or an atlas name, and the `A:` prefix is the only thing telling them
    --- apart.** Handing an atlas to `SetTexture` draws nothing and raises nothing, so a caller that
    --- misses the fork leaves one blank square on one screen and says so nowhere.
    ---
    --- Seven callers draw an action's icon and they all go through `SetActionIcon` now, which is
    --- what makes the convention worth pinning here: with one reader left, the way to break it is to
    --- change what the writer emits, which `actionbutton_spec` asks.
    local function drawnBy(icon)
        local drawn;
        local texture = {
            SetAtlas = function(_, atlas) drawn = { how = "atlas", value = atlas }; end,
            SetTexture = function(_, tex) drawn = { how = "texture", value = tex }; end,
        };
        DebindPrivate.DebindUI.SetActionIcon(texture, icon);
        return drawn;
    end

    test("an atlas icon is drawn as an atlas, a file id as a texture", function()
        local atlas = drawnBy("A:common-icon-undo");
        check(atlas.how == "atlas", "an A: icon went to SetTexture");
        check(atlas.value == "common-icon-undo", "the A: prefix was not taken off");

        local file = drawnBy(135953);
        check(file.how == "texture", "a file id went to SetAtlas");
        check(file.value == 135953, "the file id was altered on the way");

        -- A nil clears the texture rather than being skipped, which is what makes a row that lost
        -- its action go blank instead of keeping the last one's picture.
        check(drawnBy(nil).how == "texture", "a nil icon did not reach SetTexture");
    end);

    ---------------------------------------------------------------------------
    -- A `known` the rebuild has already settled
    ---------------------------------------------------------------------------

    -- **A spell that is not there has to say so on the row**, though the rebuild no longer settles
    -- that answer and the press asks it again (`Spells.KnownMissing`). With nothing on the row a
    -- reader is looking at a binding that is not firing and no word about it.
    --
    -- It takes `noSpell`, the flag that already means "that spell is not there". **It stays with
    -- the live layer's rows in the filter**, which goes by the layer and not by whether a row fires.
    --
    -- The world is stood up before the first rebuild: `Spells` builds its table once.
    test("a known that does not hold marks the row, and one that holds does not", function()
        for spellID, learned in pairs({ [1000] = true, [1001] = false }) do
            shim.world.spellbook[spellID] = true;
            shim.world.spells[spellID] = { name = "Spell " .. spellID, levelLearned = 10 };
            shim.world.knownSpells[spellID] = learned or nil;
        end

        Bind({
            { type = Constants.SPELL, value = 1001, key = "F1", seq = 1,
                conditions = { known = true } },
            { type = Constants.SPELL, value = 1000, key = "F2", seq = 1,
                conditions = { known = true } },
        }, {});

        local missing = DebindPrivate.CollectActionsForKey("F1")[1];
        check(missing.noSpell == true,
            "the row that does not hold was not marked: " .. tostring(missing.noSpell));
        check(not DebindPrivate.IsRowOffSpec(missing), "it was filed with the inactive layers");

        local held = DebindPrivate.CollectActionsForKey("F2")[1];
        check(held.noSpell == nil,
            "the row that holds was marked: " .. tostring(held.noSpell));
    end);

    ---------------------------------------------------------------------------
    -- An action stored outside this character (`showing-live-bindings-in-storage.md` 4절)
    --
    -- The Storage tab draws every character's cells, and a tooltip that answered each line for
    -- the character logged in described a mage's action as a druid's.
    ---------------------------------------------------------------------------

    local MAGE_ID = 8;

    --- A tooltip for `action` as stored at `owner, class, spec`, with the opts the Storage tab
    --- hands it (`TooltipOptsForCell`).
    local function CellTooltip(action, owner, class, spec)
        local tooltip = shim.newTooltip();
        DebindPrivate.AddActionToTooltip(tooltip, action,
            DebindPrivate.TooltipOptsForCell(owner, class, spec, { suppressInactive = true }));
        return tooltip:text();
    end

    local OTHER = "Player-1-OTHER";

    -- On-world is a cell this character loads for the spec being played: its own character cells
    -- and this class's account cells, at spec 0 or that spec. Everything else is somewhere else.
    test("which cells the tooltip answers for this character", function()
        Bind({}, {});
        shim.world.specIndex = 2;
        local cases = {
            { ME, Constants.PLAYER_CLASS, 0, false }, { ME, Constants.PLAYER_CLASS, 2, false },
            { ME, Constants.PLAYER_CLASS, 3, true },
            { "account", "GENERAL", 0, false }, { "account", Constants.PLAYER_CLASS, 0, false },
            { "account", Constants.PLAYER_CLASS, 2, false }, { "account", Constants.PLAYER_CLASS, 1, true },
            { "account", "MAGE", 0, true }, { OTHER, Constants.PLAYER_CLASS, 0, true },
            { OTHER, "MAGE", 2, true },
        };
        for _, case in ipairs(cases) do
            local opts = DebindPrivate.TooltipOptsForCell(case[1], case[2], case[3]);
            check((opts.offWorld == true) == case[4], ("%s %s %d: offWorld %s"):format(
                case[1], case[2], case[3], tostring(opts.offWorld)));
        end
        shim.world.specIndex = nil;
    end);

    -- 4-1: the Storage tab passed nothing, so a druid read a mage's condition as theirs.
    test("another class's specialization condition is not called the one not being played", function()
        Bind({}, {});
        local action = { type = Constants.SPELL, value = 1,
            conditions = { specs = { [MAGE_ID] = Constants.SpecIndexFlag(1) } } };
        local text = CellTooltip(action, OTHER, "MAGE", 1);
        check(not text:find(LLL["LINE_TOOLTIP_SPEC_INACTIVE"], 1, true), "the inactive line: " .. text);
    end);

    -- The class looked at is the one named by specialization; a mage's Arcane read as "Mage" while
    -- the druid's own were named one by one.
    test("a specialization condition names the specializations of the class looked at", function()
        Bind({}, {});
        local action = { type = Constants.SPELL, value = 1,
            conditions = { specs = { [MAGE_ID] = Constants.SpecIndexFlag(1) } } };
        local text = CellTooltip(action, OTHER, "MAGE", 1);
        check(text:find("Arcane", 1, true), "not named by specialization: " .. text);
    end);

    -- bonusbar:1 is Cat Form on a druid and nothing on a mage.
    test("a bar condition is labelled for the class looked at", function()
        shim.world.spells[768] = { name = "Cat Form" };
        Bind({}, {});
        local action = { type = Constants.SPELL, value = 1, conditions = { bonusbars = 2 ^ 1 } };
        local druid = CellTooltip(action, ME, Constants.PLAYER_CLASS, 0);
        check(druid:find("Cat Form", 1, true), "the druid's own lost its label: " .. druid);
        local mage = CellTooltip(action, OTHER, "MAGE", 0);
        check(mage:find("[bonusbar:1]", 1, true) and not mage:find("Cat Form", 1, true),
            "the mage's: " .. mage);
    end);

    -- A character's macros are that character's, and this client cannot read another's.
    test("a macro nobody here has is not called missing on another character's action", function()
        Bind({}, {});
        local action = { type = Constants.MACRO, value = "DebindNoSuchMacro" };
        local sentence = DebindPrivate.IssueSentence(Constants.BINDING_ISSUE_MISSING_MACRO, "DebindNoSuchMacro");
        local mine = CellTooltip(action, ME, Constants.PLAYER_CLASS, 0);
        check(mine:find(sentence, 1, true), "this character's is no longer judged: " .. mine);
        local theirs = CellTooltip(action, OTHER, Constants.PLAYER_CLASS, 0);
        check(not theirs:find(sentence, 1, true), "judged on another character: " .. theirs);
    end);

    --- The druid's two dispels, by name.
    local function DruidDispels()
        shim.world.spells[2782] = { name = "Remove Corruption" };
        shim.world.spells[88423] = { name = "Nature's Cure" };
    end

    -- 4-3: a specialization cell somewhere else draws that specialization's spells. Playing
    -- Restoration (Nature's Cure), Feral's layer of this character casts Remove Corruption.
    test("a specialization cell names that specialization's spells", function()
        DruidDispels();
        shim.world.specIndex = 4;
        Bind({}, {});
        local text = CellTooltip({ type = Constants.DISPEL }, ME, Constants.PLAYER_CLASS, 2);
        shim.world.specIndex = nil;
        check(text:find("Feral:|r Remove Corruption", 1, true) and not text:find("Nature's Cure", 1, true),
            "the played specialization's: " .. text);
    end);

    -- And a class-wide cell somewhere else names each specialization's, under its name.
    test("a class-wide cell names every specialization's spells", function()
        DruidDispels();
        Bind({}, {});
        local text = CellTooltip({ type = Constants.DISPEL }, OTHER, Constants.PLAYER_CLASS, 0);
        for _, line in ipairs({ "Balance:|r Remove Corruption", "Restoration:|r Nature's Cure" }) do
            check(text:find(line, 1, true), "missing " .. line .. ": " .. text);
        end
    end);

    -- A cell whose spec number or class names no specialization here still says something under
    -- the label, and asks the client nothing about a class it has no id for.
    test("a cell with no specialization to name draws the none line", function()
        Bind({}, {});
        for _, cell in ipairs({ { "MAGE", 4 }, { "NOSUCHCLASS", 1 } }) do
            local ok, text = pcall(CellTooltip, { type = Constants.DISPEL }, OTHER, cell[1], cell[2]);
            check(ok, cell[1] .. " raised: " .. tostring(text));
            check(text:find(LLL["LINE_TOOLTIP_SPEC_SPELL_NONE"], 1, true), cell[1] .. ": " .. text);
        end
    end);

    --- A talent condition on two of the mage's specializations, Arcane (62) and Fire (63).
    local function MageTalents()
        shim.world.spells[5001] = { name = "Arcane Talent" };
        shim.world.spells[5002] = { name = "Fire Talent" };
        return { type = Constants.SPELL, value = 1, conditions = { talents = {
            [62] = { taken = { 5001 } }, [63] = { notTaken = { 5002 } },
        } } };
    end

    --- One specialization's talent line as the tooltip writes it under that specialization's name.
    local function TalentLine(spec, key, name)
        return "|cnWHITE_FONT_COLOR:" .. spec .. ":|r " .. format(LLL[key], name);
    end

    -- A druid used to draw only the line saying talents are set elsewhere.
    test("a specialization cell names that specialization's talents", function()
        Bind({}, {});
        local text = CellTooltip(MageTalents(), OTHER, "MAGE", 2);
        check(text:find(TalentLine("Fire", "CONDITION_TALENT_VALUE_NOT_TAKEN", "Fire Talent"), 1, true),
            "Fire's talent: " .. text);
        check(not text:find("Arcane:|r", 1, true), "another specialization's talent: " .. text);
    end);

    test("a class-wide cell names every specialization's talents", function()
        Bind({}, {});
        local text = CellTooltip(MageTalents(), OTHER, "MAGE", 0);
        check(text:find(TalentLine("Arcane", "CONDITION_TALENT_VALUE_TAKEN", "Arcane Talent"), 1, true),
            "Arcane's: " .. text);
        check(text:find(TalentLine("Fire", "CONDITION_TALENT_VALUE_NOT_TAKEN", "Fire Talent"), 1, true),
            "Fire's: " .. text);
    end);

    return T;
end
