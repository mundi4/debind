-- What the action menu offers (`DebindUI/Frames/Menus/ActionMenuTree.lua`): the nodes it builds over a
-- selection, which groups stand for which selection, and what pressing or applying a node does to the
-- copies and, through the core's writes, to the stored actions. The nodes are a table, so what is
-- asked here is the table itself. No WoW client needed.
--
-- **Every press runs against the real core**, not a stand-in: a node that wrote a copy in a shape the
-- core refuses, or left a copy changed that it never passed on, shows up as the core raising or as a
-- stored action that did not move.

return function(DebindPrivate, _, ctx)
    local Constants = DebindPrivate.Constants;
    local L = DebindPrivate.L;
    local DebindUI = ctx.LoadDebindUI(DebindPrivate);
    local ActionMenuTree = DebindUI.ActionMenuTree;
    local Build = ActionMenuTree.Build;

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

    local ME = "Player-1-MENUTREE";
    _G.UnitGUID = function() return ME; end

    local function Spell(value, key, seq, extra)
        local action = { type = Constants.SPELL, value = value, key = key, seq = seq };
        for field, v in pairs(extra or {}) do
            action[field] = v;
        end
        return action;
    end

    --- A fresh profile with `first` in layer 1 and `second` in layer 2. Answers the two stored arrays.
    local function Load(first, second)
        _G.DebindVars = {
            dbver = Constants.DB_VERSION,
            options = {},
            layers = { account = { GENERAL = { [0] = first or {} } } },
            characters = { [ME] = { switches = {} } },
            migrated = {},
            switches = { account = { GENERAL = { [0] = {} } } },
        };
        DebindPrivate.InitDB();
        local other = DebindPrivate.GetProfileLayer(2);
        for i = 1, #(second or {}) do
            other:Insert(second[i]);
        end
        DebindPrivate.ProfileWritten(DebindPrivate.ActionsWritten(second or {}));
        return DebindPrivate.GetProfileLayer(1).actions, DebindPrivate.GetProfileLayer(2).actions;
    end

    local function CopyOf(stored)
        return DebindPrivate.CopyOfAction(stored);
    end

    --- The copies of `stored`, in the order given.
    local function CopiesOf(stored)
        local copies = {};
        for i = 1, #stored do
            copies[i] = CopyOf(stored[i]);
        end
        return copies;
    end

    local ROW = { kind = "row", list = "layerList", destinations = {} };
    local KEYS = { kind = "row", list = "keyList", destinations = {}, pick = function() end };

    --- What a menu draws, one string a row: kind and label.
    local function Shape(nodes)
        local out = {};
        for i = 1, #nodes do
            out[i] = nodes[i].kind .. ":" .. tostring(nodes[i].label);
        end
        return out;
    end

    local function Node(nodes, label)
        for i = 1, #nodes do
            if (nodes[i].label == label) then
                return nodes[i];
            end
        end
        error("no node labelled " .. tostring(label) .. " in " .. table.concat(Shape(nodes), ", "), 2);
    end

    local function Has(nodes, label)
        for i = 1, #nodes do
            if (nodes[i].label == label) then
                return true;
            end
        end
        return false;
    end

    --- Counts the calls to a core function while it still runs.
    local function Count(name)
        local real, counter = DebindPrivate[name], { calls = 0 };
        DebindPrivate[name] = function(...)
            counter.calls = counter.calls + 1;
            return real(...);
        end;
        counter.restore = function() DebindPrivate[name] = real; end;
        return counter;
    end

    ---------------------------------------------------------------------------
    -- The shape of the menu
    ---------------------------------------------------------------------------

    test("a menu over one action is its name, then what the key can do, then the other options", function()
        local first = Load({ Spell(585, "F1", 1) });
        local copy = CopyOf(first[1]);
        local name = (DebindPrivate.NameAndIconForAction(first[1]));
        local nodes = Build({ copy }, ROW);
        local want = {
            "title:" .. tostring(name), "button:" .. L["ACTION_SET_KEY"], "button:" .. L["UNBIND"], "submenu:" .. L["TARGET_UNIT"], "submenu:" .. L["CASTING"],
            "divider:nil", "title:" .. L["CONDITIONS"],
            "submenu:" .. L["CONDITION_UNITS"], "submenu:" .. L["CONDITION_GROUP"], "submenu:" .. L["CONDITION_LIFE"], "submenu:" .. L["CONDITION_SPEC"], "submenu:" .. L["CONDITION_TALENT"], "submenu:" .. L["CONDITION_KNOWN"], "submenu:" .. L["CONDITION_COMBAT"],
            "submenu:" .. L["CONDITION_SHAPESHIFT"], "submenu:" .. L["CONDITION_STEALTH"],
            "submenu:" .. L["CONDITION_ACTIONBARS"], "submenu:" .. L["CONDITION_MISC"], "submenu:" .. L["CONDITION_SWITCHES"],
            "divider:nil", "title:" .. L["OTHER_OPTIONS"],
            "submenu:" .. L["IMPORTANCE"], "submenu:" .. L["MOVE_TO"], "submenu:" .. L["COPY_TO"], "checkbox:" .. L["ACTION_DISABLED"],
            "button:" .. L["CONVERT_TO_MACRO_TEXT"], "button:" .. L["REPLACE_ACTION"], "button:" .. L["DELETE"],
        };
        local got = Shape(nodes);
        check(#got == #want, "rows: " .. table.concat(got, ", "));
        for i = 1, #want do
            check(got[i] == want[i], "row " .. i .. " is " .. got[i] .. ", not " .. want[i]);
        end
    end);

    test("a menu over several actions is headed by how many, and an action with no key has no Unbind", function()
        local first = Load({ Spell(1, nil, nil), Spell(2, nil, nil), Spell(3, nil, nil) });
        local nodes = Build(CopiesOf(first), ROW);
        check(nodes[1].kind == "title" and nodes[1].label == format(L["BULK_MENU_TITLE"], 3), "the heading: " .. tostring(nodes[1].label));
        check(not Has(nodes, L["UNBIND"]), "Unbind stands over actions with no key");
    end);

    test("the layer line stands under the name only when the caller names one, in the arrival's blue over an arrival", function()
        local first = Load({ Spell(1, "F1", 1), Spell(2, "F1", 1, { arrivalID = 7 }) });
        local plain = Build({ CopyOf(first[1]) }, { kind = "row", list = "layerList", layerLabel = "Account", destinations = {} });
        check(plain[2].kind == "title" and plain[2].label == "Account" and plain[2].color == nil, "the layer line over a plain action");
        local arrived = Build({ CopyOf(first[2]) }, { kind = "row", list = "layerList", layerLabel = "Account", destinations = {} });
        check(arrived[2].label == "Account" and arrived[2].color == DebindUI.ActionText.IMPORTED_FONT_COLOR, "the layer line over an arrival");
        check(Build({ CopyOf(first[1]) }, ROW)[2].label ~= "Account", "a layer line stood with none given");
    end);

    test("building over no action raises", function()
        local ok, err = pcall(Build, {}, ROW);
        check(not ok and tostring(err):find("no actions", 1, true), "it did not refuse nothing by name: " .. tostring(err));
    end);

    ---------------------------------------------------------------------------
    -- The way to a switch nothing defines
    ---------------------------------------------------------------------------

    test("an item for each switch the picks name that nothing defines, and none without the Storage tab", function()
        local first = Load({
            { type = Constants.MACROTEXT, value = "/cast [$typo] Foo", key = "F1", seq = 1,
                conditions = { ["$other"] = true, ["$made"] = false } },
            Spell(585, "F2", 1),
        });
        DebindPrivate.CreateSwitch("$made");
        local function Items(nodes)
            local out = {};
            for _, node in ipairs(nodes) do
                if (node.findSwitch) then
                    out[#out + 1] = node.findSwitch .. "=" .. node.label;
                end
            end
            return table.concat(out, "; ");
        end
        local function Item(name)
            return name .. "=" .. format(L["SWITCH_FIND_IN_STORAGE"], name, L["STORAGE_TITLE"]);
        end
        local want = Item("$other") .. "; " .. Item("$typo");
        local nodes = Build({ CopyOf(first[1]) }, ROW);
        check(Items(nodes) == want, "the items: " .. Items(nodes));
        check(Items(Build(CopiesOf(first), ROW)) == want, "over two picks: " .. Items(Build(CopiesOf(first), ROW)));
        check(Items(Build({ CopyOf(first[2]) }, ROW)) == "", "an item over an action that names no switch");

        -- The drawn row hands the name on and closes the menu.
        local asked;
        local menu = DebindUI.ActionMenu.Show({}, nodes, { CopyOf(first[1]) }, nil, nil, nil, function(name) asked = name; end);
        local label = format(L["SWITCH_FIND_IN_STORAGE"], "$typo", L["STORAGE_TITLE"]);
        for _, row in ipairs(menu:Rows()) do
            if (row.text == label) then
                menu:Pick(row);
            end
        end
        check(asked == "$typo" and menu.closed, "the press handed on " .. tostring(asked));

        local shim = require("wow_shim");
        local kept = shim.world.addOnStates;
        shim.world.addOnStates = { DebindStorage = Enum.AddOnEnableState.None };
        local ok, got = pcall(function() return Items(Build({ CopyOf(first[1]) }, ROW)); end);
        shim.world.addOnStates = kept;
        check(ok and got == "", "with no Storage tab: " .. tostring(got));
    end);

    test("the page on a missing switch follows those items, once, alone without the Storage tab, and over no action that lacks none", function()
        local first = Load({
            { type = Constants.MACROTEXT, value = "/cast [$typo] Foo", key = "F1", seq = 1, conditions = { ["$other"] = true } },
            Spell(585, "F2", 1),
        });
        --- The rows that find a switch or lead to a page, in the order they stand.
        local function Ways(copies)
            local out = {};
            for _, node in ipairs(Build(copies, ROW)) do
                if (node.help) then
                    check(node.kind == "button" and node.label == DebindUI.Help.TitleOf(node.help), "the row reads " .. tostring(node.label));
                end
                out[#out + 1] = node.findSwitch or node.help;
            end
            return table.concat(out, ",");
        end
        check(Ways({ CopyOf(first[1]) }) == "$other,$typo,missing-switch", "the ways: " .. Ways({ CopyOf(first[1]) }));
        check(Ways(CopiesOf(first)) == "$other,$typo,missing-switch", "over two picks: " .. Ways(CopiesOf(first)));
        check(Ways({ CopyOf(first[2]) }) == "", "over an action that names no switch: " .. Ways({ CopyOf(first[2]) }));

        local shim = require("wow_shim");
        local kept = shim.world.addOnStates;
        shim.world.addOnStates = { DebindStorage = Enum.AddOnEnableState.None };
        local ok, got = pcall(function() return Ways({ CopyOf(first[1]) }); end);
        shim.world.addOnStates = kept;
        check(ok and got == "missing-switch", "with no Storage tab: " .. tostring(got));
    end);

    ---------------------------------------------------------------------------
    -- Accept and Reject
    ---------------------------------------------------------------------------

    test("Accept and Reject stand only over a selection holding an arrival, and only for the arrivals", function()
        local first = Load({ Spell(1, "F1", 1), Spell(2, "F1", 1, { arrivalID = 7 }) });
        check(not Has(Build({ CopyOf(first[1]) }, ROW), L["APPROVE_IMPORT"]), "Accept stands over a plain action");
        check(not Has(Build({ CopyOf(first[1]) }, ROW), L["REJECT_IMPORT"]), "Reject stands over a plain action");
        local nodes = Build(CopiesOf(first), ROW);
        check(Has(nodes, L["APPROVE_IMPORT"]) and Has(nodes, L["REJECT_IMPORT"]), "no Accept and Reject over a mixed selection");
    end);

    test("Accept takes the badge off the arrivals and nothing else, in one write", function()
        local first = Load({ Spell(1, "F1", 1), Spell(2, "F1", 1, { arrivalID = 7 }), Spell(3, "F2", 1, { arrivalID = 7 }) });
        local copies = CopiesOf(first);
        local writes = Count("UpdateActions");
        local ok, err = pcall(Node(Build(copies, ROW), L["APPROVE_IMPORT"]).press, copies);
        writes.restore();
        check(ok, "it raised: " .. tostring(err));
        check(writes.calls == 1, "UpdateActions ran " .. writes.calls .. " times");
        check(first[2].arrivalID == nil and first[3].arrivalID == nil, "an arrival kept its badge");
        check(first[1].arrivalID == nil and first[1].key == "F1", "the plain action changed");
    end);

    test("Accept explains itself over one arrival only, and says whether the arrival came with a key", function()
        local first = Load({ Spell(1, "F1", 1, { arrivalID = 7 }), Spell(2, nil, nil, { arrivalID = 7 }) });
        local withKey = Node(Build({ CopyOf(first[1]) }, ROW), L["APPROVE_IMPORT"]);
        check(withKey.tooltip and withKey.tooltip[1].text == L["ORDER_ACCEPT_DESC"], "the tooltip over one arrival with a key");
        local keyless = Node(Build({ CopyOf(first[2]) }, ROW), L["APPROVE_IMPORT"]);
        check(keyless.tooltip and keyless.tooltip[1].text == L["ORDER_ACCEPT_NO_KEY_DESC"], "the tooltip over one arrival with no key");
        check(Node(Build(CopiesOf(first), ROW), L["APPROVE_IMPORT"]).tooltip == nil, "a tooltip written for one stood over two");
        local mixed = Load({ Spell(3, "F2", 1), Spell(4, "F3", 1), Spell(5, "F1", 1, { arrivalID = 7 }) });
        check(Node(Build(CopiesOf(mixed), ROW), L["APPROVE_IMPORT"]).tooltip == nil, "a tooltip for \"this one\" stood over an arrival among plain actions");
        check(Node(Build(CopiesOf(mixed), ROW), L["REJECT_IMPORT"]).tooltip == nil, "Reject's tooltip for \"this one\" stood over an arrival among plain actions");
    end);

    test("Reject asks first about the arrivals only, writes nothing itself, and says where the snapshot stays", function()
        local first = Load({ Spell(1, "F1", 1), Spell(2, "F1", 1, { arrivalID = 7 }) });
        local copies = CopiesOf(first);
        local reject = Node(Build(copies, ROW), L["REJECT_IMPORT"]);
        check(reject.confirm and reject.confirm.kind == "reject" and #reject.confirm.targets == 1
            and reject.confirm.targets[1] == copies[2], "the confirmation does not name the arrival");
        check(reject.press == nil, "the row writes before the answer");
        local one = Load({ Spell(3, "F1", 1, { arrivalID = 7 }) });
        local tip = Node(Build({ CopyOf(one[1]) }, ROW), L["REJECT_IMPORT"]).tooltip;
        check(tip and tip[1].text == format(L["REJECT_IMPORT_DESC"], L["STORAGE_TITLE"]), "the Reject tooltip over one arrival");
    end);

    ---------------------------------------------------------------------------
    -- Unbind
    ---------------------------------------------------------------------------

    test("Unbind stands where something has a key, and takes the key off those that have one, in one write", function()
        local first = Load({ Spell(1, "F1", 1), Spell(2, nil, nil), Spell(3, "F2", 1) });
        local copies = CopiesOf(first);
        local unbind = Node(Build(copies, ROW), L["UNBIND"]);
        local writes = Count("UpdateActions");
        local ok, err = pcall(unbind.press, copies);
        writes.restore();
        check(ok, "it raised: " .. tostring(err));
        check(writes.calls == 1, "UpdateActions ran " .. writes.calls .. " times");
        check(first[1].key == nil and first[3].key == nil, "a key stayed");
        check(not Has(Build({ CopyOf(first[2]) }, ROW), L["UNBIND"]), "Unbind stands over an action with no key");
    end);

    test("Unbind asks first only when it would take apart a group of the selection", function()
        local first = Load({ Spell(1, "F1", 1), Spell(2, "F1", 2), Spell(3, "F2", 1), Spell(4, "F1", 1, { arrivalID = 7 }) });
        local copies = CopiesOf(first);
        local function Unbind(selection)
            return Node(Build(selection, ROW), L["UNBIND"]);
        end
        check(Unbind({ copies[1] }).confirm == nil, "one action was asked about");
        check(Unbind({ copies[1], copies[3] }).confirm == nil, "two on different keys were asked about");
        check(Unbind({ copies[1], copies[4] }).confirm == nil, "the reader's own and an arrival on one key are two groups");
        local confirm = Unbind({ copies[1], copies[2], copies[3] }).confirm;
        check(confirm and confirm.kind == "unbind" and #confirm.targets == 2
            and confirm.targets[1] == copies[1] and confirm.targets[2] == copies[2], "the pair that goes together was not named");
    end);

    ---------------------------------------------------------------------------
    -- Run sooner, Run later
    ---------------------------------------------------------------------------

    local function HasOrder(nodes)
        local up, down = Has(nodes, L["ORDER_MOVE_UP"]), Has(nodes, L["ORDER_MOVE_DOWN"]);
        check(up == down, "only one of Run sooner and Run later stands");
        return up;
    end

    test("Run sooner and Run later stand in the key list only, and only where the selection holds an action the order can move", function()
        local first = Load({ Spell(1, "F1", 1), Spell(2, "F1", 2), Spell(3, nil, nil), Spell(4, nil, nil),
            Spell(5, "F2", 1, { arrivalID = 7 }), Spell(6, "F3", 1, { arrivalID = 7 }) });
        local copies = CopiesOf(first);
        check(not HasOrder(Build({ copies[1] }, ROW)), "they stand in the layer list");
        check(not HasOrder(Build({ copies[1] }, { kind = "header", list = "keyList", key = "F1" })), "they stand on a heading");
        check(HasOrder(Build({ copies[1] }, KEYS)), "they are missing in the key list");
        check(not HasOrder(Build({ copies[3] }, KEYS)), "they stand over an action with no key");
        check(not HasOrder(Build({ copies[5] }, KEYS)), "they stand over an arrival alone");
        check(not HasOrder(Build({ copies[3], copies[4] }, KEYS)), "they stand over several actions with no key");
        check(not HasOrder(Build({ copies[5], copies[6] }, KEYS)), "they stand over several arrivals");
        check(not HasOrder(Build({ copies[3], copies[5] }, KEYS)), "they stand over a keyless action and an arrival");
        check(HasOrder(Build({ copies[1], copies[3] }, KEYS)), "they are missing where one action in the selection can be moved");
        check(HasOrder(Build({ copies[3], copies[1] }, KEYS)), "they are missing where the action that can be moved is not the first");
    end);

    test("over several actions both stand, locked to one at a time", function()
        local first = Load({ Spell(1, "F1", 1), Spell(2, "F1", 2), Spell(3, nil, nil) });
        for _, selection in ipairs({ { 1, 3 }, { 1, 2 } }) do
            local nodes = Build({ CopyOf(first[selection[1]]), CopyOf(first[selection[2]]) }, KEYS);
            for _, label in ipairs({ L["ORDER_MOVE_UP"], L["ORDER_MOVE_DOWN"] }) do
                local item = Node(nodes, label);
                check(item.blocked == L["MENU_BLOCKED_ONLY_ONE"] and item.press == nil, label .. " is not locked to one");
            end
        end
    end);

    test("the key's group is gathered once for both, and once more at the press", function()
        local first = Load({ Spell(1, "F1", 1), Spell(2, "F1", 2) });
        local copy = CopyOf(first[1]);
        local gathers = Count("CollectCopiesForKey");
        local nodes = Build({ copy }, KEYS);
        check(gathers.calls == 1, "the group was gathered " .. gathers.calls .. " times to build the menu");
        Node(nodes, L["ORDER_MOVE_DOWN"]).press({ copy });
        gathers.restore();
        check(gathers.calls == 2, "the group was gathered " .. gathers.calls .. " times with the press");
    end);

    test("a press after the key was taken off raises nothing and swaps nothing", function()
        local first = Load({ Spell(1, "F1", 1), Spell(2, "F1", 2) });
        local copy = CopyOf(first[1]);
        local down = Node(Build({ copy }, KEYS), L["ORDER_MOVE_DOWN"]);
        copy.key = nil;
        DebindPrivate.UpdateActions({ copy });
        local writes = Count("SwapOrder");
        local ok, err = pcall(down.press, { copy });
        writes.restore();
        check(ok, "it raised: " .. tostring(err));
        check(writes.calls == 0, "a swap ran for an action with no key");
    end);

    test("a move with nowhere to go is locked with the reason, and one with a neighbour presses a swap", function()
        local first = Load({ Spell(1, "F1", 1), Spell(2, "F1", 2) });
        local rows = DebindPrivate.CollectCopiesForKey("F1");
        local top, bottom = rows[1].action, rows[2].action;
        local topNodes = Build({ top }, KEYS);
        check(Node(topNodes, L["ORDER_MOVE_UP"]).blocked == L["ORDER_BLOCKED_ALREADY_FIRST"], "the top action can go up");
        local down = Node(topNodes, L["ORDER_MOVE_DOWN"]);
        check(down.blocked == nil and down.tooltip and down.tooltip[1].text == L["ORDER_MOVE_DOWN_DESC"], "the top action cannot go down");
        local writes = Count("SwapOrder");
        down.press({ top });
        writes.restore();
        check(writes.calls == 1, "SwapOrder ran " .. writes.calls .. " times");
        local after = DebindPrivate.CollectCopiesForKey("F1");
        check(after[1].action == bottom and after[2].action == top, "the order did not swap");
        check(first[1].seq == 2 and first[2].seq == 1, "the stored numbers did not swap");
    end);

    test("the action below goes the other way, found by the action and not by the place", function()
        local first = Load({ Spell(1, "F1", 1), Spell(2, "F1", 2) });
        local rows = DebindPrivate.CollectCopiesForKey("F1");
        local top, bottom = rows[1].action, rows[2].action;
        local nodes = Build({ bottom }, KEYS);
        check(Node(nodes, L["ORDER_MOVE_DOWN"]).blocked == L["ORDER_BLOCKED_ALREADY_LAST"], "the bottom action can go down");
        Node(nodes, L["ORDER_MOVE_UP"]).press({ bottom });
        local after = DebindPrivate.CollectCopiesForKey("F1");
        check(after[1].action == bottom and after[2].action == top, "the order did not swap");
        check(first[1].seq == 2 and first[2].seq == 1, "the stored numbers did not swap");
    end);

    -- The row moved in the list, and may have moved out of sight: the pick asks the key list to show it.
    test("a swap hands the moved action to the pick, and a press that swaps nothing hands nothing", function()
        Load({ Spell(1, "F1", 1), Spell(2, "F1", 2) });
        local rows = DebindPrivate.CollectCopiesForKey("F1");
        local top, bottom = rows[1].action, rows[2].action;
        local handed = {};
        local context = { kind = "row", list = "keyList", destinations = {}, pick = function(copies)
            handed[#handed + 1] = copies;
        end };
        Node(Build({ top }, context), L["ORDER_MOVE_DOWN"]).press({ top });
        check(#handed == 1 and #handed[1] == 1 and handed[1][1] == top, "the moved action was not handed to the pick");
        local up = Node(Build({ top }, context), L["ORDER_MOVE_UP"]);
        DebindPrivate.DeleteActions({ bottom });
        up.press({ top });
        check(#handed == 1, "a press with no neighbour left handed " .. (#handed - 1) .. " picks");
    end);

    test("the neighbour is asked again at the press, and an action deleted since the menu opened raises nothing", function()
        Load({ Spell(1, "F1", 1), Spell(2, "F1", 2) });
        local rows = DebindPrivate.CollectCopiesForKey("F1");
        local nodes = Build({ rows[1].action }, KEYS);
        local down = Node(nodes, L["ORDER_MOVE_DOWN"]);
        DebindPrivate.DeleteActions({ rows[2].action });
        local writes = Count("SwapOrder");
        local ok, err = pcall(down.press, { rows[1].action });
        writes.restore();
        check(ok, "it raised: " .. tostring(err));
        check(writes.calls == 0, "a swap ran with no neighbour left");
        DebindPrivate.DeleteActions({ rows[1].action });
        local gone = Build({ rows[1].action }, KEYS);
        check(Node(gone, L["ORDER_MOVE_UP"]).blocked == L["ORDER_BLOCKED_ALREADY_FIRST"], "a deleted action is not refused with the first reason");
        check(Node(gone, L["ORDER_MOVE_DOWN"]).blocked == L["ORDER_BLOCKED_ALREADY_LAST"], "a deleted action is not refused with the last reason");
    end);

    ---------------------------------------------------------------------------
    -- Importance
    ---------------------------------------------------------------------------

    test("Importance is locked to one action, and its radios hold the stored value", function()
        local first = Load({ Spell(1, "F1", 1), Spell(2, "F2", 1, { priority = 5 }) });
        local copies = CopiesOf(first);
        local locked = Node(Build(copies, ROW), L["IMPORTANCE"]);
        check(locked.kind == "button" and locked.blocked == L["MENU_BLOCKED_ONLY_ONE"] and locked.children == nil,
            "Importance over two actions is not a locked leaf");

        local function Held(copy)
            local radios = {};
            for _, child in ipairs(Node(Build({ copy }, ROW), L["IMPORTANCE"]).children) do
                if (child.kind == "radio") then
                    radios[#radios + 1] = child;
                end
            end
            check(#radios == Constants.MAX_IMPORTANCE - Constants.MIN_IMPORTANCE + 1, "the radios: " .. #radios);
            local held = {};
            for i = 1, #radios do
                if (radios[i].holds(copy)) then
                    held[#held + 1] = i;
                end
            end
            return held;
        end
        local default = Held(copies[1]);
        check(#default == 1 and default[1] == Constants.DEFAULT_IMPORTANCE, "the default is not the one radio held");
        local fives = Held(copies[2]);
        check(#fives == 1 and fives[1] == 5, "a stored 5 is not the one radio held");
    end);

    test("an Importance radio writes the stored shape: nil for the default, the number otherwise", function()
        local first = Load({ Spell(1, "F1", 1, { priority = 5 }) });
        local copy = CopyOf(first[1]);
        local radios = Node(Build({ copy }, ROW), L["IMPORTANCE"]).children;
        radios[1].apply(copy);
        DebindPrivate.UIDoor.UpdateActions({ copy });
        check(first[1].priority == 1, "very high stored as " .. tostring(first[1].priority));
        radios[Constants.DEFAULT_IMPORTANCE].apply(copy);
        DebindPrivate.UIDoor.UpdateActions({ copy });
        check(first[1].priority == nil, "the default stored as " .. tostring(first[1].priority));
    end);

    test("the Importance group is blue where an action holds a value other than the default", function()
        local first = Load({ Spell(1, "F1", 1), Spell(2, "F2", 1, { priority = 1 }) });
        local group = Node(Build({ CopyOf(first[1]) }, ROW), L["IMPORTANCE"]);
        check(not group.active(CopyOf(first[1])) and group.active(CopyOf(first[2])), "active does not follow the stored value");
    end);

    ---------------------------------------------------------------------------
    -- Move to, Copy to
    ---------------------------------------------------------------------------

    local DESTINATIONS = { { layerID = 1, label = "One" }, { layerID = 2, label = "Two" } };

    local function MenuWith(copies, pick)
        return Build(copies, { kind = "row", list = "layerList", destinations = DESTINATIONS, pick = pick });
    end

    test("Move to and Copy to list the destinations, the layer the selection is in marked and locked under Move only", function()
        local first = Load({ Spell(1, "F1", 1) });
        local nodes = MenuWith({ CopyOf(first[1]) });
        local move, copy = Node(nodes, L["MOVE_TO"]), Node(nodes, L["COPY_TO"]);
        check(move.kind == "submenu" and move.children[1].kind == "title" and move.children[1].label == L["MOVE_TO"], "Move to does not open on its title");
        local here, there = move.children[2], move.children[3];
        check(here.label == format(L["CURRENT_TAB_SUFFIX"], "One") and here.blocked == L["MOVE_TO_CURRENT_LAYER_BLOCKED"] and here.press == nil,
            "the layer it is in under Move");
        check(there.label == "Two" and there.blocked == nil and there.press, "another layer under Move");
        check(copy.children[2].label == format(L["CURRENT_TAB_SUFFIX"], "One") and copy.children[2].blocked == nil and copy.children[2].press,
            "the layer it is in under Copy");
    end);

    test("a selection in more than one layer marks none of them", function()
        local first, second = Load({ Spell(1, "F1", 1) }, { Spell(2, "F2", 1) });
        local nodes = MenuWith({ CopyOf(first[1]), CopyOf(second[1]) });
        local move = Node(nodes, L["MOVE_TO"]);
        check(move.children[2].label == "One" and move.children[2].blocked == nil, "a layer was marked");
        check(move.children[3].label == "Two" and move.children[3].blocked == nil, "a layer was marked");
    end);

    test("Move to moves the selection in one write and picks nothing, and Copy to hands the copies it made to the pick", function()
        local first, second = Load({ Spell(1, "F1", 1), Spell(2, "F2", 1) });
        local copies = CopiesOf(first);
        local handed = {};
        local function Pick(made)
            handed[#handed + 1] = made;
        end
        local nodes = MenuWith(copies, Pick);
        local moves = Count("MoveActions");
        Node(nodes, L["MOVE_TO"]).children[3].press(copies);
        moves.restore();
        check(moves.calls == 1, "MoveActions ran " .. moves.calls .. " times");
        check(#second == 2 and #DebindPrivate.GetProfileLayer(1).actions == 0, "the actions did not move");
        check(#handed == 0, "a move picked");

        local back = CopiesOf(second);
        local made = Node(MenuWith(back, Pick), L["COPY_TO"]).children[2].press(back);
        check(#made == 2 and made[1] ~= back[1] and made[1].layerID == 1, "Copy to did not answer the new copies");
        check(#DebindPrivate.GetProfileLayer(1).actions == 2 and #DebindPrivate.GetProfileLayer(2).actions == 2, "the copies are not in both layers");
        check(#handed == 1 and handed[1] == made, "the copies were not handed to the pick");
    end);

    -- The core makes nothing for an action that left every layer while the menu was open, and an empty
    -- pick is a command PickActions refuses.
    test("Copy to hands nothing to the pick when the core made nothing", function()
        local first = Load({ Spell(1, "F1", 1), Spell(2, "F2", 1) });
        local copies = CopiesOf(first);
        local handed = 0;
        local nodes = MenuWith(copies, function() handed = handed + 1; end);
        DebindPrivate.DeleteActions(copies);
        local made = Node(nodes, L["COPY_TO"]).children[2].press(copies);
        check(#made == 0, "the core made " .. #made);
        check(handed == 0, "the pick was handed an empty answer");
    end);

    test("a row menu built with no destinations is an error where it is built", function()
        local first = Load({ Spell(1, "F1", 1) });
        local ok, err = pcall(Build, { CopyOf(first[1]) }, { kind = "row", list = "layerList" });
        check(not ok and tostring(err):find("ipairs", 1, true), "built with none: " .. tostring(err));
    end);

    test("Move to and Copy to are locked, with the reason for how much of the selection is waiting", function()
        local first = Load({ Spell(1, "F1", 1), Spell(2, "F1", 1, { arrivalID = 7 }), Spell(3, "F2", 1, { arrivalID = 7 }) });
        local copies = CopiesOf(first);
        local function Reasons(selection)
            local nodes = MenuWith(selection);
            local move, copy = Node(nodes, L["MOVE_TO"]), Node(nodes, L["COPY_TO"]);
            check(move.kind == "button" and move.children == nil and copy.kind == "button" and copy.children == nil, "a locked list is not a leaf");
            check(move.blocked == copy.blocked, "Move and Copy give two reasons");
            return move.blocked;
        end
        check(Reasons({ copies[2] }) == L["MOVE_BLOCKED_IMPORTED"], "one arrival");
        check(Reasons({ copies[2], copies[3] }) == L["BULK_BLOCKED_ALL_IMPORTED"], "all arrivals");
        check(Reasons({ copies[1], copies[2] }) == L["BULK_BLOCKED_SOME_IMPORTED"], "some arrivals");
    end);

    ---------------------------------------------------------------------------
    -- Turn this action off, Delete
    ---------------------------------------------------------------------------

    test("Turn this action off writes true on and nothing off, and the core takes both", function()
        local first = Load({ Spell(1, "F1", 1) });
        local copy = CopyOf(first[1]);
        local box = Node(Build({ copy }, ROW), L["ACTION_DISABLED"]);
        check(box.holds(copy) == false, "held before it was ticked");
        box.apply(copy, true);
        DebindPrivate.UIDoor.UpdateActions({ copy });
        check(first[1].disabled == true and box.holds(copy), "ticking did not store true");
        box.apply(copy, false);
        DebindPrivate.UIDoor.UpdateActions({ copy });
        check(first[1].disabled == nil and not box.holds(copy), "clearing did not store nil");
    end);

    test("Delete asks first about the whole selection and writes nothing itself", function()
        local first = Load({ Spell(1, "F1", 1), Spell(2, "F2", 1), Spell(3, "F3", 1, { arrivalID = 7 }) });
        local copies = CopiesOf(first);
        local delete = Node(Build(copies, ROW), L["DELETE"]);
        check(delete.confirm and delete.confirm.kind == "delete" and #delete.confirm.targets == 3, "the confirmation does not name all three");
        check(delete.press == nil, "the row writes before the answer");
        check(#DebindPrivate.GetProfileLayer(1).actions == 3, "an action was deleted before the answer");
    end);

    ---------------------------------------------------------------------------
    -- The condition groups
    ---------------------------------------------------------------------------

    local function Child(node, label)
        return Node(node.children, label);
    end

    --- Writes one node on the copy and hands it to the core as the menu's drawing layer will: a core
    --- that would change the copy again (the shape is not the stored one) raises.
    local function Apply(node, copy, on)
        node.apply(copy, on);
        DebindPrivate.UIDoor.UpdateActions({ copy });
    end

    local function GroupOf(copy, label)
        return Node(Build({ copy }, ROW), label);
    end

    --- What a group row says is wrong with `copy`, asked the way the drawing layer asks: the copy's
    --- problems gathered once and handed in.
    local function Issue(node, copy)
        return node.issue(copy, ActionMenuTree.IssuesOf(copy));
    end

    test("the condition groups stand in GROUP_ORDER's order, a group where its first label is, and not on a heading", function()
        local first = Load({ Spell(1, "F1", 1) });
        local labels = { "CONDITION_UNITS", "CONDITION_GROUP", "CONDITION_LIFE", "CONDITION_SPEC", "CONDITION_TALENT", "CONDITION_KNOWN", "CONDITION_SPELL_TO_CAST", "CONDITION_COMBAT", "CONDITION_SHAPESHIFT", "CONDITION_STEALTH",
            "CONDITION_BONUSBAR", "CONDITION_SKYRIDING", "CONDITION_SWITCHES" };
        local at = {};
        for i, label in ipairs(ActionMenuTree.GROUP_ORDER) do
            at[label] = i;
        end
        for i = 2, #labels do
            check(at[labels[i - 1]] < at[labels[i]], labels[i - 1] .. " does not come before " .. labels[i] .. " in GROUP_ORDER");
        end
        local nodes = Build({ CopyOf(first[1]) }, ROW);
        local drawn = {};
        for i = 1, #nodes do
            if (nodes[i].kind == "submenu") then
                drawn[#drawn + 1] = nodes[i].label;
            end
        end
        local want = { "TARGET_UNIT", "CASTING", "CONDITION_UNITS", "CONDITION_GROUP", "CONDITION_LIFE", "CONDITION_SPEC", "CONDITION_TALENT", "CONDITION_KNOWN", "CONDITION_COMBAT", "CONDITION_SHAPESHIFT", "CONDITION_STEALTH",
            "CONDITION_ACTIONBARS", "CONDITION_MISC", "CONDITION_SWITCHES", "IMPORTANCE", "MOVE_TO", "COPY_TO" };
        for i = 1, #want do
            check(drawn[i] == L[want[i]], "group " .. i .. " is " .. tostring(drawn[i]) .. ", not " .. L[want[i]]);
        end
        local heading = Build({ CopyOf(first[1]) }, { kind = "header", list = "keyList", key = "F1" });
        for i = 1, #heading do
            check(heading[i].kind ~= "submenu", "a group stands on a heading");
        end
    end);

    test("Combat is off, yes or no: each radio holds its value, and the core takes what each writes", function()
        local first = Load({ Spell(1, "F1", 1, { conditions = { stealth = true } }) });
        local copy = CopyOf(first[1]);
        local combat = GroupOf(copy, L["CONDITION_COMBAT"]);
        check(combat.children[1].kind == "title" and combat.children[1].label == L["CONDITION_COMBAT"], "no title opens the group");
        local off, yes, no = combat.children[2], combat.children[3], combat.children[4];
        check(off.label == L["DISABLE"] and yes.label == L["CONDITION_COMBAT_YES"] and no.label == L["CONDITION_COMBAT_NO"], "the three words");
        check(off.holds(copy) and not yes.holds(copy) and not no.holds(copy) and not combat.active(copy), "an untouched action");
        Apply(yes, copy);
        check(first[1].conditions.combat == true and yes.holds(copy) and combat.active(copy), "yes was not stored");
        Apply(no, copy);
        check(first[1].conditions.combat == false and no.holds(copy) and combat.active(copy), "no was not stored as false");
        Apply(off, copy);
        check(first[1].conditions.combat == nil and first[1].conditions.stealth == true and off.holds(copy), "off left something behind");
    end);

    test("clearing the last condition takes the conditions table with it", function()
        local first = Load({ Spell(1, "F1", 1) });
        local copy = CopyOf(first[1]);
        local combat = GroupOf(copy, L["CONDITION_COMBAT"]);
        Apply(combat.children[3], copy);
        check(first[1].conditions ~= nil, "no table to clear");
        Apply(combat.children[2], copy);
        check(first[1].conditions == nil, "an empty conditions table was left");
    end);

    test("a mask group has Off and a box a bit, clearing the last bit stores 0, and Off clears it", function()
        local first = Load({ Spell(1, "F1", 1) });
        local copy = CopyOf(first[1]);
        local group = GroupOf(copy, L["CONDITION_GROUP"]);
        local off, none, party, raid = group.children[2], group.children[3], group.children[4], group.children[5];
        check(none.label == L["GROUP_NONE"] and party.label == L["GROUP_PARTY"] and raid.label == L["GROUP_RAID"], "the three boxes");
        check(off.holds(copy) and not none.holds(copy) and not party.holds(copy), "an untouched action");
        Apply(party, copy, true);
        Apply(raid, copy, true);
        check(first[1].conditions.groups == Constants.GROUP_PARTY + Constants.GROUP_RAID, "two bits: " .. tostring(first[1].conditions.groups));
        check(party.holds(copy) and raid.holds(copy) and not none.holds(copy) and not off.holds(copy), "the boxes do not follow the mask");
        Apply(party, copy, false);
        Apply(raid, copy, false);
        check(first[1].conditions.groups == 0, "the last bit cleared stored " .. tostring(first[1].conditions.groups));
        check(Issue(group, copy) == Constants.BINDING_ISSUE_GROUPS_NONE_SELECTED, "nothing picked is not reported on the group");
        Apply(off, copy);
        check(first[1].conditions == nil, "Off left the mask");
    end);

    test("Shapeshift has a box for each of the eleven forms, named by the client where it names one", function()
        local first = Load({ Spell(1, "F1", 1) });
        local copy = CopyOf(first[1]);
        local realInfo, realName = _G.GetShapeshiftFormInfo, DebindPrivate.GetSpellNameAndIconID;
        _G.GetShapeshiftFormInfo = function(id)
            if (id == 1) then
                return nil, nil, nil, 5487;
            end
        end;
        DebindPrivate.GetSpellNameAndIconID = function(spellID)
            return spellID == 5487 and "Bear Form" or nil;
        end;
        local ok, group = pcall(GroupOf, copy, L["CONDITION_SHAPESHIFT"]);
        _G.GetShapeshiftFormInfo, DebindPrivate.GetSpellNameAndIconID = realInfo, realName;
        check(ok, tostring(group));
        check(#group.children == 1 + 1 + 11, "rows: " .. #group.children);
        check(group.children[3].label == format("%s (%s)", format(L["CONDITION_FORM_N"], 0), L["NO_SHAPESHIFT"]), "form 0: " .. group.children[3].label);
        check(group.children[4].label == format("%s (%s)", format(L["CONDITION_FORM_N"], 1), "Bear Form"), "form 1: " .. group.children[4].label);
        check(group.children[5].label == format(L["CONDITION_FORM_N"], 2), "form 2: " .. group.children[5].label);
        Apply(group.children[4], copy, true);
        check(first[1].conditions.forms == 2, "form 1 stored " .. tostring(first[1].conditions.forms));
        Apply(group.children[13], copy, true);
        check(first[1].conditions.forms == 2 + 2 ^ 10, "form 10 stored " .. tostring(first[1].conditions.forms));
    end);

    test("Action Bars holds the stance bar, the bar takeover and the extra button, and answers for what they hold", function()
        local first = Load({ Spell(1, "F1", 1), Spell(2, "F2", 1, { conditions = { bonusbars = 0 } }) });
        local plain, empty = CopyOf(first[1]), CopyOf(first[2]);
        local bars = GroupOf(plain, L["CONDITION_ACTIONBARS"]);
        check(#bars.children == 4 and bars.children[1].kind == "title", "rows: " .. #bars.children);
        local stance, takeover, extra = bars.children[2], bars.children[3], bars.children[4];
        check(stance.label == L["CONDITION_BONUSBAR"] and takeover.label == L["CONDITION_BARTAKEOVER"] and extra.label == L["CONDITION_EXTRABAR"], "the three groups");
        check(#stance.children == 1 + 1 + Constants.MAX_BONUSBAR_OFFSET + 1, "stance rows: " .. #stance.children);
        check(stance.children[3].label == DebindUI.ActionText.BonusBarLabel(0), "the first offset's label");
        check(#takeover.children == 2 + #Constants.BARTAKEOVER_CELLS, "takeover rows: " .. #takeover.children);
        local replaced;
        for _, row in ipairs(takeover.children) do
            if (row.label == L["CONDITION_BARTAKEOVER_REPLACED"]) then
                replaced = row;
            end
        end
        check(replaced and replaced.tooltip and replaced.tooltip[1].text
            == format(L["CONDITION_BARTAKEOVER_REPLACED_DESC"], L["CONDITION_BONUSBAR"]), "the replaced bar's tooltip");
        check(not bars.active(plain) and Issue(bars, plain) == nil, "an untouched action is marked");
        Apply(extra.children[3], plain);
        check(first[1].conditions.extrabar == true and bars.active(plain), "the parent does not roll the extra button up");
        check(Issue(bars, empty) == Constants.BINDING_ISSUE_BONUSBARS_NONE_SELECTED, "the parent does not roll the stance bar's problem up");
        check(Issue(GroupOf(empty, L["CONDITION_ACTIONBARS"]).children[2], empty) == Constants.BINDING_ISSUE_BONUSBARS_NONE_SELECTED,
            "the stance bar does not answer for its own problem");
        check(Issue(takeover, empty) == nil, "the bar takeover answers for the stance bar's problem");
    end);

    test("Miscellaneous holds six yes-or-no groups and is active when one of them is", function()
        local first = Load({ Spell(1, "F1", 1) });
        local copy = CopyOf(first[1]);
        local misc = GroupOf(copy, L["CONDITION_MISC"]);
        local names = {};
        for i = 2, #misc.children do
            names[#names + 1] = misc.children[i].label;
        end
        local want = { "CONDITION_MOUNTED", "CONDITION_SKYRIDING", "CONDITION_FLYABLE", "CONDITION_ADVFLYABLE", "CONDITION_FLYING", "CONDITION_INDOORS" };
        check(#names == #want, "rows: " .. table.concat(names, ", "));
        for i = 1, #want do
            check(names[i] == L[want[i]], "row " .. i .. " is " .. names[i]);
        end
        check(not misc.active(copy), "marked while nothing is set");
        Apply(Child(misc, L["CONDITION_INDOORS"]).children[4], copy);
        check(first[1].conditions.indoors == false and misc.active(copy), "indoors was not stored as false");
    end);

    test("Alive or Dead is the player row's dead axis, written in the stored shape and taken back out of it", function()
        local first = Load({ Spell(1, "F1", 1) });
        local copy = CopyOf(first[1]);
        local life = GroupOf(copy, L["CONDITION_LIFE"]);
        local off, alive, dead = life.children[2], life.children[3], life.children[4];
        check(off.label == L["DISABLE"] and alive.label == L["LIFE_ALIVE"] and dead.label == L["LIFE_DEAD"], "the three words");
        check(off.holds(copy) and not alive.holds(copy) and not dead.holds(copy) and not life.active(copy), "an untouched action");
        Apply(dead, copy);
        local row = first[1].conditions.units.player;
        check(row.dead == true and row.exists == true and dead.holds(copy) and life.active(copy), "dead was not stored");
        Apply(alive, copy);
        check(first[1].conditions.units.player.dead == false and alive.holds(copy) and not dead.holds(copy), "alive was not stored as false");
        Apply(off, copy);
        check(first[1].conditions == nil and off.holds(copy), "Off left the row, the table or the conditions behind");
    end);

    test("clearing Alive or Dead keeps a player row that remembers something else, and mends one that was switched off", function()
        local first = Load({ Spell(1, "F1", 1, { conditions = { units = { player = { exists = true, dead = true, group = 1 } } } }),
            Spell(2, "F2", 1, { conditions = { units = { player = { disabled = true, dead = true } } } }) });
        local kept, mended = CopyOf(first[1]), CopyOf(first[2]);
        Apply(GroupOf(kept, L["CONDITION_LIFE"]).children[2], kept);
        check(first[1].conditions.units.player and first[1].conditions.units.player.dead == nil
            and first[1].conditions.units.player.group == 1, "the other axis went with it");
        local life = GroupOf(mended, L["CONDITION_LIFE"]);
        check(not life.active(mended), "a switched-off row paints the group");
        Apply(life.children[4], mended);
        local row = first[2].conditions.units.player;
        check(row.disabled == nil and row.dead == true and row.exists == true, "the switched-off row was not mended");
    end);

    test("Switches lists the switches that exist and the undefined ones an action names, each a yes-or-no group", function()
        local first = Load({ Spell(1, "F1", 1, { conditions = { ["$aardvark"] = true } }), Spell(2, "F2", 1) });
        check(DebindPrivate.CreateSwitch("$beta"), "setup");
        check(DebindPrivate.CreateSwitch("$alpha"), "setup");
        local copies = CopiesOf(first);
        local group = GroupOf(copies[1], L["CONDITION_SWITCHES"]);
        local names = {};
        -- Under the title come the switches, then New Switch, a divider and the way into the help page.
        for i = 2, #group.children - 3 do
            names[#names + 1] = group.children[i].label;
        end
        check(table.concat(names, " ") == "$aardvark $alpha $beta", "the switches: " .. table.concat(names, " "));
        check(#GroupOf(copies[2], L["CONDITION_SWITCHES"]).children == 1 + 2 + 1 + 2, "an undefined switch no action names is listed");
        local gone, alpha = Child(group, "$aardvark"), Child(group, "$alpha");
        local code, name = Issue(gone, copies[1]);
        check(code == Constants.BINDING_ISSUE_UNDEFINED_SWITCH and name == "$aardvark", "the undefined switch is not marked");
        check(Issue(alpha, copies[1]) == nil, "a defined switch is marked");
        check(Issue(group, copies[1]) == Constants.BINDING_ISSUE_UNDEFINED_SWITCH, "the group does not answer for the undefined switch");
        check(group.active(copies[1]) and not group.active(copies[2]), "the group is not active exactly where a switch is named");
        check(group.tooltip and group.tooltip[1].text == L["SWITCHES_DESC"], "the group's explanation");
        Apply(alpha.children[3], copies[2]);
        check(first[2].conditions["$alpha"] == true and alpha.children[3].holds(copies[2]), "the switch was not stored");
        Apply(Child(group, "$aardvark").children[2], copies[1]);
        check(first[1].conditions == nil, "taking the undefined switch off left the table");
    end);

    test("Switches lists a condition that is not a switch's name under no row", function()
        local first = Load({ Spell(1, "F1", 1, { conditions = { combat = true, stealth = false, ["$aardvark"] = true } }) });
        local group = GroupOf(CopyOf(first[1]), L["CONDITION_SWITCHES"]);
        local names = {};
        for i = 2, #group.children - 3 do
            names[#names + 1] = group.children[i].label;
        end
        check(table.concat(names, " ") == "$aardvark", "the rows: " .. table.concat(names, " "));
    end);

    test("a Switches row with nothing wrong answers nil, whatever it holds", function()
        local first = Load({ Spell(1, "F1", 1) });
        local copy = CopyOf(first[1]);
        local group = GroupOf(copy, L["CONDITION_SWITCHES"]);
        check(#group.children == 2 + 2, "the setup defines a switch");
        check(Issue(group, copy) == nil, "an action with no problem is marked");
        check(DebindPrivate.CreateSwitch("$one"), "setup");
        group = GroupOf(copy, L["CONDITION_SWITCHES"]);
        check(Issue(group, copy) == nil, "an action with no problem is marked once a switch exists");
    end);

    test("an undefined switch marks the copies that name it and no others", function()
        local first = Load({ Spell(1, "F1", 1, { conditions = { ["$aardvark"] = true } }), Spell(2, "F2", 1) });
        local copies = CopiesOf(first);
        local group = Node(Build(copies, ROW), L["CONDITION_SWITCHES"]);
        local row = Child(group, "$aardvark");
        check(Issue(row, copies[1]) == Constants.BINDING_ISSUE_UNDEFINED_SWITCH, "the copy that names it is not marked");
        check(Issue(row, copies[2]) == nil, "a copy that does not name it is marked");
        check(Issue(group, copies[2]) == nil, "the group marks a copy that does not name it");
    end);

    test("a switched-off player row says nothing about life, and clearing it removes the row unless it remembers an axis", function()
        local first = Load({
            Spell(1, "F1", 1, { conditions = { units = { player = { disabled = true, dead = true } } } }),
            Spell(2, "F2", 1, { conditions = { units = { player = { disabled = true, dead = true, group = 1 } } } }),
        });
        local bare, remembering = CopyOf(first[1]), CopyOf(first[2]);
        local life = GroupOf(bare, L["CONDITION_LIFE"]);
        check(life.children[2].holds(bare) and not life.children[4].holds(bare) and not life.active(bare),
            "a switched-off row draws its dead as picked");
        Apply(life.children[2], bare);
        check(first[1].conditions == nil, "the switched-off row was left behind");
        Apply(GroupOf(remembering, L["CONDITION_LIFE"]).children[2], remembering);
        local row = first[2].conditions.units.player;
        check(row.dead == nil and row.disabled == true and row.group == 1, "the axis it remembers went with it");
    end);

    test("Shapeshift offers the forms up to the highest the constants name", function()
        local first = Load({ Spell(1, "F1", 1) });
        local copy = CopyOf(first[1]);
        local real = Constants.MAX_FORM;
        Constants.MAX_FORM = real + 1;
        local ok, group = pcall(GroupOf, copy, L["CONDITION_SHAPESHIFT"]);
        Constants.MAX_FORM = real;
        check(ok, tostring(group));
        check(#group.children == 1 + 1 + real + 2, "rows: " .. #group.children);
    end);

    test("one refresh of the conditions evaluates the copy's problems once, and each unit's row its own question", function()
        local first = Load({ Spell(1, "F1", 1, { conditions = { bonusbars = 0, ["$aardvark"] = true } }) });
        local copy = CopyOf(first[1]);
        local nodes = Build({ copy }, ROW);
        local asked = Count("ListBindingIssues");
        local narrowed = Count("GetBindingIssue");
        local issues = ActionMenuTree.IssuesOf(copy);
        local rows = 0;
        local function Walk(list)
            for _, node in ipairs(list) do
                if (node.issue) then
                    rows = rows + 1;
                    node.issue(copy, issues);
                end
                if (node.children) then
                    Walk(node.children);
                end
            end
        end
        Walk(nodes);
        asked.restore();
        narrowed.restore();
        local units = 1;
        for _, unit in ipairs(DebindPrivate.SORTED_UNIT_LIST) do
            if (unit ~= "player" and unit ~= "none") then
                units = units + 1;
            end
        end
        check(rows >= 10 + units, "only " .. rows .. " rows answer for a problem");
        check(asked.calls == 1, "ListBindingIssues ran " .. asked.calls .. " times");
        -- The shared list cannot tell one unit's problem from another's, so each unit row asks the core
        -- about its own unit (Resolved Unit and every unit but player and none): that many and no more.
        -- This is a bound and not a goal: a core that answers every unit at once makes it go red, and
        -- the bound is then lowered with the cause.
        check(narrowed.calls == units, "GetBindingIssue ran " .. narrowed.calls .. " times, not once per unit row (" .. units .. ")");
    end);

    ---------------------------------------------------------------------------
    -- Units
    ---------------------------------------------------------------------------

    local ActionText = DebindUI.ActionText;

    --- The submenu of one unit under Units, by the unit's name as the menu prints it.
    local function UnitNode(copy, name)
        return Child(GroupOf(copy, L["CONDITION_UNITS"]), name);
    end

    --- The rows of one axis block of a unit's submenu: those after its title, up to the next divider.
    local function Axis(unitNode, title)
        local rows, inside = {}, false;
        for _, node in ipairs(unitNode.children) do
            if (node.kind == "divider") then
                inside = false;
            elseif (inside) then
                rows[#rows + 1] = node;
            elseif (node.kind == "title" and node.label == title and node ~= unitNode.children[1]) then
                inside = true;
            end
        end
        return rows;
    end

    local function Unlocked(node, copies)
        return node.enabled == nil or node.enabled(copies);
    end

    test("Units opens with All off and Resolved Unit, then each unit but the reader's own and none, in the core's order", function()
        local first = Load({ Spell(1, "F1", 1) });
        local units = GroupOf(CopyOf(first[1]), L["CONDITION_UNITS"]);
        local want = { L["DISABLE_ALL"], L["RESOLVED_TARGET"] };
        for _, unit in ipairs(DebindPrivate.SORTED_UNIT_LIST) do
            if (unit ~= "player" and unit ~= "none") then
                want[#want + 1] = ActionText.UNIT_LABELS[unit].name;
            end
        end
        check(units.children[1].kind == "title", "no title");
        check(#units.children == 1 + #want, "rows: " .. #units.children);
        for i = 1, #want do
            check(units.children[i + 1].label == want[i], "row " .. i .. " is " .. tostring(units.children[i + 1].label) .. ", not " .. want[i]);
        end
    end);

    test("a unit's mode radios write the stored shape, and Off keeps what the row remembers and drops the rest", function()
        local first = Load({ Spell(1, "F1", 1) });
        local copy = CopyOf(first[1]);
        local target = ActionText.UNIT_LABELS.target.name;
        local row = UnitNode(copy, target);
        local off, exists, absent = Child(row, L["DISABLE"]), Child(row, L["CONDITION_UNIT_EXISTS"]), Child(row, L["CONDITION_UNIT_DOES_NOT_EXIST"]);
        check(off.holds(copy) and not exists.holds(copy) and not absent.holds(copy) and not row.active(copy), "an untouched action");
        Apply(exists, copy);
        check(first[1].conditions.units.target.exists == true and exists.holds(copy) and row.active(copy), "exists was not stored");
        Apply(absent, copy);
        check(first[1].conditions.units.target.exists == false and absent.holds(copy) and not exists.holds(copy), "absent was not stored as false");
        Apply(exists, copy);
        Apply(Axis(row, L["CONDITION_REACTIONS"])[1], copy, false);
        Apply(off, copy);
        local stored = first[1].conditions.units.target;
        check(stored.disabled == true and stored.exists == nil and stored.reaction ~= nil and off.holds(copy) and not row.active(copy),
            "Off did not keep the reaction it remembers");
        Apply(exists, copy);
        stored = first[1].conditions.units.target;
        check(stored.disabled == nil and stored.exists == true and stored.reaction == Constants.REACTION_ALL - Constants.REACTION_HELP,
            "turning it back on did not find the reaction still picked");
    end);

    test("Off on a unit that remembers nothing removes the row, the units table and the conditions", function()
        local first = Load({ Spell(1, "F1", 1) });
        local copy = CopyOf(first[1]);
        local row = UnitNode(copy, ActionText.UNIT_LABELS.focus.name);
        Apply(Child(row, L["CONDITION_UNIT_EXISTS"]), copy);
        Apply(Child(row, L["DISABLE"]), copy);
        check(first[1].conditions == nil, "a row that remembers nothing was left behind");
        Apply(Child(row, L["DISABLE"]), copy);
        check(first[1].conditions == nil, "Off on a unit with no row made one");
    end);

    test("the axis rows are locked until every selected action is on 'exists' for the unit", function()
        local first = Load({ Spell(1, "F1", 1), Spell(2, "F2", 1) });
        local copies = CopiesOf(first);
        local row = UnitNode(copies[1], ActionText.UNIT_LABELS.target.name);
        local boxes = Axis(row, L["CONDITION_REACTIONS"]);
        check(#boxes == 3, "boxes: " .. #boxes);
        check(not Unlocked(boxes[1], copies), "unlocked with no row");
        Apply(Child(row, L["CONDITION_UNIT_EXISTS"]), copies[1]);
        check(not Unlocked(boxes[1], copies), "unlocked with one of two on exists");
        check(Unlocked(boxes[1], { copies[1] }), "locked on the one that is");
        Apply(Child(row, L["CONDITION_UNIT_EXISTS"]), copies[2]);
        check(Unlocked(boxes[1], copies), "locked with both on exists");
        Apply(Child(row, L["CONDITION_UNIT_DOES_NOT_EXIST"]), copies[2]);
        check(not Unlocked(boxes[1], copies), "unlocked with one on absent");
        check(Child(row, L["DISABLE"]).enabled == nil and Child(row, L["CONDITION_UNIT_EXISTS"]).enabled == nil, "a mode radio is locked by the mode");
    end);

    test("a mask box stores all on as nothing, a cleared box as the rest, and none ticked as 0", function()
        local first = Load({ Spell(1, "F1", 1, { conditions = { units = { target = { exists = true } } } }) });
        local copy = CopyOf(first[1]);
        local boxes = Axis(UnitNode(copy, ActionText.UNIT_LABELS.target.name), L["CONDITION_REACTIONS"]);
        local help, harm, other = boxes[1], boxes[2], boxes[3];
        check(help.holds(copy) and harm.holds(copy) and other.holds(copy), "all boxes are not ticked with nothing stored");
        Apply(help, copy, false);
        check(first[1].conditions.units.target.reaction == Constants.REACTION_ALL - Constants.REACTION_HELP and not help.holds(copy) and harm.holds(copy),
            "unticking one did not store the other two");
        Apply(help, copy, true);
        check(first[1].conditions.units.target.reaction == nil, "all on was stored");
        Apply(help, copy, false);
        Apply(harm, copy, false);
        Apply(other, copy, false);
        check(first[1].conditions.units.target.reaction == 0, "none ticked was not stored as 0");
    end);

    test("a unit's life axis is Off, Alive or Dead and sits beside the mode, not in place of it", function()
        local first = Load({ Spell(1, "F1", 1, { conditions = { units = { mouseover = { exists = true } } } }) });
        local copy = CopyOf(first[1]);
        local rows = Axis(UnitNode(copy, ActionText.UNIT_LABELS.mouseover.name), L["CONDITION_LIFE"]);
        check(rows[1].label == L["DISABLE"] and rows[2].label == L["LIFE_ALIVE"] and rows[3].label == L["LIFE_DEAD"], "the three words");
        check(rows[1].holds(copy), "Off does not hold with no life stored");
        Apply(rows[3], copy);
        check(first[1].conditions.units.mouseover.dead == true and rows[3].holds(copy), "dead was not stored");
        Apply(rows[2], copy);
        check(first[1].conditions.units.mouseover.dead == false and rows[2].holds(copy), "alive was not stored as false");
        Apply(rows[1], copy);
        check(first[1].conditions.units.mouseover.dead == nil and first[1].conditions.units.mouseover.exists == true, "Off did not clear the axis alone");
    end);

    test("your pet is not asked a reaction or a group, and only a pointed frame is asked a kind", function()
        local first = Load({ Spell(1, "F1", 1) });
        local copy = CopyOf(first[1]);
        local function HasAxis(row, title)
            return #Axis(row, title) > 0;
        end
        local pet = UnitNode(copy, ActionText.UNIT_LABELS.pet.name);
        check(not HasAxis(pet, L["CONDITION_REACTIONS"]) and not HasAxis(pet, L["CONDITION_UNIT_GROUP"]) and HasAxis(pet, L["CONDITION_LIFE"]),
            "the pet's axes");
        local target = UnitNode(copy, ActionText.UNIT_LABELS.target.name);
        check(HasAxis(target, L["CONDITION_REACTIONS"]) and HasAxis(target, L["CONDITION_UNIT_GROUP"]) and not HasAxis(target, L["CONDITION_FRAMETYPES"]),
            "target's axes");
        check(HasAxis(UnitNode(copy, ActionText.UNIT_LABELS.unitframe.name), L["CONDITION_FRAMETYPES"])
            and HasAxis(UnitNode(copy, L["RESOLVED_TARGET"]), L["CONDITION_FRAMETYPES"]), "the pointed frame's kinds");
    end);

    test("the roles sit under the Group Frames kind and are locked with it unticked", function()
        local first = Load({ Spell(1, "F1", 1, { conditions = { units = { unitframe = { exists = true } } } }) });
        local copy = CopyOf(first[1]);
        local kinds = Axis(UnitNode(copy, ActionText.UNIT_LABELS.unitframe.name), L["CONDITION_FRAMETYPES"]);
        check(#kinds == 7, "kinds: " .. #kinds);
        local group;
        for _, kind in ipairs(kinds) do
            if (kind.label == L["FRAMETYPE_GROUP"]) then
                group = kind;
            else
                check(kind.children == nil, kind.label .. " holds roles");
            end
        end
        check(group and group.children[1].kind == "title" and group.children[1].label == L["CONDITION_ROLE"] and #group.children == 5,
            "the roles under the group frames");
        local tank = group.children[2];
        check(tank.label == L["ROLE_TANK"] and Unlocked(tank, { copy }), "the role is locked with the kind ticked");
        Apply(group, copy, false);
        check(not Unlocked(tank, { copy }), "the role is unlocked with the kind unticked");
        check(Unlocked(group, { copy }), "the kind is locked by its own roles");
        Apply(group, copy, true);
        Apply(tank, copy, false);
        check(first[1].conditions.units.unitframe.role == Constants.ROLE_ALL - Constants.ROLE_TANK, "the role was not stored");
    end);

    test("All off turns every unit's condition off, keeps what it remembers, and leaves the reader's own row alone", function()
        local first = Load({ Spell(1, "F1", 1, { conditions = { units = {
            target = { exists = true, reaction = 1 }, focus = { exists = false }, pet = { disabled = true, dead = true },
            ["@"] = { exists = true }, player = { exists = true, dead = true },
        } } }) });
        local copy = CopyOf(first[1]);
        local units = GroupOf(copy, L["CONDITION_UNITS"]);
        local allOff = Child(units, L["DISABLE_ALL"]);
        check(not allOff.holds(copy) and units.active(copy), "All off holds over conditions that stand");
        Apply(allOff, copy);
        local stored = first[1].conditions.units;
        check(stored.target.disabled == true and stored.target.exists == nil and stored.target.reaction == 1, "target lost its reaction");
        check(stored.focus == nil and stored["@"] == nil, "a row that remembers nothing stayed");
        check(stored.pet.disabled == true and stored.pet.dead == true, "a unit already off changed");
        check(stored.player.exists == true and stored.player.dead == true, "the reader's own row was touched");
        check(allOff.holds(copy) and not units.active(copy), "All off does not hold once everything is off");
    end);

    test("All off holds over an action with no unit condition, and over one where a unit is only remembered", function()
        local first = Load({ Spell(1, "F1", 1), Spell(2, "F2", 1, { conditions = { units = { target = { disabled = true, reaction = 1 } } } }) });
        for i = 1, 2 do
            local copy = CopyOf(first[i]);
            check(Child(GroupOf(copy, L["CONDITION_UNITS"]), L["DISABLE_ALL"]).holds(copy), "All off does not hold for action " .. i);
        end
    end);

    test("Resolved Unit's last box is stored in casting, locked while the row is off, and takes the casting table with it", function()
        local first = Load({ Spell(1, "F1", 1) });
        local copy = CopyOf(first[1]);
        local row = UnitNode(copy, L["RESOLVED_TARGET"]);
        local box = Child(row, L["RESOLVED_TARGET_FALLBACK"]);
        check(not box.holds(copy) and not Unlocked(box, { copy }), "the box holds or is unlocked with the row off");
        Apply(Child(row, L["CONDITION_UNIT_EXISTS"]), copy);
        check(Unlocked(box, { copy }), "the box is locked with the row on");
        Apply(box, copy, true);
        check(first[1].casting.fallbackToSelf == true and box.holds(copy), "the box was not stored");
        Apply(box, copy, false);
        check(first[1].casting == nil and not box.holds(copy), "the casting table stayed");
        check(Child(row, L["CONDITION_UNIT_DOES_NOT_EXIST"]).enabled and not Child(row, L["CONDITION_UNIT_DOES_NOT_EXIST"]).enabled({ copy }),
            "the third mode is not locked for Resolved Unit");
        check(row.tooltip and not row.tooltip[1].text:find("%%", 1), "Resolved Unit's tooltip still holds its slots");
    end);

    test("a unit's row is marked for its own problem and no other unit's, and Units for any", function()
        local first = Load({ Spell(1, "F1", 1, { conditions = { units = { target = { exists = true, reaction = 0 }, focus = { exists = true } } } }) });
        local copy = CopyOf(first[1]);
        local units = GroupOf(copy, L["CONDITION_UNITS"]);
        local issues = ActionMenuTree.IssuesOf(copy);
        local target = Child(units, ActionText.UNIT_LABELS.target.name);
        local focus = Child(units, ActionText.UNIT_LABELS.focus.name);
        check(target.issue(copy, issues) == Constants.BINDING_ISSUE_REACTIONS_NONE_SELECTED, "target is not marked: " .. tostring(target.issue(copy, issues)));
        check(focus.issue(copy, issues) == nil, "focus is marked for target's problem");
        check(units.issue(copy, issues) ~= nil, "Units is not marked");
    end);

    test("several actions: a box holds only where all hold, and one press writes every copy", function()
        local first = Load({ Spell(1, "F1", 1, { conditions = { units = { target = { exists = true, group = 3 } } } }),
            Spell(2, "F2", 1, { conditions = { units = { target = { exists = true } } } }) });
        local copies = CopiesOf(first);
        local row = UnitNode(copies[1], ActionText.UNIT_LABELS.target.name);
        local raid = Axis(row, L["CONDITION_UNIT_GROUP"])[3];
        check(not raid.holds(copies[1]) and raid.holds(copies[2]), "a group box holds alike on two different actions");
        Apply(raid, copies[1], true);
        check(first[1].conditions.units.target.group == nil and raid.holds(copies[1]), "all three on was stored");
    end);

    ---------------------------------------------------------------------------
    -- Classes/Specializations, Talents, Known Spell, Spell to Cast, Spell Rank
    ---------------------------------------------------------------------------

    --- Runs `fn` with `owner[field]` replaced, and puts it back whatever `fn` does.
    local function Stubbed(owner, field, value, fn)
        local real = owner[field];
        owner[field] = value;
        local ok, err = pcall(fn);
        owner[field] = real;
        if (not ok) then
            error(err, 0);
        end
    end

    test("Classes/Specializations is Off, then every class with its specializations under it", function()
        local first = Load({ Spell(1, "F1", 1) });
        local copy = CopyOf(first[1]);
        local specs = GroupOf(copy, L["CONDITION_SPEC"]);
        check(specs.children[2].label == L["DISABLE"], "no Off");
        local labels = {};
        for i = 3, #specs.children do
            labels[#labels + 1] = specs.children[i].label;
        end
        check(table.concat(labels, ",") == "Warrior,Paladin,Mage,Druid", "classes: " .. table.concat(labels, ","));
        local warrior = Child(specs, "Warrior");
        local names = {};
        for i, spec in ipairs(warrior.children) do
            names[i] = spec.label;
        end
        check(table.concat(names, ",") == "Arms,Fury,Protection," .. L["NO_SPECIALIZATION"], "specializations: " .. table.concat(names, ","));
        check(specs.tooltip[1].text == format(L["CONDITION_SPEC_DESC"], L["SHARED_BINDINGS"]), "the tooltip still holds its slot");
    end);

    test("a class of one specialization has no rows under it, and one of none is not offered", function()
        local first = Load({ Spell(1, "F1", 1) });
        local copy = CopyOf(first[1]);
        Stubbed(DebindPrivate, "ClassSpecCatalog", function()
            return {
                { id = 1, classFile = "WARRIOR", specs = { { id = 1491, index = 1, name = "Warrior" } } },
                { id = 4, classFile = "ROGUE", specs = {} },
            };
        end, function()
            local specs = GroupOf(copy, L["CONDITION_SPEC"]);
            check(Child(specs, "Warrior").children == nil, "a class of one has rows");
            check(#specs.children == 3, "rows: " .. #specs.children .. ", a class of none was offered");
        end);
    end);

    test("a specialization box writes its bit, the class box the whole class, and the last box off leaves the set standing", function()
        local first = Load({ Spell(1, "F1", 1) });
        local copy = CopyOf(first[1]);
        local specs = GroupOf(copy, L["CONDITION_SPEC"]);
        local warrior = Child(specs, "Warrior");
        local arms = warrior.children[1];
        check(not warrior.active(copy) and not specs.active(copy), "painted with nothing picked");
        Apply(arms, copy, true);
        check(first[1].conditions.specs[1] == Constants.SpecIndexFlag(1), "the bit was not stored");
        check(arms.holds(copy) and not warrior.holds(copy) and warrior.active(copy) and specs.active(copy), "tick and colour after one box");
        Apply(warrior, copy, true);
        check(first[1].conditions.specs[1] == DebindPrivate.ClassSpecMask(1) and warrior.holds(copy), "the whole class was not stored");
        Apply(arms, copy, false);
        check(first[1].conditions.specs[1] == DebindPrivate.ClassSpecMask(1) - Constants.SpecIndexFlag(1) and not warrior.holds(copy),
            "unticking one took more than its bit");
        Apply(warrior, copy, false);
        check(first[1].conditions.specs and next(first[1].conditions.specs) == nil and not warrior.active(copy),
            "the last box off removed the set or left the class key");
        Apply(arms, copy, true);
        Apply(arms, copy, false);
        check(first[1].conditions.specs and next(first[1].conditions.specs) == nil, "the last specialization off left a key");
        Apply(Child(specs, L["DISABLE"]), copy);
        check(first[1].conditions == nil, "Off left the set");
    end);

    test("unticking a box on an action that has no set writes nothing, and ticking one makes the set", function()
        local first = Load({ Spell(1, "F1", 1) });
        local copy = CopyOf(first[1]);
        local warrior = Child(GroupOf(copy, L["CONDITION_SPEC"]), "Warrior");
        Apply(warrior, copy, false);
        Apply(warrior.children[1], copy, false);
        check(first[1].conditions == nil, "a set of nothing picked was made by turning something off");
        Apply(warrior.children[1], copy, true);
        check(first[1].conditions.specs ~= nil, "ticking a box did not make the set");
    end);

    --- Talent sections as the client walk would hand them out, for a druid in Balance (id 102).
    local function Sections()
        return {
            { key = "class", name = "Druid", rows = { { id = 100, name = "Thick Hide" }, { id = 101, name = "Wild Growth" } } },
            { key = "spec", name = "Balance", rows = {} },
            { key = "hero", subTreeID = 23, name = "Keeper", rows = { { id = 300, name = "Dream Surge" } } },
            { key = "pvp", name = "PvP Talents", rows = {} },
        };
    end

    local function WithTalents(fn)
        Stubbed(DebindPrivate.UIDoor.Talents, "GetSectionRows", Sections, fn);
    end

    test("Talents lists each section that has a talent, the hero trees by name, and a row for each talent", function()
        local first = Load({ Spell(1, "F1", 1) });
        local copy = CopyOf(first[1]);
        WithTalents(function()
            local talents = GroupOf(copy, L["CONDITION_TALENT"]);
            check(Has(talents.children, "Druid") and Has(talents.children, format(L["CONDITION_TALENT_HERO"], "Keeper")), "the sections");
            check(not Has(talents.children, "Balance") and not Has(talents.children, "PvP Talents"), "a section with no talent stood");
            local row = Child(Child(talents, "Druid"), "Thick Hide");
            check(row.children[2].label == L["DISABLE"] and row.children[3].label == L["CONDITION_TALENT_TAKEN"]
                and row.children[4].label == L["CONDITION_TALENT_NOT_TAKEN"], "the three states");
        end);
    end);

    test("a talent row writes the taken and not taken lists of the specialization being played, and Off takes everything back", function()
        local first = Load({ Spell(1, "F1", 1, { conditions = { talents = { [103] = { taken = { 999 } } } } }) });
        local copy = CopyOf(first[1]);
        WithTalents(function()
            local talents = GroupOf(copy, L["CONDITION_TALENT"]);
            local row = Child(Child(talents, "Druid"), "Thick Hide");
            local off, taken, notTaken = row.children[2], row.children[3], row.children[4];
            check(off.holds(copy) and not taken.holds(copy) and not row.active(copy), "an untouched talent");
            Apply(taken, copy);
            check(first[1].conditions.talents[102].taken[1] == 100 and taken.holds(copy) and row.active(copy), "taken was not stored");
            Apply(Child(Child(talents, "Druid"), "Wild Growth").children[4], copy);
            check(first[1].conditions.talents[102].notTaken[1] == 101 and #first[1].conditions.talents[102].taken == 1, "not taken beside taken");
            Apply(notTaken, copy);
            check(first[1].conditions.talents[102].notTaken[2] == 100 and first[1].conditions.talents[102].taken == nil, "the talent was not moved across");
            check(notTaken.holds(copy) and not taken.holds(copy) and not off.holds(copy), "the rows do not follow the move");
            check(first[1].conditions.talents[103].taken[1] == 999, "another specialization's entry was touched");
            check(Child(talents, "Druid").active(copy) and talents.active(copy), "the section and Talents are not painted");
            Apply(off, copy);
            Apply(Child(Child(talents, "Druid"), "Wild Growth").children[2], copy);
            check(first[1].conditions.talents[102] == nil and first[1].conditions.talents[103] ~= nil, "Off left the entry or took the other one");
            check(not Child(talents, "Druid").active(copy), "the section stayed painted");
        end);
    end);

    test("a talent whose name is a locale key keeps its own name", function()
        local first = Load({ Spell(1, "F1", 1) });
        local copy = CopyOf(first[1]);
        Stubbed(DebindPrivate.UIDoor.Talents, "GetSectionRows", function()
            return { { key = "class", name = "DELETE", rows = { { id = 100, name = "DELETE" } } } };
        end, function()
            local section = Child(GroupOf(copy, L["CONDITION_TALENT"]), "DELETE");
            check(section.label == "DELETE" and section.children[2].label == "DELETE", "a name was swapped for the locale's string");
            check(section.tooltip == nil, "a locale string was taken as the tooltip of a name");
        end);
    end);

    test("a unit whose name is a locale key keeps its own name", function()
        local first = Load({ Spell(1, "F1", 1) });
        local copy = CopyOf(first[1]);
        local labels = ActionText.UNIT_LABELS.focus;
        local real = labels.name;
        labels.name = "DELETE";
        local ok, err = pcall(function()
            local row = Child(GroupOf(copy, L["CONDITION_UNITS"]), "DELETE");
            check(row.label == "DELETE" and row.tooltip == nil, "the name was taken for the locale's string");
        end);
        labels.name = real;
        check(ok, err);
    end);

    test("a talent section the client gave no name is labelled with the client's word for an unknown thing", function()
        local first = Load({ Spell(1, "F1", 1) });
        local copy = CopyOf(first[1]);
        Stubbed(DebindPrivate.UIDoor.Talents, "GetSectionRows", function()
            return { { key = "spec", rows = { { id = 100, name = "Starfire" } } } };
        end, function()
            local talents = GroupOf(copy, L["CONDITION_TALENT"]);
            check(Has(talents.children, UNKNOWNOBJECT) and not Has(talents.children, "?"), "the section is not named by the client's word");
        end);
    end);

    test("with no specialization being played there is no talent to pick, and the block for other specializations stays", function()
        local first = Load({ Spell(1, "F1", 1) });
        local copy = CopyOf(first[1]);
        WithTalents(function()
            Stubbed(DebindPrivate, "SpecIDForIndex", function() return nil; end, function()
                local talents = GroupOf(copy, L["CONDITION_TALENT"]);
                check(not Has(talents.children, "Druid"), "a talent section stood with no specialization");
                check(Has(talents.children, L["CONDITION_TALENT_NO_OTHERS"]), "the other specializations block went");
            end);
        end);
    end);

    test("a talent is read by its name as the core reads it: another id of the name is taken, and Off takes every id of it", function()
        local first = Load({ Spell(1, "F1", 1, { conditions = { talents = { [102] = { taken = { 5100, 5101 } } } } }) });
        local copy = CopyOf(first[1]);
        WithTalents(function()
            -- 5100 is the same talent under another id (a shared string, or another build); 5101 is not.
            Stubbed(DebindPrivate, "GetSpellNameAndIconID", function(id)
                return ({ [5100] = "Thick Hide", [5101] = "Wild Growth" })[id];
            end, function()
                local talents = GroupOf(copy, L["CONDITION_TALENT"]);
                local druid = Child(talents, "Druid");
                local row, other = Child(druid, "Thick Hide"), Child(druid, "Wild Growth");
                check(row.children[3].holds(copy) and not row.children[2].holds(copy) and row.active(copy), "the other id is not read as taken");
                check(other.children[3].holds(copy), "the other talent's own id is not read as taken");
                check(druid.active(copy), "the section is not painted by an id of its talent");
                Apply(row.children[2], copy);
                check(first[1].conditions.talents[102].taken[1] == 5101 and #first[1].conditions.talents[102].taken == 1,
                    "Off left an id of the talent or took another talent's");
                Apply(row.children[3], copy);
                check(#first[1].conditions.talents[102].taken == 2 and first[1].conditions.talents[102].taken[2] == 100,
                    "taken did not add the row's id");
                Apply(row.children[3], copy);
                check(#first[1].conditions.talents[102].taken == 2, "taken added a second id of a talent the list names");
            end);
        end);
    end);

    test("the last talent taken off removes the entry, the talents and the conditions", function()
        local first = Load({ Spell(1, "F1", 1) });
        local copy = CopyOf(first[1]);
        WithTalents(function()
            local row = Child(Child(GroupOf(copy, L["CONDITION_TALENT"]), "Druid"), "Thick Hide");
            Apply(row.children[3], copy);
            Apply(row.children[2], copy);
            check(first[1].conditions == nil, "something stayed behind");
        end);
    end);

    test("the talents set on other specializations are told, and Remove all takes them and keeps the one being played", function()
        local first = Load({ Spell(1, "F1", 1, { conditions = { talents = { [102] = { taken = { 100 } }, [103] = { taken = { 200 } } } } }),
            Spell(2, "F2", 1) });
        WithTalents(function()
            local with, without = CopyOf(first[1]), CopyOf(first[2]);
            local talents = GroupOf(with, L["CONDITION_TALENT"]);
            local clear = Child(talents, L["CONDITION_TALENT_CLEAR_OTHERS"]);
            check(not Has(talents.children, L["CONDITION_TALENT_NO_OTHERS"]), "None stood beside Remove all");
            local none = Child(GroupOf(without, L["CONDITION_TALENT"]), L["CONDITION_TALENT_NO_OTHERS"]);
            check(none.press == nil and none.enabled and not none.enabled({ without }), "None can be pressed");
            local writes = Count("UpdateActions");
            local ok, err = pcall(clear.press, { with });
            writes.restore();
            check(ok, "it raised: " .. tostring(err));
            check(writes.calls == 1, "UpdateActions ran " .. writes.calls .. " times");
            check(first[1].conditions.talents[102].taken[1] == 100 and first[1].conditions.talents[103] == nil, "the wrong entries went");
            local only = Load({ Spell(3, "F3", 1, { conditions = { talents = { [103] = { taken = { 200 } } } } }) });
            local copy = CopyOf(only[1]);
            Child(GroupOf(copy, L["CONDITION_TALENT"]), L["CONDITION_TALENT_CLEAR_OTHERS"]).press({ copy });
            check(only[1].conditions == nil, "the last entry left the conditions behind");
        end);
    end);

    --- The names the stubbed client gives the spells of the Known tests.
    local SPELL_NAMES = { [774] = "Rejuvenation", [155777] = "Germination", [8936] = "Regrowth" };

    local function WithSpellbook(fn)
        Stubbed(DebindPrivate, "GetSpellNameAndIconID", function(spell) return SPELL_NAMES[spell]; end, function()
            Stubbed(DebindPrivate, "ResolveBaseSpell", function(value) return value; end, function()
                Stubbed(DebindPrivate.UIDoor.Spells, "GetFamilies", function()
                    return { [774] = { 774, 155777 } };
                end, fn);
            end);
        end);
    end

    local function KnownLabels(group)
        local labels = {};
        for i = 3, #group.children do
            labels[#labels + 1] = group.children[i].label;
        end
        return table.concat(labels, ",");
    end

    test("Known Spell stands over a spell only, one at a time, and lists its family and its own spell", function()
        local first = Load({ Spell(774, "F1", 1), { type = Constants.ITEM, value = 5, key = "F2", seq = 1 }, Spell(8936, "F3", 1) });
        WithSpellbook(function()
            local spell, item = CopyOf(first[1]), CopyOf(first[2]);
            check(not Has(Build({ item }, ROW), L["CONDITION_KNOWN"]), "Known stood over an item");
            local group = GroupOf(spell, L["CONDITION_KNOWN"]);
            check(group.children[2].label == L["DISABLE"], "no Off");
            check(KnownLabels(group) == "Rejuvenation,Germination", "rows: " .. KnownLabels(group));
            local outside = GroupOf(CopyOf(first[3]), L["CONDITION_KNOWN"]);
            check(KnownLabels(outside) == "Regrowth", "a spell outside the walk has no row of its own: " .. KnownLabels(outside));
            local both = Build({ spell, CopyOf(first[3]) }, ROW);
            local locked = Node(both, L["CONDITION_KNOWN"]);
            check(locked.blocked == L["MENU_BLOCKED_ONLY_ONE"] and locked.children == nil, "two spells are not locked to one");
            local mixed = Build({ spell, item }, ROW);
            check(Node(mixed, L["CONDITION_KNOWN"]).blocked, "a spell beside an item is not locked to one");
        end);
    end);

    test("Known Spell writes the name, keeps what is stored as the first row, and shows the true that asks about the action's spell", function()
        local first = Load({ Spell(774, "F1", 1, { conditions = { known = "Regrowth" } }), Spell(774, "F2", 1, { conditions = { known = true } }) });
        WithSpellbook(function()
            local named, asking = CopyOf(first[1]), CopyOf(first[2]);
            local group = GroupOf(named, L["CONDITION_KNOWN"]);
            check(KnownLabels(group) == "Regrowth,Rejuvenation,Germination", "rows: " .. KnownLabels(group));
            check(group.children[3].holds(named) and group.active(named), "the stored name does not hold");
            Apply(group.children[5], named);
            check(first[1].conditions.known == "Germination", "the name was not stored");
            Apply(group.children[2], named);
            check(first[1].conditions == nil and group.children[2].holds(named), "Off left the condition");
            local byId = Load({ Spell(774, "F3", 1, { conditions = { known = 774 } }) });
            local idCopy = CopyOf(byId[1]);
            local ided = GroupOf(idCopy, L["CONDITION_KNOWN"]);
            check(KnownLabels(ided) == "774,Rejuvenation,Germination", "an id is not told from the name of the same spell: " .. KnownLabels(ided));
            check(ided.children[3].holds(idCopy) and not ided.children[4].holds(idCopy), "the id row does not hold alone");
            local marked = Load({ Spell(774, "F4", 1, { conditions = { known = "|cffff0000x" } }) });
            local markedCopy = CopyOf(marked[1]);
            local text = GroupOf(markedCopy, L["CONDITION_KNOWN"]);
            check(KnownLabels(text) == "||cffff0000x,Rejuvenation,Germination" and text.children[3].holds(markedCopy),
                "a name out of a shared string is markup, or its row does not hold: " .. KnownLabels(text));
            local yes = GroupOf(asking, L["CONDITION_KNOWN"]);
            check(KnownLabels(yes) == L["CONDITION_KNOWN_YES"] .. ",Rejuvenation,Germination" and yes.children[3].holds(asking),
                "the true is not told: " .. KnownLabels(yes));
        end);
    end);

    test("Spell to Cast stands over the spec-resolved types, writes them alone, and a plain action holds both rows", function()
        local first = Load({ { type = Constants.RESURRECT, key = "F1", seq = 1 }, Spell(774, "F2", 1) });
        local rez, plain = CopyOf(first[1]), CopyOf(first[2]);
        check(not Has(Build({ plain }, ROW), L["CONDITION_SPELL_TO_CAST"]), "Spell to Cast stood over a spell");
        local both = { rez, plain };
        local group = Node(Build(both, ROW), L["CONDITION_SPELL_TO_CAST"]);
        local off, yes = group.children[2], group.children[3];
        check(off.label == L["DISABLE"] and yes.label == L["CONDITION_SPELL_TO_CAST_YES"] and yes.tooltip, "the two rows");
        check(off.holds(rez) and not yes.holds(rez) and off.holds(plain) and yes.holds(plain) and not group.active(rez), "an untouched pair");
        Apply(yes, rez);
        yes.apply(plain);
        DebindPrivate.UIDoor.UpdateActions({ plain });
        check(first[1].skipWhenUnusable == true and first[2].skipWhenUnusable == nil, "written to the wrong action");
        check(yes.holds(rez) and not off.holds(rez) and group.active(rez), "the row does not follow");
        Apply(off, rez);
        check(first[1].skipWhenUnusable == nil, "Off left the value");
    end);

    local function WithRanks(ranks, fn)
        Stubbed(DebindPrivate.UIDoor.Client, "SPELLS_HAVE_RANKS", true, function()
            Stubbed(DebindPrivate.UIDoor.Client, "SpellRanks", function() return ranks(); end, fn);
        end);
    end

    test("Spell Rank stands only where spells have ranks, over a spell, one at a time", function()
        local first = Load({ Spell(774, "F1", 1), Spell(8936, "F2", 1), { type = Constants.ITEM, value = 5, key = "F3", seq = 1 } });
        local spell, other, item = CopyOf(first[1]), CopyOf(first[2]), CopyOf(first[3]);
        check(not Has(Build({ spell }, ROW), L["SPELL_RANK"]), "Spell Rank stood on a client without ranks");
        WithRanks(function() return {}; end, function()
            check(Has(Build({ spell }, ROW), L["SPELL_RANK"]), "Spell Rank did not stand");
            check(not Has(Build({ item }, ROW), L["SPELL_RANK"]), "Spell Rank stood over an item");
            local locked = Node(Build({ spell, other }, ROW), L["SPELL_RANK"]);
            check(locked.blocked == L["MENU_BLOCKED_ONLY_ONE"] and locked.children == nil, "two spells are not locked to one");
        end);
    end);

    test("a rank the client has no text for is named by its id, not left blank", function()
        local first = Load({ Spell(774, "F1", 1) });
        WithRanks(function() return { { id = 11, subtext = "" }, { id = 12 } }; end, function()
            local group = GroupOf(CopyOf(first[1]), L["SPELL_RANK"]);
            check(group.children[3].label == "11" and group.children[4].label == "12",
                "labels: " .. tostring(group.children[3].label) .. ", " .. tostring(group.children[4].label));
        end);
    end);

    test("Spell Rank lists Highest Rank and the book's ranks, keeps a rank held that the book lacks, and writes the id", function()
        local first = Load({ Spell(774, "F1", 1), Spell(774, "F2", 1, { pinnedSpell = 99 }) });
        WithRanks(function() return { { id = 1, subtext = "Rank 1" }, { id = 2, subtext = "Rank 2" } }; end, function()
            local free, held = CopyOf(first[1]), CopyOf(first[2]);
            local group = GroupOf(free, L["SPELL_RANK"]);
            local labels = {};
            for i = 2, #group.children do
                labels[#labels + 1] = group.children[i].label;
            end
            check(table.concat(labels, ",") == L["SPELL_RANK_HIGHEST"] .. ",Rank 1,Rank 2", "rows: " .. table.concat(labels, ","));
            check(group.children[2].holds(free) and not group.active(free), "Highest Rank does not hold with nothing pinned");
            Apply(group.children[4], free);
            check(first[1].pinnedSpell == 2 and group.children[4].holds(free) and group.active(free), "the rank was not stored");
            Apply(group.children[2], free);
            check(first[1].pinnedSpell == nil, "Highest Rank left the pin");
            local heldGroup = GroupOf(held, L["SPELL_RANK"]);
            check(#heldGroup.children == 5 and heldGroup.children[5].holds(held) and heldGroup.children[5].label == tostring(99),
                "the held rank is not a row");
        end);
    end);

    -- The text comes with a share code or a Clique binding, so somebody else wrote it.
    test("a rank held as text is drawn as text and held as it is stored", function()
        local first = Load({ Spell(774, "F1", 1, { pinnedSpell = "|cffff0000Rank 9|r" }) });
        WithRanks(function() return {}; end, function()
            local held = CopyOf(first[1]);
            local row = GroupOf(held, L["SPELL_RANK"]).children[3];
            check(row.label == "||cffff0000Rank 9||r", "drawn as " .. tostring(row.label));
            check(row.holds(held), "the row does not hold the stored text");
        end);
    end);

    ---------------------------------------------------------------------------
    -- Target, Cast Options, Resurrect Options
    ---------------------------------------------------------------------------

    --- The labels of a node's rows other than its title and dividers, as a set.
    local function RowSet(node)
        local set = {};
        for _, child in ipairs(node.children) do
            if (child.kind ~= "title" and child.kind ~= "divider") then
                set[child.label] = true;
            end
        end
        return set;
    end

    test("Target is Off, then each unit the action can be sent to, in the units' order and by their names", function()
        local first = Load({ Spell(1, "F1", 1) });
        local target = GroupOf(CopyOf(first[1]), L["TARGET_UNIT"]);
        check(target.kind == "submenu" and target.children[1].kind == "title" and target.children[1].label == L["TARGET_UNIT"], "the title");
        check(target.children[2].label == L["UNIT_DISABLE"], "Off is not first");
        local got, want = {}, {};
        -- The units end at the divider the help pages stand under.
        for i = 3, #target.children do
            if (target.children[i].kind == "divider") then
                break;
            end
            got[#got + 1] = target.children[i].label;
        end
        for _, unit in ipairs(DebindPrivate.SORTED_UNIT_LIST) do
            want[#want + 1] = ActionText.UNIT_LABELS[unit].name;
        end
        check(table.concat(got, ",") == table.concat(want, ","), "units: " .. table.concat(got, ","));
    end);

    test("a unit row stores the unit, Off takes it back, and the row is blue while a unit is picked", function()
        local first = Load({ Spell(1, "F1", 1) });
        local copy = CopyOf(first[1]);
        local target = GroupOf(copy, L["TARGET_UNIT"]);
        local off, focus = target.children[2], Node(target.children, ActionText.UNIT_LABELS.focus.name);
        check(off.holds(copy) and not focus.holds(copy) and not target.active(copy), "an untouched action");
        Apply(focus, copy);
        check(first[1].unit == "focus" and focus.holds(copy) and not off.holds(copy) and target.active(copy), "the unit was not stored");
        Apply(off, copy);
        check(first[1].unit == nil and off.holds(copy) and not target.active(copy), "Off left the unit");
    end);

    test("every unit row says the target is fixed, a role unit with its own line first, and the group explains itself with the words filled in", function()
        local first = Load({ Spell(1, "F1", 1) });
        local target = GroupOf(CopyOf(first[1]), L["TARGET_UNIT"]);
        check(target.tooltip and not target.tooltip[1].text:find("%", 1, true), "the group's tooltip still holds its slots");
        local plain = Node(target.children, ActionText.UNIT_LABELS.focus.name).tooltip[1].text;
        check(not plain:find("%", 1, true) and plain:find(L["UNIT_DISABLE"], 1, true), "the unit row's sentence");
        local role = Node(target.children, ActionText.UNIT_LABELS.tank.name).tooltip[1].text;
        check(role:sub(1, #L["UNIT_ROLE_DESC"]) == L["UNIT_ROLE_DESC"] and role:find(plain, 1, true), "the role unit's own line is not ahead of the shared one");
    end);

    test("a unit the type refuses is not offered, and an action that has to aim at something has no Off", function()
        local first = Load({ { type = Constants.TARGET, key = "F1", seq = 1 }, { type = Constants.FOCUS, key = "F2", seq = 1 },
            { type = Constants.TOGGLEMENU, key = "F3", seq = 1 }, Spell(1, "F4", 1) });
        local names = ActionText.UNIT_LABELS;
        local function Offered(...)
            local copies = {};
            for _, index in ipairs({ ... }) do
                copies[#copies + 1] = CopyOf(first[index]);
            end
            return RowSet(Node(Build(copies, ROW), L["TARGET_UNIT"]));
        end
        local aTarget = Offered(1);
        check(not aTarget[L["UNIT_DISABLE"]] and not aTarget[names.target.name] and not aTarget[names.none.name] and aTarget[names.focus.name],
            "a Target action");
        local aFocus = Offered(2);
        check(not aFocus[L["UNIT_DISABLE"]] and not aFocus[names.focus.name] and not aFocus[names.none.name] and aFocus[names.target.name],
            "a Focus action");
        local aMenu = Offered(3);
        check(not aMenu[L["UNIT_DISABLE"]] and not aMenu[names.mouseover.name] and not aMenu[names.none.name] and aMenu[names.target.name],
            "a Toggle Menu action");
        local mixed = Offered(1, 4);
        check(not mixed[L["UNIT_DISABLE"]] and not mixed[names.target.name] and mixed[names.focus.name], "a Target action and a spell");
        local spell = Offered(4);
        check(spell[L["UNIT_DISABLE"]] and spell[names.target.name] and spell[names.focus.name] and spell[names.none.name], "a spell");
    end);

    test("Target stands locked when only some of the selection takes a unit, and does not stand when none does", function()
        local first = Load({ Spell(1, "F1", 1), { type = Constants.MACRO, value = "m", key = "F2", seq = 1 } });
        local spell, macro = CopyOf(first[1]), CopyOf(first[2]);
        check(not Has(Build({ macro }, ROW), L["TARGET_UNIT"]), "Target stood over an action that takes no unit");
        local some = Node(Build({ spell, macro }, ROW), L["TARGET_UNIT"]);
        check(some.kind == "button" and some.blocked == L["MENU_BLOCKED_SOME_CANNOT"] and some.children == nil and some.press == nil,
            "the lock over some");
        check(not Has(Build({ spell }, { kind = "header", list = "keyList", key = "F1" }), L["TARGET_UNIT"]), "Target stood on a heading");
    end);

    --- The Cast Options node over `copies`, and the rows under it by label.
    local function CastOptions(copies)
        return Node(Build(copies, ROW), L["CASTING"]);
    end

    test("Cast Options stands over every action and holds the two cast keys, Hover Cast, Normal Cast and the four automatics, in that order", function()
        local first = Load({ { type = Constants.MACRO, value = "m", key = "F1", seq = 1 } });
        local casting = CastOptions({ CopyOf(first[1]) });
        check(casting.kind == "submenu" and casting.tooltip and casting.tooltip[1].text == L["CASTING_DESC"], "the group");
        local got = {};
        for i = 2, #casting.children do
            got[#got + 1] = casting.children[i].kind .. ":" .. tostring(casting.children[i].label);
        end
        local want = { "submenu:" .. AUTO_SELF_CAST_KEY_TEXT, "submenu:" .. FOCUS_CAST_KEY_TEXT, "submenu:" .. L["POINTED_UNIT_CAST"],
            "checkbox:" .. L["CASTING_NORMAL"], "divider:nil" };
        for _, row in ipairs(DebindPrivate.CAST_AUTOMATIC_ROWS) do
            want[#want + 1] = "submenu:" .. ActionText.CastAutomaticLabel(row);
        end
        want[#want + 1] = "divider:nil";
        want[#want + 1] = "button:" .. DebindUI.Help.TitleOf("cast-options");
        want[#want + 1] = "button:" .. DebindUI.Help.TitleOf("targeting");
        check(table.concat(got, ", ") == table.concat(want, ", "), "rows: " .. table.concat(got, ", "));
    end);

    test("a cast key row is Skip, Cast on yourself, Cast as usual, and the default is stored as nothing", function()
        local first = Load({ Spell(1, "F1", 1) });
        local copy = CopyOf(first[1]);
        local self = Child(CastOptions({ copy }), AUTO_SELF_CAST_KEY_TEXT);
        local skip, cast, usual = Child(self, L["CASTING_SKIP"]), Child(self, L["CASTING_SELF_CAST"]), Child(self, L["CASTING_AS_USUAL"]);
        check(cast.holds(copy) and not skip.holds(copy) and not usual.holds(copy) and not self.active(copy), "an untouched action");
        Apply(skip, copy);
        check(first[1].casting.selfCastKey == "skip" and skip.holds(copy) and self.active(copy), "skip was not stored");
        Apply(usual, copy);
        check(first[1].casting.selfCastKey == "usual" and usual.holds(copy), "usual was not stored");
        Apply(cast, copy);
        check(first[1].casting == nil and cast.holds(copy) and not self.active(copy), "the default left something behind");
        local focus = Child(CastOptions({ copy }), FOCUS_CAST_KEY_TEXT);
        Apply(Child(focus, L["CASTING_SKIP"]), copy);
        check(first[1].casting.focusCastKey == "skip" and first[1].casting.selfCastKey == nil, "the focus key wrote the wrong field");
    end);

    test("the rows that send an action to a unit say a unit of its own wins and that some actions never use one, and Skip says neither", function()
        local first = Load({ Spell(1, "F1", 1) });
        local casting = CastOptions({ CopyOf(first[1]) });
        local unused = format(L["CAST_KEY_UNIT_UNUSED"], L["TYPE_SETCUSTOM"]);
        local function Ends(text, note)
            return text:sub(-#note) == note;
        end
        for _, row in ipairs({ Child(casting, AUTO_SELF_CAST_KEY_TEXT), Child(casting, FOCUS_CAST_KEY_TEXT), Child(casting, L["POINTED_UNIT_CAST"]) }) do
            check(Ends(row.tooltip[1].text, unused), row.label .. ": the row does not say some actions never use the unit");
            check(Ends(Child(row, L["CASTING_AS_USUAL"]).tooltip[1].text, L["CAST_KEY_TARGET_PICKED"]), row.label .. ": Cast as usual");
            check(not Child(row, L["CASTING_SKIP"]).tooltip[1].text:find(L["CAST_KEY_TARGET_PICKED"], 1, true), row.label .. ": Skip says it");
        end
        check(Ends(Child(Child(casting, AUTO_SELF_CAST_KEY_TEXT), L["CASTING_SELF_CAST"]).tooltip[1].text, L["CAST_KEY_TARGET_PICKED"]), "Cast on yourself");
        check(Ends(Child(Child(casting, FOCUS_CAST_KEY_TEXT), L["CASTING_FOCUS_CAST"]).tooltip[1].text, L["CAST_KEY_TARGET_PICKED"]), "Cast on your focus");
        check(Ends(Child(Child(casting, L["POINTED_UNIT_CAST"]), L["CASTING_POINTED_CAST"]).tooltip[1].text, L["CAST_KEY_TARGET_PICKED"]), "Cast on the unit you point at");
    end);

    test("a cast key the account has turned off is a locked row with the reason, and the other key is not", function()
        local first = Load({ Spell(1, "F1", 1) });
        local copy = CopyOf(first[1]);
        Stubbed(DebindPrivate, "Options", { selfCast = false }, function()
            local casting = CastOptions({ copy });
            local self, focus = Child(casting, AUTO_SELF_CAST_KEY_TEXT), Child(casting, FOCUS_CAST_KEY_TEXT);
            check(self.blocked == L["CAST_KEY_OFF_ACCOUNT_WIDE"] and self.children == nil and self.press == nil, "the locked row");
            check(focus.blocked == nil and focus.children, "the other key was locked with it");
        end);
    end);

    test("Hover Cast is Skip, Cast on the unit you point at, Cast as usual (stored as nothing), then the mode", function()
        local first = Load({ Spell(1, "F1", 1) });
        local copy = CopyOf(first[1]);
        local hover = Child(CastOptions({ copy }), L["POINTED_UNIT_CAST"]);
        local skip, cast, usual = Child(hover, L["CASTING_SKIP"]), Child(hover, L["CASTING_POINTED_CAST"]), Child(hover, L["CASTING_AS_USUAL"]);
        check(usual.holds(copy) and not cast.holds(copy) and not skip.holds(copy) and not hover.active(copy), "an untouched action");
        Apply(cast, copy);
        check(first[1].casting.hoverCast == "cast" and cast.holds(copy) and hover.active(copy), "cast was not stored");
        Apply(skip, copy);
        check(first[1].casting.hoverCast == "skip" and skip.holds(copy), "skip was not stored");
        Apply(usual, copy);
        check(first[1].casting == nil and usual.holds(copy) and not hover.active(copy), "usual was stored");

        local account, frames, mouseover = Child(hover, L["CASTING_HOVER_ACCOUNT"]), Child(hover, L["POINTED_UNIT_CAST_FRAMES"]),
            Child(hover, L["POINTED_UNIT_CAST_MOUSEOVER"]);
        check(account.holds(copy) and not frames.holds(copy) and not mouseover.holds(copy), "the mode of an untouched action");
        Apply(mouseover, copy);
        check(first[1].casting.hoverCastMode == "mouseover" and mouseover.holds(copy) and hover.active(copy), "the mode was not stored");
        Apply(account, copy);
        check(first[1].casting == nil and account.holds(copy), "the account's mode left something behind");
    end);

    test("the account row of Hover Cast's mode names the mode that is set in the settings", function()
        local first = Load({ Spell(1, "F1", 1) });
        local copy = CopyOf(first[1]);
        for _, case in ipairs({ { mode = "mouseover", key = "POINTED_UNIT_CAST_MOUSEOVER" }, { mode = nil, key = "POINTED_UNIT_CAST_FRAMES" } }) do
            Stubbed(DebindPrivate, "Options", { hoverCastMode = case.mode }, function()
                local account = Child(Child(CastOptions({ copy }), L["POINTED_UNIT_CAST"]), L["CASTING_HOVER_ACCOUNT"]);
                check(account.tooltip[1].text == format(L["CASTING_HOVER_ACCOUNT_DESC"], L[case.key]), "the tooltip for " .. tostring(case.mode));
            end);
        end
    end);

    test("Hover Cast is locked when every action is on the bare left or right click, and open when one is not", function()
        local first = Load({ Spell(1, "BUTTON1", 1), Spell(2, "BUTTON2", 1), Spell(3, "F1", 1) });
        local bare = CastOptions({ CopyOf(first[1]), CopyOf(first[2]) });
        local locked = Child(bare, L["POINTED_UNIT_CAST"]);
        check(locked.blocked == L["CASTING_HOVER_BARE_CLICK"] and locked.children == nil, "the bare clicks");
        local mixed = Child(CastOptions({ CopyOf(first[1]), CopyOf(first[3]) }), L["POINTED_UNIT_CAST"]);
        check(mixed.blocked == nil and mixed.children, "a mixed selection");
    end);

    test("Normal Cast is ticked unless it is stored off, writes false for off and nothing for on, and is blue when off", function()
        local first = Load({ Spell(1, "F1", 1) });
        local copy = CopyOf(first[1]);
        local normal = Child(CastOptions({ copy }), L["CASTING_NORMAL"]);
        check(normal.holds(copy) and not normal.active(copy), "an untouched action");
        Apply(normal, copy, false);
        check(first[1].casting.normalCast == false and not normal.holds(copy) and normal.active(copy), "off was not stored as false");
        Apply(normal, copy, true);
        check(first[1].casting == nil and normal.holds(copy), "on left something behind");
    end);

    test("an automatic is the game's setting, On or Off: the game's setting is stored as nothing and Off as false", function()
        local first = Load({ Spell(1, "F1", 1) });
        local copy = CopyOf(first[1]);
        local row = Child(CastOptions({ copy }), ActionText.CastAutomaticLabel("autoDismount"));
        local game, on, off = Child(row, L["AUTOMATIC_GAME_SETTING"]), Child(row, L["AUTOMATIC_ON"]), Child(row, L["AUTOMATIC_OFF"]);
        check(game.holds(copy) and not on.holds(copy) and not off.holds(copy) and not row.active(copy), "an untouched action");
        Apply(off, copy);
        check(first[1].casting.autoDismount == false and off.holds(copy) and row.active(copy), "Off was not stored as false");
        Apply(on, copy);
        check(first[1].casting.autoDismount == true and on.holds(copy), "On was not stored");
        Apply(game, copy);
        check(first[1].casting == nil and game.holds(copy), "the game's setting left something behind");
    end);

    test("an automatic says what the game is set to now, under a blank line, and its first row says it in its own sentence", function()
        local first = Load({ Spell(1, "F1", 1) });
        local copy = CopyOf(first[1]);
        local world = require("wow_shim").world;
        for _, case in ipairs({ { cvar = 1, word = "AUTOMATIC_ON" }, { cvar = nil, word = "AUTOMATIC_OFF" } }) do
            world.cvars.autoSelfCast = case.cvar;
            local row = Child(CastOptions({ copy }), ActionText.CastAutomaticLabel("autoSelfCast"));
            local lines = row.tooltip;
            check(lines[1].kind == "instruction" and lines[1].text == format(L["AUTOMATIC_ROW_DESC"], L["AUTOMATIC_ON"], L["AUTOMATIC_OFF"]),
                "the explanation");
            check(lines[2].kind == "blank" and lines[3].text == format(L["AUTOMATIC_GAME_VALUE"], L[case.word]), "the game's value: " .. tostring(lines[3] and lines[3].text));
            check(Child(row, L["AUTOMATIC_GAME_SETTING"]).tooltip[1].text == format(L["AUTOMATIC_GAME_SETTING_DESC"], L[case.word]), "the first row's sentence");
        end
        world.cvars.autoSelfCast = nil;
    end);

    test("Cast Options is blue for any value of its own, and not for the Resolved Unit box that is stored beside them", function()
        local first = Load({ Spell(1, "F1", 1, { casting = { fallbackToSelf = true } }), Spell(2, "F2", 1, { casting = { normalCast = false } }) });
        local plain, set = CopyOf(first[1]), CopyOf(first[2]);
        local group = CastOptions({ plain });
        check(not group.active(plain) and group.active(set), "the colour");
    end);

    test("a radio of the cast keys reads each action by itself over a mixed selection", function()
        local first = Load({ Spell(1, "F1", 1, { casting = { selfCastKey = "skip" } }), Spell(2, "F2", 1) });
        local copies = CopiesOf(first);
        local skip = Child(Child(CastOptions(copies), AUTO_SELF_CAST_KEY_TEXT), L["CASTING_SKIP"]);
        check(skip.holds(copies[1]) and not skip.holds(copies[2]), "the radio holds alike on two different actions");
    end);

    --- Both of a resurrection's spells, the way a client that has them answers.
    local function WithRezSpells(answer, fn)
        Stubbed(DebindPrivate.UIDoor.SpecSpells, "AnySpecHas", answer, fn);
    end

    test("Resurrect Options stands over a resurrection, with the switches whose spell the data has, and not otherwise", function()
        local first = Load({ { type = Constants.RESURRECT, key = "F1", seq = 1 }, Spell(774, "F2", 1) });
        local rez, plain = CopyOf(first[1]), CopyOf(first[2]);
        WithRezSpells(function() return true; end, function()
            check(not Has(Build({ plain }, ROW), L["RESURRECT_OPTIONS"]), "it stood over a spell");
            local group = Node(Build({ rez, plain }, ROW), L["RESURRECT_OPTIONS"]);
            check(group.children[2].label == L["REZ_NO_TARGET_MASS"] and group.children[3].label == L["REZ_BATTLE_OUT_OF_COMBAT"]
                and #group.children == 3, "the two switches");
            check(group.children[2].tooltip[1].text == L["REZ_NO_TARGET_MASS_DESC"], "the explanation");
        end);
        WithRezSpells(function(field) return field == "rezBattle"; end, function()
            local group = Node(Build({ rez }, ROW), L["RESURRECT_OPTIONS"]);
            check(#group.children == 2 and group.children[2].label == L["REZ_BATTLE_OUT_OF_COMBAT"], "only the battle switch");
        end);
        WithRezSpells(function() return false; end, function()
            check(not Has(Build({ rez }, ROW), L["RESURRECT_OPTIONS"]), "a row stood with no spell to switch");
        end);
    end);

    test("the resurrection switches store the opposite of their default, write the resurrections alone, and a spell holds both", function()
        local first = Load({ { type = Constants.RESURRECT, key = "F1", seq = 1 }, Spell(774, "F2", 1) });
        local rez, plain = CopyOf(first[1]), CopyOf(first[2]);
        WithRezSpells(function() return true; end, function()
            local group = Node(Build({ rez, plain }, ROW), L["RESURRECT_OPTIONS"]);
            local mass, battle = group.children[2], group.children[3];
            check(mass.holds(rez) and not battle.holds(rez) and mass.holds(plain) and battle.holds(plain) and not group.active(rez), "an untouched pair");
            Apply(mass, rez, false);
            check(first[1].noTargetMassRez == false and not mass.holds(rez) and group.active(rez), "mass off was not stored as false");
            Apply(mass, rez, true);
            check(first[1].noTargetMassRez == nil and mass.holds(rez) and not group.active(rez), "mass on left a value");
            Apply(battle, rez, true);
            check(first[1].battleRezOutOfCombat == true and battle.holds(rez) and group.active(rez), "battle on was not stored");
            Apply(battle, rez, false);
            check(first[1].battleRezOutOfCombat == nil, "battle off left a value");
            battle.apply(plain, true);
            DebindPrivate.UIDoor.UpdateActions({ plain });
            check(first[2].battleRezOutOfCombat == nil, "a spell was written");
        end);
    end);

    ---------------------------------------------------------------------------
    -- Switch: which switch an on/off/toggle action works, and what it does to it
    ---------------------------------------------------------------------------

    local function SwitchAction(actionType, value, key, seq, extra)
        local action = { type = actionType, value = value, key = key, seq = seq };
        for field, v in pairs(extra or {}) do
            action[field] = v;
        end
        return action;
    end

    local ENTRY = L["TYPE_SETSWITCH"];

    --- What a row that writes a new entry does when it is pressed: the node's `press` over `copies`, as the
    --- drawing layer calls it. A radio that carries a `press` has no `apply`.
    local function Press(node, copies)
        check(node.apply == nil and node.press, "the row does not write through press");
        return node.press(copies);
    end

    test("Switch stands over on/off/toggle actions, locked when only some of the selection is one, and not on a heading", function()
        local first = Load({ SwitchAction(Constants.SETSWITCH_ON, "$a", "F1", 1), Spell(1, "F2", 1) });
        local on, spell = CopyOf(first[1]), CopyOf(first[2]);
        check(not Has(Build({ spell }, ROW), ENTRY), "Switch stood over a spell");
        local group = Node(Build({ on }, ROW), ENTRY);
        check(group.kind == "submenu" and group.tooltip[1].text == L["TYPE_SETSWITCH_ROW_DESC"], "the group");
        local some = Node(Build({ on, spell }, ROW), ENTRY);
        check(some.kind == "button" and some.blocked == L["MENU_BLOCKED_SOME_CANNOT"] and some.children == nil, "the lock over some");
        check(not Has(Build({ on }, { kind = "header", list = "keyList", key = "F1" }), ENTRY), "Switch stood on a heading");
    end);

    test("Switch stands first in the menu, ahead of Unbind", function()
        local first = Load({ SwitchAction(Constants.SETSWITCH_ON, "$a", "F1", 1) });
        local got = Shape(Build({ CopyOf(first[1]) }, ROW));
        local at = {};
        for i, row in ipairs(got) do
            at[row] = i;
        end
        check(at["submenu:" .. ENTRY] and at["button:" .. L["UNBIND"]] and at["submenu:" .. ENTRY] < at["button:" .. L["UNBIND"]],
            "rows: " .. table.concat(got, ", "));
    end);

    test("Switch lists the switches that exist and the undefined ones an action names, New Switch, then the three verbs", function()
        local first = Load({ SwitchAction(Constants.SETSWITCH_ON, "$aardvark", "F1", 1) });
        check(DebindPrivate.CreateSwitch("$beta"), "setup");
        check(DebindPrivate.CreateSwitch("$alpha"), "setup");
        local group = Node(Build({ CopyOf(first[1]) }, ROW), ENTRY);
        local got = {};
        for i = 2, #group.children do
            got[#got + 1] = group.children[i].kind .. ":" .. tostring(group.children[i].label);
        end
        local want = { "radio:$aardvark", "radio:$alpha", "radio:$beta", "button:" .. L["SWITCH_CREATE"], "divider:nil",
            "title:" .. L["SWITCH_ACTION_TITLE"], "radio:" .. L["SWITCH_ACTION_ON"], "radio:" .. L["SWITCH_ACTION_OFF"],
            "radio:" .. L["SWITCH_ACTION_TOGGLE"] };
        check(table.concat(got, ", ") == table.concat(want, ", "), "rows: " .. table.concat(got, ", "));
        local undefined = Child(group, "$aardvark");
        check(undefined.tooltip and undefined.tooltip[1].kind == "colored"
            and undefined.tooltip[1].text == ActionText.IssueSentence(Constants.BINDING_ISSUE_UNDEFINED_SWITCH, "$aardvark"),
            "the undefined switch does not say so");
        check(Child(group, "$alpha").tooltip == nil, "a defined switch carries a problem line");
    end);

    -- A value a shared string brought need not look like a switch's name, and it is still what the action
    -- names: with no row the menu could not show it or move the action off it.
    test("a name an action holds stays a row whatever it looks like", function()
        local first = Load({ SwitchAction(Constants.SETSWITCH_ON, "burst", "F1", 1) });
        local group = Node(Build({ CopyOf(first[1]) }, ROW), ENTRY);
        check(Has(group.children, "burst"), "the name is not a row");
        check(Child(group, "burst").holds(CopyOf(first[1])), "the row is not the one held");
    end);

    --- A shared string can put any text behind the `$`. **Only the label is made safe to draw**: what a press
    --- finds, writes or compares is the name the action holds.
    test("a switch's name is text on every row that names it, and the row still stands for the name the action holds", function()
        local raw, plain = "$|cffff0000x|r", "$||cffff0000x||r";
        local first = Load({
            Spell(1, "F1", 1, { conditions = { [raw] = true } }),
            SwitchAction(Constants.SETSWITCH_ON, raw, "F2", 1),
            SwitchAction(Constants.SETSWITCH_ON, "$other", "F3", 1),
        });
        local copies = CopiesOf(first);

        local nodes = Build({ copies[1] }, ROW);
        local find = Node(nodes, format(L["SWITCH_FIND_IN_STORAGE"], plain, L["STORAGE_TITLE"]));
        check(find.findSwitch == raw, "the way to Storage looks for " .. tostring(find.findSwitch));
        local condition = Child(Node(nodes, L["CONDITION_SWITCHES"]), plain);
        check(condition.children[1].kind == "title" and condition.children[1].label == plain,
            "the submenu is headed " .. tostring(condition.children[1].label));
        check(condition.children[3].holds(copies[1]) and not condition.children[4].holds(copies[1]), "its rows read another name");

        local row = Child(Node(Build({ copies[2] }, ROW), ENTRY), plain);
        check(row.holds(copies[2]) and not row.holds(copies[3]), "the picker's row is not the one held");
        check(row.tooltip[1].text == format(L["BINDING_ERROR_UNDEFINED_SWITCH"], plain), "its problem reads " .. row.tooltip[1].text);
        Press(row, { copies[3] });
        check(first[3].value == raw, "the press wrote " .. tostring(first[3].value));
    end);

    test("a switch row names the switch on every action and keeps each action's verb, in one write", function()
        local first = Load({ SwitchAction(Constants.SETSWITCH_ON, "$a", "F1", 1), SwitchAction(Constants.SETSWITCH_TOGGLE, nil, "F2", 1) });
        check(DebindPrivate.CreateSwitch("$a"), "setup");
        check(DebindPrivate.CreateSwitch("$b"), "setup");
        local copies = CopiesOf(first);
        local group = Node(Build(copies, ROW), ENTRY);
        local a, b = Child(group, "$a"), Child(group, "$b");
        check(a.holds(copies[1]) and not a.holds(copies[2]) and not b.holds(copies[1]), "the rows before a press");
        local writes = Count("ReplaceActions");
        Press(b, copies);
        writes.restore();
        check(writes.calls == 1, "ReplaceActions ran " .. writes.calls .. " times");
        check(first[1].value == "$b" and first[1].type == Constants.SETSWITCH_ON, "the first: " .. tostring(first[1].value));
        check(first[2].value == "$b" and first[2].type == Constants.SETSWITCH_TOGGLE, "the second: " .. tostring(first[2].value));
        check(b.holds(copies[1]) and b.holds(copies[2]), "the copies do not follow");
    end);

    -- The copies follow each write, so the next press reads the switch the last one put, not the one the menu
    -- was built over.
    test("a verb pressed after a switch keeps that switch", function()
        local first = Load({ SwitchAction(Constants.SETSWITCH_ON, "$a", "F1", 1), SwitchAction(Constants.SETSWITCH_ON, "$a", "F2", 1) });
        check(DebindPrivate.CreateSwitch("$a"), "setup");
        check(DebindPrivate.CreateSwitch("$b"), "setup");
        local copies = CopiesOf(first);
        local group = Node(Build(copies, ROW), ENTRY);
        Press(Child(group, "$b"), copies);
        Press(Child(group, L["SWITCH_ACTION_OFF"]), copies);
        for i = 1, 2 do
            check(first[i].value == "$b" and first[i].type == Constants.SETSWITCH_OFF,
                "action " .. i .. ": " .. first[i].type .. " " .. tostring(first[i].value));
        end
    end);

    test("a verb row sets the type of every action and keeps the switch each one names, in one write", function()
        local first = Load({ SwitchAction(Constants.SETSWITCH_ON, "$a", "F1", 1), SwitchAction(Constants.SETSWITCH_ON, "$b", "F2", 1) });
        check(DebindPrivate.CreateSwitch("$a"), "setup");
        check(DebindPrivate.CreateSwitch("$b"), "setup");
        local copies = CopiesOf(first);
        local group = Node(Build(copies, ROW), ENTRY);
        local on, off, toggle = Child(group, L["SWITCH_ACTION_ON"]), Child(group, L["SWITCH_ACTION_OFF"]), Child(group, L["SWITCH_ACTION_TOGGLE"]);
        check(on.holds(copies[1]) and not off.holds(copies[1]) and not toggle.holds(copies[1]), "the rows before a press");
        local writes = Count("ReplaceActions");
        Press(toggle, copies);
        writes.restore();
        check(writes.calls == 1, "ReplaceActions ran " .. writes.calls .. " times");
        check(first[1].type == Constants.SETSWITCH_TOGGLE and first[1].value == "$a", "the first: " .. first[1].type .. " " .. tostring(first[1].value));
        check(first[2].type == Constants.SETSWITCH_TOGGLE and first[2].value == "$b", "the second: " .. first[2].type .. " " .. tostring(first[2].value));
        check(toggle.holds(copies[1]) and not on.holds(copies[1]), "the copies do not follow");
    end);

    -- An action that came in from a shared string can carry a stored name, which would go on saying the old
    -- switch after the switch moved (`NameAndIconForAction` draws the name from the type and the value).
    test("every write puts the name nil", function()
        local first = Load({ SwitchAction(Constants.SETSWITCH_ON, "$a", "F1", 1) });
        check(DebindPrivate.CreateSwitch("$a"), "setup");
        check(DebindPrivate.CreateSwitch("$b"), "setup");
        local copies = CopiesOf(first);
        first[1].name = "Turn On $a";
        local group = Node(Build(copies, ROW), ENTRY);
        Press(Child(group, "$b"), copies);
        check(first[1].name == nil, "the name stayed: " .. tostring(first[1].name));
    end);

    test("the row is blue once a switch is named, and marked while none is picked or the picked one is undefined", function()
        local first = Load({ SwitchAction(Constants.SETSWITCH_ON, nil, "F1", 1), SwitchAction(Constants.SETSWITCH_OFF, "$gone", "F2", 1),
            SwitchAction(Constants.SETSWITCH_TOGGLE, "$a", "F3", 1) });
        check(DebindPrivate.CreateSwitch("$a"), "setup");
        local none, gone, fine = CopyOf(first[1]), CopyOf(first[2]), CopyOf(first[3]);
        local group = Node(Build({ none }, ROW), ENTRY);
        check(not group.active(none) and group.active(gone) and group.active(fine), "the colour");
        check(Issue(group, none) == Constants.BINDING_ISSUE_SWITCH_NONE_SELECTED, "none picked is not marked");
        local code, name = Issue(group, gone);
        check(code == Constants.BINDING_ISSUE_UNDEFINED_SWITCH and name == "$gone", "an undefined switch is not marked");
        check(Issue(group, fine) == nil, "a switch that exists is marked");
    end);

    test("New Switch in the Switch group asks for a name, and the answer is the one that names the switch on the entry", function()
        local first = Load({ SwitchAction(Constants.SETSWITCH_ON, nil, "F1", 1), SwitchAction(Constants.SETSWITCH_OFF, nil, "F2", 1) });
        local copies = CopiesOf(first);
        local button = Node(Node(Build(copies, ROW), ENTRY).children, L["SWITCH_CREATE"]);
        check(button.kind == "button" and button.prompt and button.prompt.kind == "newSwitchEntry", "no prompt");
        check(button.press == nil, "the row writes before the answer");
        check(not DebindPrivate.ResolveSwitchDefinition("$burst") and first[1].value == nil, "something was written");
    end);

    ---------------------------------------------------------------------------
    -- The node contract
    ---------------------------------------------------------------------------

    --- Every node of a tree and of the trees under it.
    local function Walk(nodes, fn)
        for _, node in ipairs(nodes) do
            fn(node);
            if (node.children) then
                Walk(node.children, fn);
            end
        end
    end

    -- What the drawing layer relies on, read off the header of ActionMenuTree.lua: a radio or a box is
    -- written by an `apply` or by a `press`, never both and never neither, and says whether it holds; a
    -- locked row has no press and no children; a row that opens has children. A radio that wrote through
    -- nothing would be a menu row that does nothing, and one with both would be written twice.
    test("every row of every menu is written one way, a locked row is a leaf, and a row that opens has rows", function()
        local first = Load({
            Spell(1, "F1", 1), SwitchAction(Constants.SETSWITCH_ON, "$a", "F2", 1), { type = Constants.RESURRECT, key = "F3", seq = 1 },
            { type = Constants.TARGET, key = "F4", seq = 1 }, { type = Constants.MACRO, value = "m", key = "BUTTON1", seq = 1 },
            Spell(2, "F5", 1, { arrivalID = 7 }),
        });
        check(DebindPrivate.CreateSwitch("$a"), "setup");
        local copies = CopiesOf(first);
        local selections = { { copies[1] }, { copies[2] }, { copies[3] }, { copies[4] }, { copies[5] }, { copies[6] }, copies,
            { copies[1], copies[2] } };
        local seen = 0;
        WithRezSpells(function() return true; end, function()
            for _, selection in ipairs(selections) do
                Walk(Build(selection, ROW), function(node)
                    seen = seen + 1;
                    local what = node.kind .. ":" .. tostring(node.label);
                    if (node.kind == "radio" or node.kind == "checkbox") then
                        check((node.apply ~= nil) ~= (node.press ~= nil), what .. " is written by " .. (node.apply and "both" or "neither"));
                        check(type(node.holds) == "function", what .. " does not say whether it holds");
                    end
                    if (node.blocked ~= nil) then
                        check(node.press == nil and node.children == nil, what .. " is locked and still acts or opens");
                    end
                    if (node.kind == "submenu") then
                        check(type(node.children) == "table" and #node.children > 0, what .. " opens with nothing in it");
                    end
                end);
            end
        end);
        check(seen > 200, "only " .. seen .. " rows were walked");
    end);

    test("New Switch in the Switches group asks for a name, and the answer is the one that puts it on as a condition", function()
        local first = Load({ Spell(1, "F1", 1), Spell(2, "F2", 1) });
        local copies = CopiesOf(first);
        local button = Node(GroupOf(copies[1], L["CONDITION_SWITCHES"]).children, L["SWITCH_CREATE"]);
        check(button.kind == "button" and button.prompt and button.prompt.kind == "newSwitchCondition", "no prompt");
        check(button.tooltip[1].text == L["SWITCH_CREATE_DESC"], "the explanation");
        check(button.press == nil, "the row writes before the answer");
        check(not DebindPrivate.ResolveSwitchDefinition("$burst") and first[1].conditions == nil, "something was written");
    end);

    ---------------------------------------------------------------------------
    -- A menu on a key heading
    ---------------------------------------------------------------------------

    test("a heading over a key of the reader's own offers Assign a key and Unbind, and asks first over a group", function()
        local first = Load({ Spell(1, "F1", 1), Spell(2, "F1", 2) });
        local copies = CopiesOf(first);
        -- The two Unbind labels read alike in English, so the heading's own is told apart by a word.
        local real = rawget(L, "KEY_HEADER_UNBIND");
        rawset(L, "KEY_HEADER_UNBIND", "Heading unbind");
        local nodes = Build(copies, { kind = "header", list = "keyList", key = "F1" });
        rawset(L, "KEY_HEADER_UNBIND", real);
        local name = (DebindPrivate.NameAndIconForAction(first[1]));
        -- The name, the two rows, and the divider and way into the help page every heading's menu ends with.
        check(#nodes == 3 + 2, "rows: " .. table.concat(Shape(nodes), ", "));
        check(nodes[1].kind == "title" and nodes[1].label == format("%s %s", tostring(name), format(L["OVERVIEW_KEY_HEADER_MORE"], 1)), "the heading's name");
        check(nodes[2].window == "keyAssign" and nodes[2].tooltip[1].text == L["KEY_HEADER_SET_KEY_DESC"], "the Assign a key row");
        check(nodes[3].label == "Heading unbind" and nodes[3].tooltip[1].text == L["KEY_HEADER_UNBIND_DESC"], "the Unbind row");
        check(nodes[3].confirm and #nodes[3].confirm.targets == 2, "the group was taken apart without asking");
        check(nodes[1].color == nil, "a plain heading was coloured");
    end);

    test("a heading over an arrival offers Accept, Reject and Assign a key & Accept and no Unbind, in the arrival's blue", function()
        local first = Load({ Spell(1, "F1", 1, { arrivalID = 7 }), Spell(2, "F1", 2, { arrivalID = 7 }) });
        local nodes = Build(CopiesOf(first), { kind = "header", list = "keyList", key = "F1", arrivalID = 7 });
        check(nodes[1].color == DebindUI.ActionText.IMPORTED_FONT_COLOR, "the heading is not blue");
        check(Has(nodes, L["APPROVE_IMPORT"]) and Has(nodes, L["REJECT_IMPORT"]), "no Accept and Reject");
        check(not Has(nodes, L["KEY_HEADER_UNBIND"]) and not Has(nodes, L["UNBIND"]), "Unbind stands over an arrival");
        local setKey = Node(nodes, format(L["ACTION_SET_KEY_ACCEPT"], L["KEY_HEADER_SET_KEY"], L["APPROVE_IMPORT"]));
        check(setKey.window == "keyAssign" and setKey.tooltip[1].text == L["KEY_HEADER_SET_KEY_ACCEPT_DESC"], "the Assign a key row");
        check(#nodes == 4 + 2, "rows: " .. table.concat(Shape(nodes), ", "));
    end);

    test("a heading has a menu where it has something to offer, and HeaderHasMenu and Build both say so", function()
        local first = Load({ Spell(1, "F1", 1), Spell(2, nil, nil), Spell(3, nil, nil, { arrivalID = 7 }),
            Spell(4, "F1", 2, { arrivalID = 7 }) });
        local copies = CopiesOf(first);
        local cases = {
            { "a key of the reader's own", { copies[1] }, { key = "F1" }, true },
            { "an arrival on a keyed heading", { copies[4] }, { key = "F1", arrivalID = 7 }, true },
            { "the pile holding an arrival", { copies[2], copies[3] }, {}, true },
            { "the pile of plain actions", { copies[2] }, {}, false },
        };
        for _, case in ipairs(cases) do
            local context = ActionMenuTree.HeaderContext(case[3]);
            check(context.kind == "header" and context.key == case[3].key and context.arrivalID == case[3].arrivalID,
                case[1] .. ": HeaderContext");
            check(ActionMenuTree.HeaderHasMenu(case[2], context) == case[4], case[1] .. ": HeaderHasMenu");
            check((Build(case[2], context) ~= nil) == case[4], case[1] .. ": Build");
        end
    end);

    test("HeaderHasMenu stops at the first group that offers something, and Build asks them all", function()
        local first = Load({ Spell(1, "F1", 1) });
        local copies = CopiesOf(first);
        local context = ActionMenuTree.HeaderContext({ key = "F1" });
        local asked, real = 0, DebindUI.AnyHasKey;
        DebindUI.AnyHasKey = function(...)
            asked = asked + 1;
            return real(...);
        end;
        local has = ActionMenuTree.HeaderHasMenu(copies, context);
        local afterHas = asked;
        Build(copies, context);
        DebindUI.AnyHasKey = real;
        check(has, "the heading has no menu");
        check(afterHas == 0, "HeaderHasMenu went on to Unbind, asked " .. afterHas);
        check(asked > 0, "Build did not reach Unbind");
    end);

    ---------------------------------------------------------------------------
    -- Ways into help pages
    ---------------------------------------------------------------------------

    --- The pages the rows under `node` lead to, in order, and whether a divider stands right before the first.
    local function HelpPagesUnder(children)
        local pages, dividerBefore = {}, false;
        for i, child in ipairs(children) do
            if (child.help) then
                check(child.kind == "button" and child.label == DebindUI.Help.TitleOf(child.help),
                    "a way into " .. child.help .. " is not a button reading the page's title");
                dividerBefore = dividerBefore or (#pages == 0 and children[i - 1] and children[i - 1].kind == "divider");
                pages[#pages + 1] = child.help;
            end
        end
        return table.concat(pages, ","), dividerBefore;
    end

    test("the groups that have a page end in a way into it, under a divider, and a locked group has none", function()
        local first = Load({ Spell(1, "F1", 1), Spell(2, "F2", 1) });
        local copies = CopiesOf(first);
        local cases = {
            { L["TARGET_UNIT"], "targeting,custom-target" },
            { L["CASTING"], "cast-options,targeting" },
            { L["IMPORTANCE"], "ordering", { copies[1] } },
            { L["CONDITION_SWITCHES"], "switches" },
        };
        for _, case in ipairs(cases) do
            local group = Node(Build(case[3] or { copies[1] }, ROW), case[1]);
            local pages, divided = HelpPagesUnder(group.children);
            check(pages == case[2], case[1] .. " leads to " .. pages .. ", not " .. case[2]);
            check(divided, case[1] .. " has no divider before its help");
        end
        local hover = Node(Node(Build({ copies[1] }, ROW), L["CASTING"]).children, L["POINTED_UNIT_CAST"]);
        local pages, divided = HelpPagesUnder(hover.children);
        check(pages == "hover-cast" and divided, "Hover Cast leads to " .. pages);

        local locked = Node(Build(copies, ROW), L["IMPORTANCE"]);
        check(locked.children == nil and locked.help == nil, "a locked Importance has a way in");
    end);

    test("a heading's menu ends in a way into the ordering page whatever else it offers", function()
        local first = Load({ Spell(1, "F1", 1), Spell(2, "F1", 2, { arrivalID = 7 }), Spell(3, nil, nil, { arrivalID = 8 }) });
        local copies = CopiesOf(first);
        for _, case in ipairs({
            { "a key of the reader's own", { copies[1] }, { key = "F1" } },
            { "an arrival on a keyed heading", { copies[2] }, { key = "F1", arrivalID = 7 } },
            { "the pile holding an arrival", { copies[3] }, { arrivalID = 8 } },
        }) do
            local nodes = Build(case[2], ActionMenuTree.HeaderContext(case[3]));
            local last, before = nodes[#nodes], nodes[#nodes - 1];
            check(last.help == "ordering" and last.kind == "button" and last.label == DebindUI.Help.TitleOf("ordering"),
                case[1] .. ": the last row is not the way into the ordering page");
            check(before.kind == "divider", case[1] .. ": no divider before it");
        end
    end);

    test("a row menu has no way into a page at its top, and a heading's has no other", function()
        local first = Load({ Spell(1, "F1", 1) });
        for _, node in ipairs(Build({ CopyOf(first[1]) }, ROW)) do
            check(node.help == nil, "a row menu leads to " .. tostring(node.help) .. " at its top");
        end
        local nodes = Build({ CopyOf(first[1]) }, ActionMenuTree.HeaderContext({ key = "F1" }));
        for i = 1, #nodes - 1 do
            check(nodes[i].help == nil, "a heading's menu leads to " .. tostring(nodes[i].help) .. " above its last row");
        end
    end);

    test("Assign a key opens the window and writes nothing, says which of the three things it is the key of, and says when it accepts", function()
        local first = Load({ Spell(1, "F1", 1), Spell(2, "F2", 1, { arrivalID = 7 }), Spell(3, "F3", 1) });
        local copies = CopiesOf(first);
        local function SetKey(over, context)
            for _, node in ipairs(Build(over, context)) do
                if (node.window == "keyAssign") then
                    return node;
                end
            end
            error("no Assign a key over " .. #over .. " actions", 2);
        end
        local one = SetKey({ copies[1] }, ROW);
        check(one.label == L["ACTION_SET_KEY"] and one.tooltip[1].text == L["ACTION_SET_KEY_DESC"], "over one action");
        check(one.press == nil and one.confirm == nil and one.prompt == nil, "the row does more than ask for the window");
        local arrival = SetKey({ copies[2] }, ROW);
        check(arrival.label == format(L["ACTION_SET_KEY_ACCEPT"], L["ACTION_SET_KEY"], L["APPROVE_IMPORT"])
            and arrival.tooltip[1].text == L["ACTION_SET_KEY_ACCEPT_DESC"], "over one arrival");
        local several = SetKey({ copies[1], copies[3] }, ROW);
        check(several.label == L["ACTION_SET_KEY"] and several.tooltip[1].text == L["BULK_SET_KEY_DESC"], "over several, none of them an arrival");
        -- Giving the key takes any arrival among the picks (the core's rule for a key that changed), so
        -- the label and the description say so whenever one is there, not only over one alone.
        local mixed = SetKey({ copies[1], copies[2] }, ROW);
        check(mixed.label == format(L["ACTION_SET_KEY_ACCEPT"], L["ACTION_SET_KEY"], L["APPROVE_IMPORT"])
            and mixed.tooltip[1].text == L["BULK_SET_KEY_ACCEPT_DESC"], "over several, an arrival among them");
        local heading = SetKey({ copies[1] }, { kind = "header", list = "keyList", key = "F1" });
        check(heading.label == L["KEY_HEADER_SET_KEY"] and heading.tooltip[1].text == L["KEY_HEADER_SET_KEY_DESC"], "over a heading");
        check(first[1].key == "F1" and first[2].arrivalID == 7, "building the rows wrote something");
    end);

    test("Assign a key stands over keyless actions but not on the heap that has no key", function()
        local first = Load({ Spell(1, nil, nil), Spell(2, nil, nil, { arrivalID = 7 }) });
        local copies = CopiesOf(first);
        local function Offers(nodes)
            for _, node in ipairs(nodes or {}) do
                if (node.window) then
                    return true;
                end
            end
            return false;
        end
        check(Offers(Build({ copies[1] }, ROW)), "no Assign a key over an action with no key");
        check(not Offers(Build(copies, { kind = "header", list = "keyList" })), "Assign a key stood on the heap of keyless actions");
    end);

    test("the heap of keyless actions has no menu unless something in it is waiting, and then counts what it takes", function()
        local first = Load({ Spell(1, nil, nil), Spell(2, nil, nil, { arrivalID = 7 }), Spell(3, nil, nil, { arrivalID = 8 }) });
        local heap = { kind = "header", list = "keyList" };
        check(Build({ CopyOf(first[1]) }, heap) == nil, "a menu stood over the heap with nothing waiting");
        local one = Build({ CopyOf(first[1]), CopyOf(first[2]) }, heap);
        check(one[1].label == L["OVERVIEW_NO_KEY"] and one[1].color == nil, "the heap's title");
        check(Has(one, L["KEY_HEADER_APPROVE_ONE"]) and Has(one, L["KEY_HEADER_REJECT_ONE"]), "the labels for one waiting");
        local two = Build(CopiesOf(first), heap);
        check(Has(two, format(L["KEY_HEADER_APPROVE"], 2)) and Has(two, format(L["KEY_HEADER_REJECT"], 2)), "the labels for two waiting");
        local copies = CopiesOf(first);
        Node(two, format(L["KEY_HEADER_APPROVE"], 2)).press(copies);
        check(first[2].arrivalID == nil and first[3].arrivalID == nil, "Accept left an arrival badged");
    end);

    return T;
end
