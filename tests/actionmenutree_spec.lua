-- The whole action menu, built the way the game builds it, and read row by row
-- (`editing-many-actions-at-once.md`).
--
-- **What is swept is two rules every row has to keep, not one case per group.** Written out per
-- group, the next group added is a group nobody wrote a case for.
--
-- 1. Asked about one action, **each run of radios has exactly one lit.** A radio reading that also
--    answers true for the state its neighbour owns draws two ticks.
-- 2. Over a selection, **the number after a label is how many actions hold that row**, asked one
--    action at a time with the row's own reading, and there is no number where they all agree.
--
-- What the game still owns is the client's menu calling these readings and drawing what they
-- return; everything they return is decided here.

return function(DebindPrivate, _, harness)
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

    local Constants = DebindPrivate.Constants;
    local DebindUI = DebindPrivate.DebindUI;
    local LLL = DebindPrivate.L;
    local CLASS = Constants.PLAYER_CLASS;
    local GUID = "Player-1-TESTGUID";

    local function ResetProfile(actions)
        _G.DebindVars = {
            dbver = Constants.DB_VERSION,
            layers = {
                account = { GENERAL = { [0] = harness.Numbered(actions) } },
                [GUID] = { [CLASS] = {} },
            },
            characters = { [GUID] = {} },
            migrated = {},
        };
        DebindPrivate.InitDB();
        return actions;
    end

    local function Spell(value, fields)
        local action = { type = Constants.SPELL, value = value, key = "F" };
        for k, v in pairs(fields or {}) do
            if (Constants.IsConditionField(k)) then
                action.conditions = action.conditions or {};
                action.conditions[k] = v;
            else
                action[k] = v;
            end
        end
        return action;
    end

    --- A description that keeps what it was told to draw.
    local function Element(kind, text, isSelected, setSelected, data)
        local element = {
            kind = kind, text = text, isSelected = isSelected, setSelected = setSelected, data = data,
            children = {}, initializers = {},
        };
        local function Add(child)
            element.children[#element.children + 1] = child;
            return child;
        end
        function element:AddInitializer(fn) self.initializers[#self.initializers + 1] = fn; end
        function element:SetEnabled(enabled) self.enabled = enabled; end
        function element:SetTooltip(fn) self.tooltipFn = fn; end
        function element:SetTag() end
        function element:HasElements() return #self.children > 0; end
        function element:AddQueuedDescription(child) table.insert(self.children, 1, child); end
        function element:CreateTitle(label) return Add(Element("title", label)); end
        function element:CreateButton(label, fn, args) return Add(Element("button", label, nil, fn, args)); end
        function element:CreateRadio(label, sel, set, args) return Add(Element("radio", label, sel, set, args)); end
        function element:CreateCheckbox(label, sel, set, args) return Add(Element("checkbox", label, sel, set, args)); end
        function element:CreateDivider() return Add(Element("divider")); end
        return element;
    end

    --- The label a row draws once every initializer on it has run, with the new-feature dot taken off.
    local function Drawn(element)
        local text = element.text;
        local frame = {
            fontString = {
                GetText = function() return text; end,
                SetTextToFit = function(_, value) text = value; end,
                SetTextColor = function() end,
            },
        };
        for _, fn in ipairs(element.initializers or {}) do
            fn(frame, element);
        end
        return (text:gsub(" ?|A:[^|]*|a", ""));
    end

    --- The lines a row's tooltip draws, once every initializer on it has run. The issue sentence is
    --- written there and nowhere else, so a row's label says only that something is wrong.
    local function TooltipLines(element)
        Drawn(element);
        if (element.tooltipFn == nil) then
            return {};
        end
        local tooltip = require("wow_shim").newTooltip();
        element.tooltipFn(tooltip, element);
        return tooltip.lines;
    end

    --- The menu over `actions`, and the ctx its rows read.
    local function Build(actions)
        local root = Element("root");
        local ctx = { actions = actions };
        DebindUI.SetupActionDropdownMenu(nil, root, ctx);
        return root, ctx;
    end

    --- Asks `fn` with the menu narrowed to one action, the same narrowing the counts use.
    local function AskedAbout(ctx, action, fn)
        local actions = ctx.actions;
        ctx.actions = { action };
        local ok, result = pcall(fn);
        ctx.actions = actions;
        if (not ok) then
            error(result, 0);
        end
        return result;
    end

    local function EachChoice(root, visit)
        local function Walk(element, path)
            for _, child in ipairs(element.children or {}) do
                local here = path .. " > " .. tostring(child.text);
                if (child.kind == "radio" or child.kind == "checkbox") then
                    visit(child, here);
                end
                Walk(child, here);
            end
        end
        Walk(root, "");
    end

    --- Every run of two or more radios standing next to each other under one row.
    local function RadioRuns(root)
        local runs = {};
        local function Walk(element, path)
            local run;
            local function Close()
                if (run and #run >= 2) then
                    runs[#runs + 1] = { path = path, radios = run };
                end
                run = nil;
            end
            for _, child in ipairs(element.children or {}) do
                if (child.kind == "radio") then
                    run = run or {};
                    run[#run + 1] = child;
                else
                    Close();
                end
                Walk(child, path .. " > " .. tostring(child.text));
            end
            Close();
        end
        Walk(root, "");
        return runs;
    end

    local function CheckOneLitPerRun(root, ctx)
        for _, run in ipairs(RadioRuns(root)) do
            for index, action in ipairs(ctx.actions) do
                local lit = {};
                for _, radio in ipairs(run.radios) do
                    if (AskedAbout(ctx, action, function() return radio.isSelected(radio.data); end)) then
                        lit[#lit + 1] = radio.text;
                    end
                end
                check(#lit == 1, format("%s, action %d: %d lit (%s)", run.path, index, #lit,
                    table.concat(lit, ", ")));
            end
        end
    end

    local function CheckCounts(root, ctx)
        local total = #ctx.actions;
        EachChoice(root, function(choice, path)
            local held = 0;
            for _, action in ipairs(ctx.actions) do
                if (AskedAbout(ctx, action, function() return choice.isSelected(choice.data); end)) then
                    held = held + 1;
                end
            end
            local expected = choice.text;
            if (held > 0 and held < total) then
                expected = choice.text .. " " .. format(LLL["MENU_MIXED_COUNT"], held);
            end
            check(Drawn(choice) == expected, format("%s: drew %q, %d of %d hold it", path, Drawn(choice), held, total));
        end);
    end

    local function Fixtures()
        local catalog = DebindPrivate.ClassSpecCatalog();
        -- One class narrowed to its first specialization, which is what draws a class row with
        -- some boxes on and some off.
        local firstClass = catalog[1].id;
        local firstSpec = Constants.SpecIndexFlag(catalog[1].specs[1].index);
        return ResetProfile({
            Spell(1),
            Spell(2, { units = { unitframe = { exists = true, reaction = Constants.REACTION_HELP } } }),
            Spell(3, { units = { unitframe = { exists = false } } }),
            Spell(4, { units = { target = { exists = true, dead = true } } }),
            Spell(5, { combat = true, stealth = false }),
            Spell(6, { specs = { [firstClass] = firstSpec } }),
            Spell(7, { forms = 1 + 4, disabled = true, unit = "focus" }),
            Spell(8, { units = { player = { exists = true, dead = false } } }),
            -- The rows only the spec-resolved types and a resurrection carry, so a selection mixes
            -- actions they apply to with ones they do not.
            { type = Constants.DISPEL, key = "F" },
            { type = Constants.DISPEL, key = "F", skipWhenUnusable = true },
            { type = Constants.RESURRECT, key = "F", noTargetMassRez = false },
        });
    end

    -- The destination lists of move and copy read the window's tabs as the menu is built. No tab is
    -- what the window has before it is drawn, and neither rule below is about destinations.
    local layerPanel = rawget(_G, "DebindLayerPanel");
    _G.DebindLayerPanel = { Tabs = {}, SideTabs = {} };

    test("one action at a time: every run of radios has exactly one lit", function()
        local actions = Fixtures();
        for _, action in ipairs(actions) do
            local root, ctx = Build({ action });
            CheckOneLitPerRun(root, ctx);
        end
    end);

    test("a selection: every run of radios has exactly one lit for each action in it", function()
        local actions = Fixtures();
        local root, ctx = Build(actions);
        CheckOneLitPerRun(root, ctx);
    end);

    test("a selection: every choice's number is how many actions hold it, and absent where they agree", function()
        local actions = Fixtures();
        for _, picked in ipairs({
            actions,
            { actions[1], actions[3] },
            { actions[2], actions[3] },
            { actions[4], actions[8] },
            { actions[5], actions[5] },
        }) do
            local root, ctx = Build(picked);
            CheckCounts(root, ctx);
        end
    end);

    --- The top-level row with this label, or nil.
    local function TopRow(root, label)
        for _, child in ipairs(root.children) do
            if (child.text == label) then
                return child;
            end
        end
    end

    local function BuildIn(actions, fields)
        local root = Element("root");
        local ctx = { actions = actions };
        for k, v in pairs(fields or {}) do
            ctx[k] = v;
        end
        DebindUI.SetupActionDropdownMenu(nil, root, ctx);
        return root;
    end

    --- The first choice drawn with `text`, anywhere in the menu.
    local function FindChoice(root, text)
        local found;
        EachChoice(root, function(choice)
            if (found == nil and choice.text == text) then
                found = choice;
            end
        end);
        return found;
    end

    --- The first row anywhere under `root` with this label, of whatever kind.
    local function FindRow(root, text)
        for _, child in ipairs(root.children or {}) do
            if (child.text == text) then
                return child;
            end
            local found = FindRow(child, text);
            if (found) then
                return found;
            end
        end
    end

    local function TooltipText(element)
        local said = "";
        for _, line in ipairs(TooltipLines(element)) do
            said = said .. line.text;
        end
        return said;
    end

    -- **The Resolved Unit box is that row's, though it is stored in `casting`**
    -- (`falling-back-when-the-resolved-unit-fails.md` 3-6, §4). It writes `true` and clears to
    -- nothing, is open where it does nothing, and two actions apart only on it are counted under
    -- Resolved Unit and not under Cast Options.
    test("the Resolved Unit box writes its value and is counted under Resolved Unit alone", function()
        local function Row()
            return { units = { ["@"] = { exists = true, reaction = Constants.REACTION_HELP } } };
        end
        local plain = Spell(1, Row());
        local ticked = Spell(2, Row());
        local picked = Spell(3, { units = Row().units, unit = "target" });
        ResetProfile({ plain, ticked, picked });

        local box = FindChoice(Build({ ticked }), LLL["RESOLVED_TARGET_FALLBACK"]);
        check(box, "no box in the menu");
        box.setSelected(box.data);
        check(ticked.casting and ticked.casting.fallbackToSelf == true,
            "ticking stored " .. tostring(ticked.casting and ticked.casting.fallbackToSelf));

        --- `SetEnabled` takes a function as well as a value, the way the axis rows pass it.
        local function Enabled(element)
            local value = element and element.enabled;
            if (type(value) == "function") then
                value = value();
            end
            return value ~= false;
        end
        local pickedBox = FindChoice(Build({ picked }), LLL["RESOLVED_TARGET_FALLBACK"]);
        check(Enabled(pickedBox), "the box is locked on an action with a unit picked");

        -- **Locked while the row is Off** (2026-10-12, owner): with no condition here there is nothing
        -- for a unit to fail, so the box has nothing to stand behind.
        local off = Spell(4, {});
        ResetProfile({ plain, ticked, picked, off });
        local offBox = FindChoice(Build({ off }), LLL["RESOLVED_TARGET_FALLBACK"]);
        check(offBox and not Enabled(offBox), "the box is live on an action whose Resolved Unit row is Off");
        local mixedBox = FindChoice(Build({ plain, off }), LLL["RESOLVED_TARGET_FALLBACK"]);
        check(mixedBox and not Enabled(mixedBox), "the box is live over an action whose Resolved Unit row is Off");
        check(Enabled(FindChoice(Build({ plain }), LLL["RESOLVED_TARGET_FALLBACK"])),
            "the box is locked on an action with a Resolved Unit condition");

        local root = Build({ plain, ticked });
        local casting = FindRow(root, LLL["CASTING"]);
        check(casting and Drawn(casting) == LLL["CASTING"],
            "Cast Options counted the box: " .. tostring(casting and Drawn(casting)));
        local resolved = FindRow(root, LLL["RESOLVED_TARGET"]);
        check(resolved and Drawn(resolved) ~= LLL["RESOLVED_TARGET"],
            "Resolved Unit did not count the box: " .. tostring(resolved and Drawn(resolved)));

        box = FindChoice(Build({ ticked }), LLL["RESOLVED_TARGET_FALLBACK"]);
        box.setSelected(box.data);
        check(ticked.casting == nil, "unticking left " .. tostring(ticked.casting and ticked.casting.fallbackToSelf));
    end);

    --- `SetEnabled` takes a function as well as a value, the way the axis rows pass it.
    local function IsEnabled(element)
        local value = element and element.enabled;
        if (type(value) == "function") then
            value = value();
        end
        return value ~= false;
    end

    -- **The Resolved Unit row stands under Units on every action**, an action with no target, one on
    -- Always Ask and a macro alike (2026-09-15, owner): `none` is aimed like no target and only the
    -- cast asks, and a macro's self and focus twins aim at a unit. **The Target menu is a list of
    -- targets and nothing else**: a child there with rows of its own is the old condition row back.
    test("the Resolved Unit row stands under Units and its [When it exists] stores \"@\"", function()
        local noTarget = Spell(1);
        local alwaysAsk = Spell(2, { unit = "none" });
        local macro = { type = Constants.MACROTEXT, value = "/say x", key = "F" };
        ResetProfile({ noTarget, alwaysAsk, macro });

        for label, action in pairs({ ["no target"] = noTarget, ["Always Ask"] = alwaysAsk, macro = macro }) do
            local root = Build({ action });
            local units = TopRow(root, LLL["CONDITION_UNITS"]);
            check(units, label .. ": no Units row");
            local row = TopRow(units, LLL["RESOLVED_TARGET"]);
            check(row and IsEnabled(row), label .. ": the Resolved Unit row is " .. (row and "locked" or "missing"));
            local exists = FindChoice(row, LLL["CONDITION_UNIT_EXISTS"]);
            check(exists, label .. ": no [When it exists] under Resolved Unit");
            exists.setSelected(exists.data);
            local stored = action.conditions and action.conditions.units and action.conditions.units["@"];
            check(type(stored) == "table" and stored.exists == true, label .. ": it stored " .. tostring(stored));
        end

        local target = TopRow(Build({ noTarget }), LLL["TARGET_UNIT"]);
        check(target, "no Target row");
        for _, child in ipairs(target.children) do
            check(#(child.children or {}) == 0, "Target opens a submenu at " .. tostring(child.text));
        end
    end);

    -- **[Unbind] goes dark where nothing picked holds a key.** Lit there, it offers to take off a key
    -- none of them has, and pressing it does nothing.
    test("[Unbind] is lit where something picked holds a key and dark where nothing does", function()
        local keyed, other, keyless = Spell(1), Spell(2), Spell(3);
        keyless.key = nil;
        ResetProfile({ keyed, other, keyless });

        local lit = FindRow(Build({ keyed, keyless }), LLL["UNBIND"]);
        check(lit and IsEnabled(lit), "a selection holding a key and [Unbind] is " .. (lit and "dark" or "missing"));
        local dark = FindRow(Build({ keyless }), LLL["UNBIND"]);
        check(dark and not IsEnabled(dark), "nothing picked has a key and [Unbind] is " .. (dark and "lit" or "missing"));
    end);

    -- **[Cast as usual] on a cast key's row writes `usual`**, and the twin it makes aims where the
    -- action goes (`eval_spec`). What is asked here is that each of the two rows reaches its own field.
    test("[Cast as usual] under each cast key writes usual to that key's field", function()
        for _, case in ipairs({ { label = AUTO_SELF_CAST_KEY_TEXT, field = "selfCastKey" },
                { label = FOCUS_CAST_KEY_TEXT, field = "focusCastKey" } }) do
            local action = Spell(1);
            ResetProfile({ action });
            local casting = TopRow(Build({ action }), LLL["CASTING"]);
            check(casting, "no Cast Options row");
            local keyRow = TopRow(casting, case.label);
            check(keyRow, "no " .. case.label .. " row under Cast Options");
            local usual = FindChoice(keyRow, LLL["CASTING_AS_USUAL"]);
            check(usual, "no [Cast as usual] under " .. case.label);
            usual.setSelected(usual.data);
            check(action.casting and action.casting[case.field] == "usual",
                case.field .. " stored " .. tostring(action.casting and action.casting[case.field]));
        end
    end);

    -- **A row a mixed pick shows is written to the actions it applies to alone** (2026-09-23,
    -- owner). The spell beside them has nothing either value could mean.
    test("the spec-resolved rows write only to the actions they apply to", function()
        local spell, dispel, rez = Spell(1), { type = Constants.DISPEL, key = "F" },
            { type = Constants.RESURRECT, key = "F" };
        ResetProfile({ spell, dispel, rez });

        local root = Build({ spell, dispel });
        local on = FindChoice(root, LLL["CONDITION_SPELL_TO_CAST_YES"]);
        check(on, "no Spell to Cast row over a spell and a dispel");
        on.setSelected(on.data);
        check(dispel.skipWhenUnusable == true, "the dispel was not set");
        check(spell.skipWhenUnusable == nil, "the spell was set");

        -- The battle switch, which both clients offer (the mass one is camelot's to lack).
        root = Build({ spell, rez });
        local battle = FindChoice(root, LLL["REZ_BATTLE_OUT_OF_COMBAT"]);
        check(battle, "no resurrection switch over a spell and a resurrection");
        battle.setSelected(battle.data);
        check(rez.battleRezOutOfCombat == true, "the resurrection was not turned on: "
            .. tostring(rez.battleRezOutOfCombat));
        check(spell.battleRezOutOfCombat == nil, "the spell was written to");
        battle.setSelected(battle.data);
        check(rez.battleRezOutOfCombat == nil, "it did not turn back off: "
            .. tostring(rez.battleRezOutOfCombat));
    end);

    test("the order rows stand only where the menu opened over the order list", function()
        local actions = ResetProfile({ Spell(1), Spell(2) });
        local root = BuildIn({ actions[1] });
        check(TopRow(root, LLL["ORDER_MOVE_UP"]) == nil, "Run Sooner stood on a menu from the layer list");
        check(TopRow(root, LLL["ORDER_MOVE_DOWN"]) == nil, "Run Later stood on a menu from the layer list");

        root = BuildIn({ actions[1] }, { inOrderList = true });
        local up, down = TopRow(root, LLL["ORDER_MOVE_UP"]), TopRow(root, LLL["ORDER_MOVE_DOWN"]);
        check(up ~= nil and down ~= nil, "the order list's menu has no order rows");
        check(up.enabled == false, "the first action can run sooner");
        check(down.enabled ~= false, "the first of two cannot run later");
    end);

    test("the order rows are locked over more than one action", function()
        local actions = ResetProfile({ Spell(1), Spell(2) });
        local root = BuildIn(actions, { inOrderList = true });
        local up, down = TopRow(root, LLL["ORDER_MOVE_UP"]), TopRow(root, LLL["ORDER_MOVE_DOWN"]);
        check(up ~= nil and down ~= nil, "no order rows over two actions");
        check(up.enabled == false and down.enabled == false, "an order row is live over two actions");
    end);

    test("the key row over one arrival says that giving the key accepts it", function()
        local actions = ResetProfile({ Spell(1, { arrivalID = 1 }), Spell(2) });
        local root = BuildIn({ actions[1] }, { inOrderList = true });
        check(TopRow(root, LLL["ACTION_SET_KEY_ACCEPT"]) ~= nil, "an arrival's key row reads as a plain one");
        check(TopRow(root, LLL["ACTION_SET_KEY"]) == nil, "an arrival got the plain key row as well");

        root = BuildIn({ actions[2] }, { inOrderList = true });
        check(TopRow(root, LLL["ACTION_SET_KEY"]) ~= nil, "an action of the reader's own lost the plain key row");
    end);

    -- **Hover Cast's values say the same thing on every type** (2026-10-11, owner), `GIVEBACK` and
    -- `COMMAND` included, alone or picked with an action that is aimed.
    test("Hover Cast's values carry the ordinary sentences on a Give Key Back and a WoW Binding", function()
        for _, actionType in ipairs({ Constants.GIVEBACK, Constants.COMMAND, "mixed" }) do
            local action = { type = actionType, value = "TOGGLEGAMEMENU", key = "F" };
            local picked = { action };
            if (actionType == "mixed") then
                action.type = Constants.GIVEBACK;
                picked[2] = Spell(1);
            end
            ResetProfile(picked);
            local hover = FindRow(Build(picked), LLL["POINTED_UNIT_CAST"]);
            check(hover ~= nil, actionType .. ": no Hover Cast row");
            for _, pair in ipairs({
                { LLL["CASTING_POINTED_CAST"], LLL["CASTING_POINTED_CAST_DESC"] },
                { LLL["CASTING_AS_USUAL"], LLL["CASTING_HOVER_USUAL_DESC"] },
            }) do
                local choice = FindChoice(hover, pair[1]);
                check(choice ~= nil, actionType .. ": no " .. pair[1]);
                local said = TooltipText(choice);
                check(said:find(pair[2], 1, true) ~= nil, actionType .. ", " .. pair[1] .. " said: " .. said);
            end
        end
    end);

    -- **"Use the game's setting" says what the game has now** (2026-10-11, owner): two of the four
    -- features are in no settings panel. Every row, since each asks the CVar its row is named after.
    -- The headless locale answers with key names, so the sentence is given a slot for the length of
    -- the test.
    test("Use the game's setting names the game's current value", function()
        local cvars = require("wow_shim").world.cvars;
        local action = Spell(1);
        ResetProfile({ action });
        local root = Build({ action });
        local rows = DebindPrivate.CAST_AUTOMATIC_ROWS;
        local savedText = rawget(LLL, "AUTOMATIC_GAME_SETTING_DESC");
        local savedCVars = {};
        for _, row in ipairs(rows) do
            savedCVars[row] = cvars[row];
        end
        rawset(LLL, "AUTOMATIC_GAME_SETTING_DESC", "%s");
        local ok, err = pcall(function()
            for _, row in ipairs(rows) do
                local rowElement = FindRow(root, DebindPrivate.CastAutomaticLabel(row));
                check(rowElement ~= nil, "no row for " .. row);
                local choice = FindChoice(rowElement, LLL["AUTOMATIC_GAME_SETTING"]);
                check(choice ~= nil, row .. ": no " .. LLL["AUTOMATIC_GAME_SETTING"]);
                -- Asked twice on the one menu: the value is read as the tooltip is drawn.
                for _, value in ipairs({ true, false }) do
                    cvars[row] = value;
                    local said = TooltipText(choice);
                    local wanted = LLL[value and "AUTOMATIC_ON" or "AUTOMATIC_OFF"];
                    check(said:find(wanted, 1, true) ~= nil,
                        row .. " " .. tostring(value) .. ": the value said " .. said);
                end
            end
        end);
        rawset(LLL, "AUTOMATIC_GAME_SETTING_DESC", savedText);
        for _, row in ipairs(rows) do
            cvars[row] = savedCVars[row];
        end
        if (not ok) then
            error(err, 0);
        end
    end);

    -- **The row itself names the game's value too, apart from the sentence** (2026-10-12, owner):
    -- the sentence says the setting comes straight back, and the value line under it is what the
    -- reader can check that against. A blank line and the ordinary colour set it off from the
    -- instruction, which says the same in every state.
    test("each automatics row ends on the game's current value, under a blank line", function()
        local cvars = require("wow_shim").world.cvars;
        local action = Spell(1);
        ResetProfile({ action });
        local root = Build({ action });
        local rows = DebindPrivate.CAST_AUTOMATIC_ROWS;
        local savedText = rawget(LLL, "AUTOMATIC_GAME_VALUE");
        local savedCVars = {};
        for _, row in ipairs(rows) do
            savedCVars[row] = cvars[row];
        end
        rawset(LLL, "AUTOMATIC_GAME_VALUE", "%s");
        local ok, err = pcall(function()
            for _, row in ipairs(rows) do
                local rowElement = FindRow(root, DebindPrivate.CastAutomaticLabel(row));
                check(rowElement ~= nil, "no row for " .. row);
                for _, value in ipairs({ true, false }) do
                    cvars[row] = value;
                    local lines = TooltipLines(rowElement);
                    local n = #lines;
                    check(n >= 3, row .. ": " .. n .. " lines");
                    check(lines[n - 2].kind == "instruction",
                        row .. ": the sentence is a " .. tostring(lines[n - 2].kind) .. " line");
                    check(lines[n - 1].kind == "blank", row .. ": no blank line above the value");
                    local wanted = LLL[value and "AUTOMATIC_ON" or "AUTOMATIC_OFF"];
                    check(lines[n].kind == "normal" and lines[n].text == wanted,
                        row .. " " .. tostring(value) .. ": the last line is "
                        .. tostring(lines[n].kind) .. " " .. tostring(lines[n].text));
                end
            end
        end);
        rawset(LLL, "AUTOMATIC_GAME_VALUE", savedText);
        for _, row in ipairs(rows) do
            cvars[row] = savedCVars[row];
        end
        if (not ok) then
            error(err, 0);
        end
    end);

    -- **The shared-layer warning stands in every state** (2026-10-11, owner): a line shown only on a
    -- shared layer never reaches whoever read the row on their own one first. So it is asked on a
    -- layer only this character has.
    test("the Importance row warns about shared layers on a character's own layer, and links the order page", function()
        local actions = ResetProfile({ Spell(1) });
        local layerID = DebindPrivate.GetLayerID(0, true);
        local layer = DebindPrivate.GetProfileLayer(layerID);
        check(layer ~= nil and layer.isCharacterSpecific, "no character layer to ask on");

        local row = TopRow(BuildIn(actions, { layer = layerID }), LLL["IMPORTANCE"]);
        check(row ~= nil, "no Importance row");
        local said = "";
        for _, line in ipairs(TooltipLines(row)) do
            if (line.kind == "instruction") then
                said = said .. line.text;
            end
        end
        check(said:find(LLL["IMPORTANCE_SHARED_WARNING"], 1, true) ~= nil, "the row said: " .. said);

        local help;
        for _, child in ipairs(row.children) do
            if (child.text == DebindPrivate.MenuKit.HelpLinkText(LLL["HELP_ORDERING_TITLE"])) then
                help = child;
            end
        end
        check(help ~= nil, "no link to the order page under the Importance radios");
    end);

    --- The issue a node reports is a **code**, and the family turns it into a sentence
    --- (`resolveIssue` in ActionMenuModel.lua). A node that handed over the finished sentence
    --- instead had it run through the resolver a second time, and the reader got the locale key
    --- with the sentence stuck to the end of it.
    local function SwitchRowSentence(action)
        local root = Build({ action });
        local row = TopRow(root, LLL["TYPE_SETSWITCH"]);
        check(row ~= nil, "the menu over an on/off action has no Switch row");
        for _, line in ipairs(TooltipLines(row)) do
            if (line.kind == "colored") then
                return line.text;
            end
        end
    end

    test("the Switch row says what it picks rather than what a Switch is", function()
        local actions = ResetProfile({ { type = Constants.SETSWITCH_ON, key = "F" } });
        local row = TopRow(Build(actions), LLL["TYPE_SETSWITCH"]);
        check(row ~= nil, "no Switch row");
        local said = TooltipText(row);
        check(said:find(LLL["TYPE_SETSWITCH_ROW_DESC"], 1, true) ~= nil, "the row said: " .. said);
        check(said:find(LLL["TYPE_SETSWITCH_DESC"], 1, true) == nil, "the row said the picker's sentence: " .. said);
    end);

    test("the Switch row says which of the two ways it is wrong, in words", function()
        local actions = ResetProfile({
            { type = Constants.SETSWITCH_ON, key = "F" },
            { type = Constants.SETSWITCH_TOGGLE, value = "$nosuchswitch", key = "F" },
        });

        check(SwitchRowSentence(actions[1]) == LLL["BINDING_ERROR_SWITCH_NONE_SELECTED"],
            format("no switch picked drew %q", tostring(SwitchRowSentence(actions[1]))));

        check(SwitchRowSentence(actions[2])
                == format(LLL["BINDING_ERROR_UNDEFINED_SWITCH"], "$nosuchswitch"),
            format("a switch that is gone drew %q", tostring(SwitchRowSentence(actions[2]))));
    end);

    -- **A class of one specialization is its class box and nothing under it.** Camelot gives every
    -- class exactly one, named after the class, so a submenu there was "Mage" under "Mage" with both
    -- boxes writing the same bit.
    test("a class row opens its specializations only when it has more than one", function()
        local actions = ResetProfile({ Spell(1) });
        local root = Build(actions);
        for _, class in ipairs(DebindPrivate.ClassSpecCatalog()) do
            local row = FindChoice(root, Constants.CLASS_NAMES[class.classFile]);
            check(row ~= nil, "no row for " .. class.classFile);
            local expected = #class.specs > 1 and #class.specs or 0;
            check(#row.children == expected, format("%s has %d specializations and %d rows under it",
                class.classFile, #class.specs, #row.children));
        end
    end);

    test("an arrival gets no order rows", function()
        local actions = ResetProfile({ Spell(1, { arrivalID = 1 }), Spell(2, { arrivalID = 1 }) });
        local root = BuildIn({ actions[1] }, { inOrderList = true });
        check(TopRow(root, LLL["ORDER_MOVE_UP"]) == nil and TopRow(root, LLL["ORDER_MOVE_DOWN"]) == nil,
            "order rows stood on an arrival");
    end);

    _G.DebindLayerPanel = layerPanel;

    -- **A Broken Action's menu still builds, and [Replace] is on it**: that is how the row comes
    -- back with its key, place and conditions (`sanitizing-actions-with-one-function.md` §6-6 item 2).
    test("a broken action's menu builds and offers Replace", function()
        local broken = { type = Constants.INVALID, formerly = { type = Constants.MACRO, value = 4 }, key = "F" };
        ResetProfile({ broken });
        local root = Build({ broken });
        local replace;
        for _, child in ipairs(root.children) do
            if (child.kind == "button" and child.text == LLL["REPLACE_ACTION"]) then
                replace = child;
            end
        end
        check(replace ~= nil and replace.enabled ~= false, "no Replace on the menu");
    end);

    -- **The mass switch is offered only where some class has a mass resurrection** (2026-10-11,
    -- owner), read off the loaded spell data, so the data is swapped for both answers.
    test("a resurrection switch stands only where the data has its spell", function()
        local rez = { type = Constants.RESURRECT, key = "F" };
        ResetProfile({ rez });
        local data = DebindPrivate.SpecSpellData;
        local ok, err = pcall(function()
            DebindPrivate.SpecSpellData = { [1] = { rezSingle = 1, rezBattle = 2 } };
            check(FindChoice(Build({ rez }), LLL["REZ_NO_TARGET_MASS"]) == nil,
                "the mass switch stood with no mass resurrection anywhere");
            check(FindChoice(Build({ rez }), LLL["REZ_BATTLE_OUT_OF_COMBAT"]) ~= nil,
                "the battle switch went with it");

            DebindPrivate.SpecSpellData = { [1] = { rezSingle = 1 }, [2] = { rezMass = 3 } };
            check(FindChoice(Build({ rez }), LLL["REZ_BATTLE_OUT_OF_COMBAT"]) == nil,
                "the battle switch stood with no battle resurrection anywhere");
            -- The switch that is on by default: off stores false, on again clears it.
            local mass = FindChoice(Build({ rez }), LLL["REZ_NO_TARGET_MASS"]);
            check(mass ~= nil, "no mass switch though one specialization has a mass resurrection");
            mass.setSelected(mass.data);
            check(rez.noTargetMassRez == false, "it was not turned off: " .. tostring(rez.noTargetMassRez));
            mass.setSelected(mass.data);
            check(rez.noTargetMassRez == nil, "it did not turn back on: " .. tostring(rez.noTargetMassRez));
        end);
        DebindPrivate.SpecSpellData = data;
        if (not ok) then
            error(err, 0);
        end
    end);

    -- **What a row writes goes through the one entry point** (`ActionsChanged`,
    -- `sanitizing-actions-with-one-function.md` §2-2), which sanitizes the actions it is handed.
    test("an action a row writes is sanitized", function()
        local rez = harness.HandMade({ type = Constants.RESURRECT, key = "F", junk = 1 });
        ResetProfile({ rez });
        rez.junk = 1;
        local battle = FindChoice(Build({ rez }), LLL["REZ_BATTLE_OUT_OF_COMBAT"]);
        check(battle, "no resurrection switch");
        battle.setSelected(battle.data);
        check(rez.battleRezOutOfCombat == true, "the row did not write");
        check(rez.junk == nil, "a field nothing saves survived the write");
    end);

    return T;
end
