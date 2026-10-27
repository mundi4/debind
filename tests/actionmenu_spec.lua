-- What the action menu looks like once it is drawn (`DebindUI/Frames/Menus/ActionMenu.lua`): the
-- tree's nodes turned into a Blizzard context menu, read back from the menu stand-in
-- (`wow_shim.lua`, Blizzard_Menu). The nodes themselves are `actionmenutree_spec.lua`'s. No WoW
-- client needed.
--
-- The stand-in draws a row the way the client does and again on a refresh, so a label, a colour or a
-- count that a refresh has to move is only right when it is set by an initializer and not by the text
-- the row was created with.

return function(DebindPrivate, _, ctx)
    local Constants = DebindPrivate.Constants;
    local L = DebindPrivate.L;
    local DebindUI = ctx.LoadDebindUI(DebindPrivate);
    local ActionMenu = DebindUI.ActionMenu;
    local ActionMenuTree = DebindUI.ActionMenuTree;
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

    local ME = "Player-1-MENUDRAW";
    _G.UnitGUID = function() return ME; end

    local function Spell(value, key, seq, extra)
        local action = { type = Constants.SPELL, value = value, key = key, seq = seq };
        for field, v in pairs(extra or {}) do
            action[field] = v;
        end
        return action;
    end

    --- A fresh profile with `first` in layer 1. Answers the stored array.
    local function Load(first)
        _G.DebindVars = {
            dbver = Constants.DB_VERSION,
            options = {},
            layers = { account = { GENERAL = { [0] = first or {} } } },
            characters = { [ME] = { switches = {} } },
            migrated = {},
            switches = { account = { GENERAL = { [0] = {} } } },
        };
        DebindPrivate.InitDB();
        return DebindPrivate.GetProfileLayer(1).actions;
    end

    local function CopiesOf(stored)
        local copies = {};
        for i = 1, #stored do
            copies[i] = DebindPrivate.CopyOfAction(stored[i]);
        end
        return copies;
    end

    local ROW = { kind = "row", list = "layerList", destinations = {} };
    local OWNER = {};

    --- Writes a node's change the way a press will: the node edits the copy, the core is told once.
    local function Apply(node, copy, on)
        node.apply(copy, on);
        DebindPrivate.UIDoor.UpdateActions({ copy });
    end

    local function Open(copies, context)
        local menu = ActionMenu.Open(OWNER, copies, context or ROW);
        check(menu, "no menu opened");
        return menu;
    end

    --- The first row of `kind` that reads `text` (a split group's text carries a count after it).
    local function Row(menu, kind, text)
        for _, description in ipairs(menu:Rows()) do
            local frame = menu.frames[description];
            if (description.kind == kind and frame.fontString.text and frame.fontString.text:sub(1, #text) == text) then
                return description;
            end
        end
        error("no " .. kind .. " reading " .. text, 2);
    end

    local function SameColor(got, color)
        local r, g, b = color:GetRGB();
        return got ~= nil and got[1] == r and got[2] == g and got[3] == b;
    end

    --- Walks the tree and the drawn rows together, in the order both stand.
    local function Flatten(nodes, out)
        for _, node in ipairs(nodes) do
            out[#out + 1] = node;
            Flatten(node.children or {}, out);
        end
        return out;
    end

    test("the menu draws the tree's rows in the tree's order, as the kinds the client has", function()
        local copies = CopiesOf(Load({ Spell(585, "F1", 1) }));
        local menu = Open(copies);
        local nodes = Flatten(ActionMenuTree.Build(copies, ROW), {});
        local rows = menu:Rows();
        check(#rows == #nodes, "rows " .. #rows .. ", nodes " .. #nodes);
        local KIND = { submenu = "button" };
        for i, node in ipairs(nodes) do
            check(rows[i].kind == (KIND[node.kind] or node.kind), "row " .. i .. " is a " .. rows[i].kind .. ", the node's kind " .. node.kind);
            if (node.help) then
                -- A way into a help page is its title behind the (i), which is what no other row carries.
                local text = menu:TextOf(rows[i]);
                check(text:find(node.label, 1, true) and text:find("help-i", 1, true),
                    "row " .. i .. " reads " .. tostring(text) .. ", not the title " .. node.label .. " behind the (i)");
            elseif (node.label) then
                check(menu:TextOf(rows[i]) == node.label, "row " .. i .. " reads " .. tostring(menu:TextOf(rows[i])) .. ", not " .. node.label);
            end
        end
        for _, description in ipairs(rows) do
            check(description:CanOpenSubmenu() == (#description.children > 0), "a submenu mismatch");
        end
    end);

    test("a heading with nothing to offer opens no menu", function()
        local copies = CopiesOf(Load({ Spell(585, nil, nil) }));
        local before = #shim.world.menus;
        local menu = ActionMenu.Open(OWNER, copies, { kind = "header", list = "keyList", destinations = {} });
        check(menu == nil and #shim.world.menus == before, "a menu opened");
    end);

    test("a tick stands for every copy holding the value, and a split selection ticks neither", function()
        local first = Load({ Spell(1, "F1", 1, { conditions = { combat = true } }), Spell(2, "F2", 2) });
        local copies = CopiesOf(first);
        local menu = Open(copies);
        local combat = Row(menu, "button", L["CONDITION_COMBAT"]);
        for _, description in ipairs(combat.children) do
            if (description.kind == "radio") then
                check(not menu:IsTicked(description), "a split selection ticks " .. menu:TextOf(description));
            end
        end
        local alone = Open({ copies[1] });
        local ticked = {};
        for _, description in ipairs(Row(alone, "button", L["CONDITION_COMBAT"]).children) do
            if (description.kind == "radio" and alone:IsTicked(description)) then
                ticked[#ticked + 1] = alone:TextOf(description);
            end
        end
        check(#ticked == 1 and ticked[1] == L["CONDITION_COMBAT_YES"], "the one holding copy ticks " .. table.concat(ticked, ","));
    end);

    test("a group is white, blue with a value on it, and in the problem's colour with one", function()
        local first = Load({ Spell(1, "F1", 1), Spell(2, "F2", 2, { conditions = { combat = true } }),
            Spell(3, "F3", 3, { conditions = { bonusbars = 0 } }) });
        local copies = CopiesOf(first);
        local plain = Open({ copies[1] });
        check(SameColor(plain:ColorOf(Row(plain, "button", L["CONDITION_COMBAT"])), HIGHLIGHT_FONT_COLOR), "an untouched group is not white");
        local valued = Open({ copies[2] });
        check(SameColor(valued:ColorOf(Row(valued, "button", L["CONDITION_COMBAT"])), BLUE_FONT_COLOR), "a group with a value is not blue");
        local broken = Open({ copies[3] });
        check(SameColor(broken:ColorOf(Row(broken, "button", L["CONDITION_ACTIONBARS"])), ORANGE_FONT_COLOR), "a group with a problem is not in its colour");
    end);

    test("a group where the selection splits reads how many have a value, and not otherwise", function()
        local first = Load({ Spell(1, "F1", 1, { conditions = { combat = true } }), Spell(2, "F2", 2),
            Spell(3, "F3", 3, { conditions = { combat = true } }) });
        local copies = CopiesOf(first);
        local menu = Open(copies);
        local combat = Row(menu, "button", L["CONDITION_COMBAT"]);
        check(menu:TextOf(combat) == L["CONDITION_COMBAT"] .. " " .. format(L["MENU_MIXED_COUNT"], 2), "reads " .. tostring(menu:TextOf(combat)));
        local same = Open({ copies[1], copies[3] });
        check(same:TextOf(Row(same, "button", L["CONDITION_COMBAT"])) == L["CONDITION_COMBAT"], "a count on a selection that agrees");
    end);

    test("a refresh draws the label, the colour and the count from the values at that moment", function()
        local first = Load({ Spell(1, "F1", 1), Spell(2, "F2", 2) });
        local copies = CopiesOf(first);
        local menu = Open(copies);
        local combat = Row(menu, "button", L["CONDITION_COMBAT"]);
        check(SameColor(menu:ColorOf(combat), HIGHLIGHT_FONT_COLOR) and menu:TextOf(combat) == L["CONDITION_COMBAT"], "not plain to begin with");
        copies[1].conditions = { combat = true };
        menu:Refresh();
        check(SameColor(menu:ColorOf(combat), BLUE_FONT_COLOR), "the colour did not follow the value");
        check(menu:TextOf(combat) == L["CONDITION_COMBAT"] .. " " .. format(L["MENU_MIXED_COUNT"], 1), "the count did not follow the value");
        check(not menu:IsTicked(Row(menu, "radio", L["CONDITION_COMBAT_YES"])), "the tick moved for a split");
        copies[2].conditions = { combat = true };
        menu:Refresh();
        check(menu:TextOf(combat) == L["CONDITION_COMBAT"], "a count stayed on a selection that now agrees");
        check(menu:IsTicked(Row(menu, "radio", L["CONDITION_COMBAT_YES"])), "the tick did not follow the value");
    end);

    test("a locked row is disabled and its tooltip says why, under its label", function()
        local first = Load({ Spell(1, "F1", 1), Spell(2, "F2", 2) });
        local menu = Open(CopiesOf(first));
        local importance = Row(menu, "button", L["IMPORTANCE"]);
        check(not importance:IsEnabled(), "the locked row can be used");
        menu:Hover(importance);
        local lines = GameTooltip.lines;
        check(lines[1].kind == "title" and lines[1].text == L["IMPORTANCE"], "the title is not the row's label");
        check(lines[2].kind == "colored" and lines[2].text == L["MENU_BLOCKED_ONLY_ONE"] and lines[2].color == RED_FONT_COLOR,
            "the reason is not drawn as one");
        check(not menu:Pick(importance), "a locked row was picked");
    end);

    test("a lock that follows the values is asked each time, and a row with it still draws", function()
        local first = Load({ Spell(1, "F1", 1) });
        local copies = CopiesOf(first);
        local menu = Open(copies);
        local units = Row(menu, "button", L["CONDITION_UNITS"]);
        local resolved;
        for _, description in ipairs(units.children) do
            if (description.kind == "button" and menu:TextOf(description):sub(1, #L["RESOLVED_TARGET"]) == L["RESOLVED_TARGET"]) then
                resolved = description;
            end
        end
        check(resolved, "no Resolved Unit row");
        local box;
        for _, description in ipairs(resolved.children) do
            if (description.kind == "checkbox" and menu:TextOf(description) == L["RESOLVED_TARGET_FALLBACK"]) then
                box = description;
            end
        end
        check(box and not box:IsEnabled(), "the box is unlocked with the row off");
        local nodes = ActionMenuTree.Build(copies, ROW);
        local row;
        for _, node in ipairs(nodes) do
            if (node.label == L["CONDITION_UNITS"]) then
                for _, child in ipairs(node.children) do
                    if (child.label == L["RESOLVED_TARGET"]) then
                        row = child;
                    end
                end
            end
        end
        for _, child in ipairs(row.children) do
            if (child.label == L["CONDITION_UNIT_EXISTS"]) then
                Apply(child, copies[1]);
            end
        end
        check(box:IsEnabled(), "the box stayed locked after the row was turned on");
    end);

    test("a group's tooltip is its label, its own lines, and the problem it has in the problem's colour", function()
        local first = Load({ Spell(1, "F1", 1, { conditions = { bonusbars = 0 } }) });
        local menu = Open(CopiesOf(first));
        local bars = Row(menu, "button", L["CONDITION_ACTIONBARS"]);
        menu:Hover(bars);
        local lines = GameTooltip.lines;
        check(lines[1].kind == "title" and lines[1].text == L["CONDITION_ACTIONBARS"], "the title");
        local last = lines[#lines];
        check(last.kind == "colored" and last.color == ORANGE_FONT_COLOR, "the last line is not the problem");
        check(lines[#lines - 1].kind == "blank" or #lines == 2, "the problem is not set apart");
    end);

    test("a heading's menu reads the group's key, and a key list menu names the layer the selection stands in", function()
        local first = Load({ Spell(1, "F1", 1), Spell(2, "F1", 2) });
        local copies = CopiesOf(first);
        local built = { groupInfo = { ["F1/nil"] = { key = "F1" } } };
        local list = { built = built, Picks = function() return copies; end };
        local before = #shim.world.menus;
        ActionMenu.OpenForRequest(OWNER, { list = "keyList", kind = "header", key = "F1/nil" }, list, {});
        check(#shim.world.menus == before + 1, "no menu opened over a heading");
        local menu = shim.world.menus[#shim.world.menus];
        local title = menu.root.children[1];
        check(menu:TextOf(title):find(" +1", 1, true) or menu:TextOf(title):find("1", 1, true), "the heading's title: " .. tostring(menu:TextOf(title)));
        ActionMenu.OpenForRequest(OWNER, { list = "keyList", kind = "item", key = copies[1] }, { built = built, Picks = function() return { copies[1] }; end }, {});
        local rowMenu = shim.world.menus[#shim.world.menus];
        check(rowMenu:TextOf(rowMenu.root.children[2]) == DebindUI.LayerNames.LayerLabel(DebindUI.Overview.Tabs(copies[1].layerID)),
            "the layer line: " .. tostring(rowMenu:TextOf(rowMenu.root.children[2])));
        ActionMenu.OpenForRequest(OWNER, { list = "layerList", kind = "item", key = copies[1] }, { built = built, Picks = function() return { copies[1] }; end }, {});
        local layerMenu = shim.world.menus[#shim.world.menus];
        check(#layerMenu.root.children[2].children == 0 and layerMenu.root.children[2].kind ~= "title",
            "a layer list menu has a layer line");
    end);

    test("Move to and Copy to offer the layers the tabs offer, in the tabs' order", function()
        Load({});
        local destinations = ActionMenu.Destinations();
        local Overview = DebindUI.Overview;
        local want = {};
        for tab = 1, 2 do
            for _, sideTab in ipairs(Overview.SideTabs(tab, 0)) do
                want[#want + 1] = Overview.LayerAt(tab, sideTab.side);
            end
        end
        check(#destinations == #want and #want > 0, "layers: " .. #destinations);
        local seen = {};
        for i, destination in ipairs(destinations) do
            check(destination.layerID == want[i], "layer " .. i .. " is " .. tostring(destination.layerID));
            check(not seen[destination.layerID], "a layer is offered twice");
            seen[destination.layerID] = true;
            check(type(destination.label) == "string" and destination.label ~= "", "layer " .. i .. " has no label");
        end
    end);

    ---------------------------------------------------------------------------
    -- What a click does
    ---------------------------------------------------------------------------

    --- How many times the core function `name` was called while `fn` ran. The count is taken off however
    --- `fn` ends, so a check that raises inside it does not leave the wrapper on for the cases after it.
    local function Counted(name, fn)
        local real, calls = DebindPrivate[name], 0;
        DebindPrivate[name] = function(...)
            calls = calls + 1;
            return real(...);
        end;
        local ok, err = pcall(fn);
        DebindPrivate[name] = real;
        if (not ok) then
            error(err, 0);
        end
        return calls;
    end

    --- How many times the core announced a profile change while `fn` ran.
    local function ProfileChanges(fn)
        local Signals, owner, n = DebindPrivate.Signals, {}, 0;
        Signals:RegisterCallback(Signals.Event.OnProfileChanged, function() n = n + 1; end, owner);
        local ok, err = pcall(fn);
        Signals:UnregisterCallback(Signals.Event.OnProfileChanged, owner);
        if (not ok) then
            error(err, 0);
        end
        return n;
    end

    local function SwitchAction(actionType, value, key, seq)
        return { type = actionType, value = value, key = key, seq = seq };
    end

    --- A copy holds what its stored action holds: an edit that was never handed to the core leaves the two
    --- apart. The copy's own `layerID` is the one field the stored action does not have.
    local function SameAsStored(copy)
        local original = DebindPrivate.OriginalOfAction(copy);
        local function Same(a, b)
            if (type(a) ~= "table" or type(b) ~= "table") then
                return a == b;
            end
            for k, v in pairs(a) do
                if (not Same(v, b[k])) then
                    return false;
                end
            end
            for k in pairs(b) do
                if (a[k] == nil) then
                    return false;
                end
            end
            return true;
        end
        for field, value in pairs(copy) do
            if (field ~= "layerID" and not Same(value, original[field])) then
                return false, field;
            end
        end
        for field, value in pairs(original) do
            if (field ~= "layerID" and not Same(copy[field], value)) then
                return false, field;
            end
        end
        return true;
    end

    --- A spell, a switch action, a resurrection, a target, a macro, an arrival and a keyless spell: what
    --- each kind of node needs to stand over. Answers the copies.
    local function Fixture()
        local stored = Load({
            Spell(1, "F1", 1), SwitchAction(Constants.SETSWITCH_ON, "$a", "F2", 1), { type = Constants.RESURRECT, key = "F3", seq = 1 },
            { type = Constants.TARGET, key = "F4", seq = 1 }, { type = Constants.MACRO, value = "m", key = "BUTTON1", seq = 1 },
            Spell(2, "F5", 1, { arrivalID = 7 }), Spell(3, nil, nil), Spell(4, "F1", 2),
        });
        check(DebindPrivate.CreateSwitch("$a"), "setup");
        check(DebindPrivate.CreateSwitch("$b"), "setup");
        return CopiesOf(stored);
    end

    local function Selection(copies, indices)
        local out = {};
        for i, index in ipairs(indices) do
            out[i] = copies[index];
        end
        return out;
    end

    --- Opens the menu over the fixture's copies `indices` in `list`, clicks the first row `accept` takes
    --- that the client lets be clicked, and answers what the click did. One menu is opened and one row
    --- clicked: Responder chooses by the node's shape alone, so a click on one row of a shape stands
    --- for every row of it.
    local function Click(indices, list, accept)
        local copies = Fixture();
        local picked = Selection(copies, indices);
        local context = { kind = "row", list = list, destinations = ActionMenu.Destinations() };
        local nodes = ActionMenuTree.Build(picked, context);
        local menu = ActionMenu.Show(OWNER, nodes, picked);
        local rows = menu:Rows();
        for position, node in ipairs(Flatten(nodes, {})) do
            local row = rows[position];
            if (node.kind ~= "title" and node.kind ~= "divider" and accept(node) and row:IsEnabled()) then
                local changes;
                local updates = Counted("UpdateActions", function()
                    changes = ProfileChanges(function()
                        menu:Pick(row);
                    end);
                end);
                check(#shim.world.reportedErrors == 0, "a click reached the error handler");
                for _, copy in ipairs(picked) do
                    local same, field = SameAsStored(copy);
                    check(same, node.kind .. ":" .. tostring(node.label) .. " left " .. tostring(field) .. " apart from the stored action");
                end
                return { node = node, menu = menu, row = row, copies = picked, updates = updates, changes = changes };
            end
        end
        error("the menu has no row the case wants", 2);
    end

    -- One click for each way a row is answered (Responder). What each node writes is the tree spec's.
    test("a click on a row that applies writes the copies, asks the core once and keeps the menu open", function()
        local click = Click({ 1 }, "layerList", function(node) return node.kind == "radio" and node.apply ~= nil; end);
        check(click.updates == 1 and click.changes <= 1 and not click.menu.closed,
            "writes " .. click.updates .. ", announced " .. click.changes);
    end);

    -- The row is one the action does not hold, so a press that never ran leaves the action as it was.
    test("a click on a row that presses hands the selection to the press, which writes by itself", function()
        local click = Click({ 2 }, "layerList", function(node) return node.kind == "radio" and node.label == "$b"; end);
        check(click.updates == 0 and click.changes <= 1 and not click.menu.closed,
            "writes through UpdateActions " .. click.updates .. ", announced " .. click.changes);
        check(DebindPrivate.OriginalOfAction(click.copies[1]).value == "$b", "the press did not name the switch");
        check(click.menu:IsTicked(click.row), "the tick did not move to the row");
    end);

    test("a button that presses closes the menu", function()
        local click = Click({ 1 }, "layerList", function(node) return node.label == L["UNBIND"]; end);
        check(click.updates == 1 and click.changes <= 1 and click.menu.closed, "writes " .. click.updates .. ", closed " .. tostring(click.menu.closed));
        check(click.copies[1].key == nil, "the key stayed");
    end);

    test("a button moving to a layer closes the menu and the action is in the other layer", function()
        local labels = {};
        Load({});
        for _, destination in ipairs(ActionMenu.Destinations()) do
            labels[destination.label] = true;
        end
        local click = Click({ 1 }, "layerList", function(node) return node.press ~= nil and labels[node.label] == true; end);
        check(click.updates == 0 and click.changes <= 1 and click.menu.closed, "writes " .. click.updates .. ", closed " .. tostring(click.menu.closed));
        check(DebindPrivate.FindLayerID(DebindPrivate.OriginalOfAction(click.copies[1])) ~= 1, "the action stayed in the layer");
    end);

    test("a box that is not on for every copy is turned on for all of them, and the next click turns it off", function()
        local stored = Load({ Spell(1, "F1", 1, { disabled = true }), Spell(2, "F2", 2) });
        local copies = CopiesOf(stored);
        local menu = Open(copies);
        local box = Row(menu, "checkbox", L["ACTION_DISABLED"]);
        local onForBoth, ticked, open;
        local updates = Counted("UpdateActions", function()
            menu:Pick(box);
            onForBoth, ticked, open = stored[1].disabled == true and stored[2].disabled == true, menu:IsTicked(box), not menu.closed;
        end);
        check(onForBoth, "not turned on for both");
        check(ticked and open, "the tick or the menu after the first click");
        local calls = Counted("UpdateActions", function()
            menu:Pick(box);
        end);
        check(stored[1].disabled == nil and stored[2].disabled == nil, "not turned off for both");
        check(not menu:IsTicked(box) and not menu.closed, "the tick or the menu after the second click");
        check(updates == 1 and calls == 1, "the core was asked " .. updates .. " and " .. calls .. " times for two clicks, one each");
    end);

    test("a click on a radio writes every copy and draws the rows again from the new values", function()
        local stored = Load({ Spell(1, "F1", 1), Spell(2, "F2", 2) });
        local copies = CopiesOf(stored);
        local menu = Open(copies);
        local combat = Row(menu, "button", L["CONDITION_COMBAT"]);
        local yes;
        for _, description in ipairs(combat.children) do
            if (description.kind == "radio" and menu:TextOf(description) == L["CONDITION_COMBAT_YES"]) then
                yes = description;
            end
        end
        check(SameColor(menu:ColorOf(combat), HIGHLIGHT_FONT_COLOR), "not plain to begin with");
        menu:Pick(yes);
        check(stored[1].conditions.combat == true and stored[2].conditions.combat == true, "not written on both");
        check(menu:IsTicked(yes) and SameColor(menu:ColorOf(combat), BLUE_FONT_COLOR), "the rows were not drawn again");
        check(not menu.closed, "the menu closed");
    end);

    test("a click that leaves a group with a problem draws it in the problem's colour, and the tooltip names it", function()
        local stored = Load({ Spell(1, "F1", 1, { conditions = { bonusbars = 1 } }) });
        local copies = CopiesOf(stored);
        local menu = Open(copies);
        local bars = Row(menu, "button", L["CONDITION_ACTIONBARS"]);
        local ticked;
        for _, group in ipairs(bars.children) do
            if (group.kind == "button" and menu:TextOf(group):sub(1, #L["CONDITION_BONUSBAR"]) == L["CONDITION_BONUSBAR"]) then
                for _, description in ipairs(group.children) do
                    if (description.kind == "checkbox" and menu:IsTicked(description)) then
                        ticked = description;
                    end
                end
            end
        end
        check(ticked, "no bar is on");
        check(SameColor(menu:ColorOf(bars), BLUE_FONT_COLOR), "the group is not blue with a bar on");
        menu:Pick(ticked);
        check(stored[1].conditions.bonusbars == 0, "the last bar was not taken off as a zero mask");
        check(SameColor(menu:ColorOf(bars), ORANGE_FONT_COLOR), "the group does not show the problem the click made");
        menu:Hover(bars);
        check(GameTooltip.lines[#GameTooltip.lines].color == ORANGE_FONT_COLOR, "the tooltip does not name it");
    end);

    -- A press answers what the core did (Move to answers the copies MoveActions hands back), which the
    -- client would read as a response it does not know and leave the menu open on; the responder must not
    -- pass it on.
    test("a button's click closes the menu even when the press answers something", function()
        local copies = CopiesOf(Load({ Spell(1, "F1", 1) }));
        local handed;
        local menu = ActionMenu.Show(OWNER, { {
            kind = "button",
            label = "Button",
            press = function(given)
                handed = given;
                return true;
            end,
        } }, copies);
        check(menu:Pick(Row(menu, "button", "Button")), "not picked");
        check(handed == copies, "the press was not handed the selection");
        check(menu.closed, "the menu stayed open after a press that answered true");
    end);

    test("Run later clicked in the drawn menu closes it, swaps the order and hands the moved action to the pick", function()
        local stored = Load({ Spell(1, "F1", 1), Spell(2, "F1", 2) });
        local copies = CopiesOf(stored);
        local handed = {};
        local menu = Open({ copies[1] }, { kind = "row", list = "keyList", destinations = {}, pick = function(picks)
            handed[#handed + 1] = picks;
        end });
        check(menu:Pick(Row(menu, "button", L["ORDER_MOVE_DOWN"])), "not picked");
        check(menu.closed, "the menu stayed open after Run later");
        check(stored[1].seq == 2 and stored[2].seq == 1, "the order did not change");
        check(#handed == 1 and #handed[1] == 1 and handed[1][1] == copies[1], "the moved action was not handed to the pick");
    end);

    -- The client puts the disabled colour over whatever an initializer set, last (ButtonFinalInitializer),
    -- so a group row that is locked and has a value reads grey and not blue.
    test("a locked group row is drawn in the disabled colour, however its colour was set, and in its own when unlocked", function()
        local copies = CopiesOf(Load({ Spell(1, "F1", 1) }));
        local locked = true;
        local nodes = { {
            kind = "submenu",
            label = "Group",
            active = function() return true; end,
            enabled = function() return not locked; end,
            children = { { kind = "radio", label = "Child", holds = function() return false; end } },
        } };
        local menu = ActionMenu.Show(OWNER, nodes, copies);
        local group = menu:Rows()[1];
        check(SameColor(menu:ColorOf(group), DISABLED_FONT_COLOR), "a locked row is not grey");
        locked = false;
        menu:Refresh();
        check(SameColor(menu:ColorOf(group), BLUE_FONT_COLOR), "an unlocked row with a value is not blue");
    end);

    -- ActionMenuTree's Copy to hands the copies to its context's pick; the menu a request opens carries the
    -- one it was given.
    test("a copy made from the menu a request opened reaches the pick that menu was given", function()
        local copies = CopiesOf(Load({ Spell(1, "F1", 1), Spell(2, "F2", 2) }));
        local handed = {};
        local list = { built = { groupInfo = {} }, Picks = function() return copies; end };
        local before = #shim.world.menus;
        ActionMenu.OpenForRequest(OWNER, { list = "layerList", kind = "item", key = copies[1] }, list, {
            pick = function(made)
                handed[#handed + 1] = made;
            end,
        });
        check(#shim.world.menus == before + 1, "no menu opened");
        local menu = shim.world.menus[#shim.world.menus];
        local copyTo = Row(menu, "button", L["COPY_TO"]);
        local destination = copyTo.children[2];
        check(destination.kind == "button", "no layer under Copy to");
        menu:Pick(destination);
        check(#handed == 1 and #handed[1] == 2 and handed[1][1] ~= copies[1], "the pick was given " .. #handed .. " answers");
        local move = Row(menu, "button", L["MOVE_TO"]);
        menu:Pick(move.children[3]);
        check(#handed == 1, "a move picked");
    end);

    test("a row with a question, picked in the menu a request opened, hands it to the ask that menu was given and writes nothing", function()
        local copies = CopiesOf(Load({ Spell(1, "F1", 1) }));
        local asked = {};
        local list = { built = { groupInfo = {} }, Picks = function() return copies; end };
        ActionMenu.OpenForRequest(OWNER, { list = "layerList", kind = "item", key = copies[1] }, list, {
            ask = function(kind, over, targets)
                asked[#asked + 1] = { kind = kind, copies = over, targets = targets };
            end,
        });
        local menu = shim.world.menus[#shim.world.menus];
        local button;
        for _, description in ipairs(menu:Rows()) do
            if (menu:TextOf(description) == L["SWITCH_CREATE"]) then
                button = description;
            end
        end
        check(button, "no New Switch row");
        menu:Pick(button);
        check(menu.closed, "the menu stayed open over the question");
        check(#asked == 1 and asked[1].kind == "newSwitchCondition" and asked[1].copies == copies and asked[1].targets == nil,
            "asked " .. #asked .. " times, as " .. tostring(asked[1] and asked[1].kind));
        check(#shim.world.popups == 0, "the menu opened a window itself");
    end);

    test("a way into a help page, picked in the menu a request opened, hands its page to showHelp and closes the menu", function()
        local stored = Load({ Spell(1, "F1", 1), Spell(2, "F1", 2) });
        local copies = CopiesOf(stored);
        local shown, asked, opened = {}, 0, 0;
        local list = { built = { groupInfo = { ["F1/nil"] = { key = "F1" } } }, Picks = function() return copies; end };
        ActionMenu.OpenForRequest(OWNER, { list = "keyList", kind = "header", key = "F1/nil" }, list, {
            showHelp = function(page) shown[#shown + 1] = page; end,
            ask = function() asked = asked + 1; end,
            open = function() opened = opened + 1; end,
        });
        local menu = shim.world.menus[#shim.world.menus];
        local button;
        for _, description in ipairs(menu:Rows()) do
            if ((menu:TextOf(description) or ""):find(DebindUI.Help.TitleOf("ordering"), 1, true)) then
                button = description;
            end
        end
        check(button, "no way into the ordering page");
        menu:Pick(button);
        check(menu.closed, "the menu stayed open over the page");
        check(#shown == 1 and shown[1] == "ordering" and asked == 0 and opened == 0,
            "showHelp got " .. #shown .. " pages, asked " .. asked .. ", opened " .. opened);
        check(stored[1].key == "F1" and stored[2].key == "F1", "the menu wrote a key");
    end);

    test("Assign a key, picked in the menu a request opened, asks for its window by name, closes the menu and writes nothing", function()
        local stored = Load({ Spell(1, "F1", 1), Spell(2, "F1", 2) });
        local copies = CopiesOf(stored);
        local opened, asked = {}, 0;
        local list = { built = { groupInfo = {} }, Picks = function() return copies; end };
        ActionMenu.OpenForRequest(OWNER, { list = "layerList", kind = "item", key = copies[1] }, list, {
            ask = function() asked = asked + 1; end,
            open = function(window) opened[#opened + 1] = window; end,
        });
        local menu = shim.world.menus[#shim.world.menus];
        local button;
        for _, description in ipairs(menu:Rows()) do
            if (menu:TextOf(description) == L["ACTION_SET_KEY"]) then
                button = description;
            end
        end
        check(button, "no Assign a key row");
        menu:Pick(button);
        check(menu.closed, "the menu stayed open over the window");
        check(#opened == 1 and opened[1] == "keyAssign" and asked == 0, "opened " .. #opened .. " windows, asked " .. asked .. " questions");
        check(stored[1].key == "F1" and stored[2].key == "F1", "the menu wrote a key");
    end);

    test("a layer of a specialization the character is not in is offered as inactive, as its side tab is", function()
        shim.world.specIndex = 2;
        local ok, err = pcall(function()
            Load({});
            local Overview = DebindUI.Overview;
            local byLayer = {};
            for _, destination in ipairs(ActionMenu.Destinations()) do
                byLayer[destination.layerID] = destination.label;
            end
            local offSpecLayer = Overview.LayerAt(1, 3);
            local current = Overview.LayerAt(1, 4);
            check(DebindUI.IsLayerOffSpec(offSpecLayer) and not DebindUI.IsLayerOffSpec(current), "the fixture has no off-spec layer");
            local bare = DebindUI.LayerNames.LayerLabel(1, 3);
            check(byLayer[offSpecLayer] == format(L["INACTIVE_SPEC_LABEL"], bare), "off-spec layer reads " .. tostring(byLayer[offSpecLayer]));
            check(byLayer[current] == DebindUI.LayerNames.LayerLabel(1, 4), "the current specialization's layer reads " .. tostring(byLayer[current]));
        end);
        shim.world.specIndex = nil;
        check(ok, err);
    end);

    return T;
end
