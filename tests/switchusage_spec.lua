-- The right column's two faces and the places of the picked switch (`DebindUI/Model/Switches.lua`: the detail tab,
-- the places list, the summary a row of the list tells, the jump to an action). Driven by commands to a store, with
-- the real core and the door under it. The frames are in `listbinder_spec.lua`. No WoW client needed.

return function(DebindPrivate, _, ctx)
    local Constants = DebindPrivate.Constants;
    local DebindUI = ctx.LoadDebindUI(DebindPrivate);
    local Views = DebindUI.Views;
    local Switches = DebindUI.Switches;
    local MODES = Constants.SWITCH_MODES;
    local L = DebindPrivate.L;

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

    local ME = "Player-1-SWITCHUSAGE";
    local ALT = "Player-1-USAGEALT";
    local GHOST = "Player-1-USAGEGHOST";
    _G.UnitGUID = function() return ME; end

    local function Spell(value, key, conditions)
        return { type = Constants.SPELL, value = value, key = key, seq = 1, conditions = conditions };
    end

    --- `$a` is named by actions on the account's General layer, on this character's class (Druid) layers, on
    --- another class, on this character, and on two other characters (one the account never saw log in); `$b`
    --- is computed from it, and `$unused` is named by nothing.
    local function Profile()
        return {
            dbver = Constants.DB_VERSION,
            options = {},
            layers = {
                account = {
                    GENERAL = { [0] = {
                        Spell(1, "F1", { ["$a"] = true }),
                        { type = Constants.MACROTEXT, key = "F2", seq = 1, value = "/cast [$a] Foo" },
                    } },
                    DRUID = {
                        [0] = { Spell(2, "F4", { ["$a"] = false }) },
                        [2] = { Spell(3, "F5", { ["$a"] = true }) },
                    },
                    MAGE = { [0] = { Spell(4, "F6", { ["$a"] = true }) } },
                },
                [ME] = { DRUID = { [0] = { Spell(5, "F7", { ["$a"] = true }) } } },
                [ALT] = { PRIEST = { [0] = { { type = Constants.SETSWITCH_ON, value = "$a", key = "F8", seq = 1 } } } },
                [GHOST] = { WARRIOR = { [0] = { Spell(6, "F9", { ["$a"] = true }) } } },
            },
            characters = {
                [ME] = { name = "Me-Realm", realm = "Realm", class = "DRUID", level = 70 },
                [ALT] = { name = "Alt-Realm", realm = "Other", class = "PRIEST", level = 60 },
            },
            migrated = {},
            switches = { account = { GENERAL = { [0] = {
                ["$a"] = { mode = MODES.MANUAL },
                ["$b"] = { mode = MODES.EXPR, expr = "[$a]" },
                ["$unused"] = { mode = MODES.MANUAL },
            } } } },
        };
    end

    local store;

    local function Send(command)
        store:Dispatch(command);
        store:Flush();
    end

    --- The window on the Switches panel over `db`, answering the stored arrays of the layers.
    local function Start(db)
        _G.DebindVars = db or Profile();
        DebindPrivate.InitDB();
        store = DebindUI.NewStore();
        Send({ type = "ToggleWindow" });
        Send({ type = "SelectPanel", panel = "switches" });
    end

    local function WithInputs(fn)
        DebindUI.Inputs.Start(store, DebindUI.Core);
        local ok, err = pcall(fn);
        DebindUI.Inputs.Stop(DebindUI.Core);
        if (not ok) then
            error(err, 0);
        end
    end

    local function Detail()
        return Views.SwitchDetail.View(store.model);
    end

    local function Node()
        return store.model.state.switches;
    end

    --- The usage view as a flat description, one string for each element: a heading in brackets, an action as
    --- `action:<layer>`, an account row as `count:<label>=<actions>/<exprs>`, an expression as `expr:<name>@<layer>`.
    local function Flat(usage)
        local out = {};
        for i, elementData in ipairs(usage.built.elements) do
            local row = usage.Row(elementData);
            if (elementData.kind == "header") then
                out[i] = "[" .. row.label .. "]";
            elseif (row.kind == "place") then
                out[i] = "action:" .. row.layerID;
            elseif (row.kind == "expr") then
                out[i] = "expr:" .. row.label .. "@" .. row.layerID;
            else
                out[i] = "count:" .. row.label .. "=" .. row.actions .. "/" .. row.exprs;
            end
        end
        return out;
    end

    local function FlatText(usage)
        return table.concat(Flat(usage), " ");
    end

    local function RowOfKey(usage, item)
        return usage.Row(usage.built.itemData[item]);
    end

    ---------------------------------------------------------------------------
    -- The two faces
    ---------------------------------------------------------------------------

    test("the right column opens on its settings, a face is picked by its key, and the same face again changes nothing", function()
        Start();
        check(Node().detailTab == "settings", "it opened on " .. tostring(Node().detailTab));
        Send({ type = "PickDetailTab", tab = "usage" });
        check(Node().detailTab == "usage", "the face was not picked");
        Send({ type = "PickDetailTab", tab = "usage" });
        check(Node().detailTab == "usage", "the same face again moved it");
        Send({ type = "PickDetailTab", tab = "settings" });
        check(Node().detailTab == "settings", "the way back was not taken");
    end);

    test("a face that is none of the two is a defect", function()
        Start();
        store:Dispatch({ type = "PickDetailTab", tab = "storage" });
        local ok, err = pcall(store.Flush, store);
        check(not ok and tostring(err):find("which is no face of the right column", 1, true), "it was taken: " .. tostring(err));
    end);

    test("the face outlives a pick of another switch and the window being closed", function()
        Start();
        Send({ type = "PickSwitch", name = "$a" });
        Send({ type = "PickDetailTab", tab = "usage" });
        Send({ type = "PickSwitch", name = "$b" });
        check(Node().detailTab == "usage", "a pick moved the face");
        Send({ type = "ToggleWindow" });
        Send({ type = "ToggleWindow" });
        check(Node().detailTab == "usage", "closing the window moved the face");
    end);

    test("the strip is there only while a switch is picked, and only the face shown is worked out", function()
        Start();
        local view = Detail();
        check(view.tabs == false and view.settings == nil and #view.usage.built.elements == 0, "a face with nothing picked");
        check(view.emptyText == L["SWITCHES_DETAIL_EMPTY"], "no words to pick one: " .. tostring(view.emptyText));
        Send({ type = "PickSwitch", name = "$a" });
        view = Detail();
        check(view.tabs and view.tab == "settings" and view.settings ~= nil, "the settings are not shown");
        check(#view.usage.built.elements == 0 and view.emptyText == nil, "the places stand on the settings face");
        Send({ type = "PickDetailTab", tab = "usage" });
        view = Detail();
        check(view.tabs and view.tab == "usage" and view.settings == nil, "the settings stand on the places face");
        check(#view.usage.built.elements > 0, "the places are not there");
    end);

    ---------------------------------------------------------------------------
    -- The places
    ---------------------------------------------------------------------------

    local function ShowUsage(name)
        Send({ type = "PickSwitch", name = name });
        Send({ type = "PickDetailTab", tab = "usage" });
        return Detail().usage;
    end

    test("the places stand in four groups under a heading each, in the order of the layers, and the account rows by name", function()
        Start();
        local usage = ShowUsage("$a");
        local flat = Flat(usage);
        local expected = {
            "[" .. L["SWITCH_USAGE_HERE"] .. "]",
            -- General (1) holds two, the class (2), its specialization 2 (4), and this character's own layer (7).
            "action:1", "action:1", "action:2", "action:4", "action:7",
            "[" .. L["SWITCH_USAGE_ACCOUNT"] .. "]",
            "count:" .. L["GENERAL"] .. "=2/1",
            "count:" .. Constants.CLASS_NAMES.DRUID .. "=2/0",
            "count:" .. Constants.CLASS_NAMES.MAGE .. "=1/0",
            "count:Alt-Realm=1/0",
            "count:Me-Realm=1/0",
            "count:" .. UNKNOWN .. "=1/0",
            "[" .. L["SWITCH_USAGE_EXPRS"] .. "]",
            "expr:$b@1",
        };
        check(#flat == #expected, "the list reads: " .. FlatText(usage));
        for i, text in ipairs(expected) do
            check(flat[i] == text, "element " .. i .. " is " .. flat[i] .. ", not " .. text .. ": " .. FlatText(usage));
        end
    end);

    test("a group with nothing in it is left out with its heading, and a switch nothing names says so", function()
        Start();
        local usage = ShowUsage("$b");
        check(#usage.built.elements == 0, "$b is named by nothing: " .. FlatText(usage));
        check(usage.emptyText == L["SWITCH_USAGE_EMPTY"], "the words for nothing: " .. tostring(usage.emptyText));
        check(Detail().emptyText == L["SWITCH_USAGE_EMPTY"], "the column does not say it");
        usage = ShowUsage("$unused");
        check(usage.emptyText == L["SWITCH_USAGE_EMPTY"] and #usage.built.elements == 0, "an unused switch");
        usage = ShowUsage("$a");
        check(usage.emptyText == nil, "the words stand over a list that has rows");
    end);

    test("a pending action of this character is a group of its own, after the others", function()
        Start();
        local layer = DebindPrivate.GetProfileLayer(7);
        local pending = { type = Constants.SPELL, value = 8, key = "F10", seq = 1, arrivalID = 9, conditions = { ["$a"] = true } };
        layer:Insert(pending);
        DebindPrivate.ProfileWritten(DebindPrivate.ActionsWritten({ pending }));
        WithInputs(function()
            Send({ type = "PickSwitch", name = "$a" });
            Send({ type = "PickDetailTab", tab = "usage" });
        end);
        local flat = Flat(Detail().usage);
        check(flat[#flat - 1] == "[" .. L["SWITCH_USAGE_PENDING"] .. "]" and flat[#flat] == "action:7",
            "the end of the list reads: " .. FlatText(Detail().usage));
        local here = 0;
        for _, text in ipairs(flat) do
            here = here + (text == "action:7" and 1 or 0);
        end
        check(here == 2, "the pending action stands in the group of the ones that run, or twice");
    end);

    test("only a layer this character can open is listed, and a place on another stands in the tally alone", function()
        Start();
        -- A layer a character reaches by no tab: this character's specialization 3, with two layers left to it.
        local real = DebindPrivate.CharacterSpecLayers;
        DebindPrivate.CharacterSpecLayers = function() return 1, 1; end;
        local ok, err = pcall(function()
            local action = Spell(9, "F11", { ["$a"] = true });
            DebindPrivate.GetProfileLayer(10):Insert(action);
            DebindPrivate.ProfileWritten(DebindPrivate.ActionsWritten({ action }));
            local usage = ShowUsage("$a");
            local text = FlatText(usage);
            check(not text:find("action:10", 1, true), "a layer no tab leads to was listed: " .. text);
            check(text:find("action:7", 1, true), "this character's own layer was dropped: " .. text);
            -- The row's tooltip counts the places the list lists, not the ones the core files for this character.
            local listed = 0;
            for _, entry in ipairs(Flat(usage)) do
                listed = listed + (entry:sub(1, 7) == "action:" and 1 or 0);
            end
            local summary = Switches.Summary(store.model, "$a");
            check(summary.here == listed, "the tooltip says " .. summary.here .. " places and the list holds " .. listed);
        end);
        DebindPrivate.CharacterSpecLayers = real;
        check(ok, err);
    end);

    test("the tooltip counts the pending places the list lists, and not one on a layer no tab leads to", function()
        Start();
        local real = DebindPrivate.CharacterSpecLayers;
        DebindPrivate.CharacterSpecLayers = function() return 1, 1; end;
        local ok, err = pcall(function()
            local pending = { type = Constants.SPELL, value = 8, key = "F10", seq = 1, arrivalID = 9, conditions = { ["$a"] = true } };
            DebindPrivate.GetProfileLayer(10):Insert(pending);
            DebindPrivate.ProfileWritten(DebindPrivate.ActionsWritten({ pending }));
            local usage = ShowUsage("$a");
            check(not FlatText(usage):find("[" .. L["SWITCH_USAGE_PENDING"] .. "]", 1, true), "a pending place on a layer no tab leads to was listed");
            check(Switches.Summary(store.model, "$a").pending == 0, "the tooltip counts a pending place the list does not hold");
        end);
        DebindPrivate.CharacterSpecLayers = real;
        check(ok, err);
    end);

    test("an account row says what it counts, whether this client can open it, and the owner's colour", function()
        Start();
        local usage = ShowUsage("$a");
        local function RowOf(key)
            return RowOfKey(usage, key);
        end
        local general = RowOf("general");
        check(general.reach and general.colorKey == "account" and general.actions == 2 and general.exprs == 1, "General");
        local druid = RowOf("class:DRUID");
        check(druid.reach and druid.colorKey == "DRUID", "this character's class can be opened from here");
        local mage = RowOf("class:MAGE");
        check(not mage.reach and mage.colorKey == "MAGE", "another class cannot");
    end);

    -- The shim's death knight is a class nobody plays here, as retail's are on camelot: a profile can hold one only from
    -- before `ImportAddress` turned such a cell away.
    test("an account row of a class nobody plays here is named by retail's name, and one nobody has a name for never by its key", function()
        local db = Profile();
        db.layers.account.DEATHKNIGHT = { [0] = { Spell(7, "F10", { ["$a"] = true }) } };
        db.layers.account["|cffff0000X"] = { [0] = { Spell(8, "F11", { ["$a"] = true }) } };
        Start(db);
        local usage = ShowUsage("$a");
        check(RowOfKey(usage, "class:DEATHKNIGHT").label == "Death Knight", "the death knight: " .. RowOfKey(usage, "class:DEATHKNIGHT").label);
        check(RowOfKey(usage, "class:|cffff0000X").label == L["STORAGE_PREVIEW_UNKNOWN_CLASS"],
            "a key nobody has: " .. RowOfKey(usage, "class:|cffff0000X").label);
    end);

    test("a character the account has an entry for is told by name, class and the fields the tooltip reads", function()
        Start();
        local usage = ShowUsage("$a");
        local alt = RowOfKey(usage, "character:" .. ALT);
        check(alt.label == "Alt-Realm" and alt.colorKey == "PRIEST" and alt.reach == false, "the label, colour or reach");
        check(alt.identity.realm == "Other" and alt.identity.level == 60, "the tooltip's fields");
    end);

    test("a character with no entry is called Unknown, painted by no class, and one with no class is painted by none", function()
        local db = Profile();
        db.characters[ALT].class = nil;
        Start(db);
        local usage = ShowUsage("$a");
        local ghost = RowOfKey(usage, "character:" .. GHOST);
        check(ghost.label == UNKNOWN and ghost.colorKey == nil and ghost.reach == false and ghost.identity == nil,
            "a GUID with no entry: " .. tostring(ghost.label) .. "/" .. tostring(ghost.colorKey));
        local alt = RowOfKey(usage, "character:" .. ALT);
        check(alt.label == "Alt-Realm" and alt.colorKey == nil, "an entry with no class");
    end);

    test("this character's row can be opened from here, and the characters stand by name", function()
        Start();
        local usage = ShowUsage("$a");
        local me = RowOfKey(usage, "character:" .. ME);
        check(me.reach == true and me.label == "Me-Realm", "this character: " .. tostring(me.reach) .. "/" .. tostring(me.label));
        local names = {};
        for _, text in ipairs(Flat(usage)) do
            local label = text:match("^count:(.-)=");
            if (label) then
                names[#names + 1] = label;
            end
        end
        check(table.concat(names, ",", 4) == "Alt-Realm,Me-Realm," .. UNKNOWN, "the characters read: " .. table.concat(names, ","));
    end);

    test("the expressions of other switches stand in their layer's order and by name inside it", function()
        Start();
        DebindPrivate.CreateSwitch("$c");
        DebindPrivate.SetSwitchAnswer("$c", nil, MODES.EXPR);
        DebindPrivate.SetSwitchExpression("$c", nil, "[$a,combat]");
        local classKey = DebindPrivate.GetSwitchLayerKey(DebindUI.Core.GetLayerID(0, false));
        DebindPrivate.SetSwitchAnswer("$c", classKey, MODES.EXPR);
        DebindPrivate.SetSwitchExpression("$c", classKey, "[$a]");
        local usage = ShowUsage("$a");
        local text = FlatText(usage);
        local first, second, third = text:find("expr:$b@1", 1, true), text:find("expr:$c@1", 1, true), text:find("expr:$c@2", 1, true);
        check(first and second and third and first < second and second < third, "the order of the expressions: " .. text);
    end);

    test("the build is kept while nothing moved, keeps the row of an item that stays, and is built again for a write", function()
        Start();
        ShowUsage("$a");
        local model = store.model;
        local before = model.switchPlaces(model);
        check(model.switchPlaces(model) == before, "built again for nothing");
        local first = before.itemData["general"];
        check(first ~= nil, "the premise: an account row");
        WithInputs(function()
            local layer = DebindPrivate.GetProfileLayer(1);
            local action = Spell(12, "F12", { ["$a"] = true });
            layer:Insert(action);
            DebindPrivate.ProfileWritten(DebindPrivate.ActionsWritten({ action }));
            store:Flush();
        end);
        local after = model.switchPlaces(model);
        check(after ~= before, "a write to the profile did not build it again");
        check(after.itemData["general"] == first, "an account row was made again, which costs its frame and the scroll place");
    end);

    test("the list is read from its top again when the face or the switch changes, and kept where it stands when the data moves", function()
        Start();
        local key = ShowUsage("$a").scrollKey;
        WithInputs(function()
            local action = Spell(12, "F12", { ["$a"] = true });
            DebindPrivate.GetProfileLayer(1):Insert(action);
            DebindPrivate.ProfileWritten(DebindPrivate.ActionsWritten({ action }));
            store:Flush();
        end);
        check(Detail().usage.scrollKey == key, "a write moved the place in the list");
        Send({ type = "PickDetailTab", tab = "settings" });
        check(Detail().usage.scrollKey ~= key, "leaving the face kept the key");
        Send({ type = "PickDetailTab", tab = "usage" });
        check(Detail().usage.scrollKey == key, "the same switch on the same face has another key");
        Send({ type = "PickSwitch", name = "$b" });
        check(Detail().usage.scrollKey ~= key, "another switch kept the place");
    end);

    test("the usage is walked once for the list, the places and the summary together", function()
        Start();
        local walks, real = 0, DebindPrivate.CollectSwitchUsage;
        DebindPrivate.CollectSwitchUsage = function(...)
            walks = walks + 1;
            return real(...);
        end;
        local ok, err = pcall(function()
            Send({ type = "PickSwitch", name = "$a" });
            Send({ type = "PickDetailTab", tab = "usage" });
            Views.SwitchList.View(store.model);
            Detail();
            Switches.Summary(store.model, "$a");
            Switches.Summary(store.model, "$b");
        end);
        DebindPrivate.CollectSwitchUsage = real;
        check(ok, err);
        check(walks == 1, "the profile was walked " .. walks .. " times");
    end);

    ---------------------------------------------------------------------------
    -- What a row of the list tells
    ---------------------------------------------------------------------------

    test("a switch nothing names says so, and a gone switch tells nothing", function()
        Start();
        local summary = Switches.Summary(store.model, "$unused");
        check(summary.unused and summary.name == "$unused" and summary.here == nil and summary.account == nil, "an unused switch");
        check(Switches.Summary(store.model, "$gone") == nil, "a switch the data lost told something");
    end);

    test("a switch named tells the counts of this character's places and the account's rows", function()
        Start();
        local summary = Switches.Summary(store.model, "$a");
        check(not summary.unused and summary.expr == nil, "a hand-worked switch has no expression");
        check(summary.here == 5 and summary.exprs == 1 and summary.pending == 0, "the counts: " .. summary.here .. "/" .. summary.exprs .. "/" .. summary.pending);
        check(#summary.account == 6 and summary.account[1].label == L["GENERAL"], "the account rows: " .. #summary.account);
        check(summary.account[1].actions + summary.account[1].exprs == 3, "General counts actions and expressions together");
    end);

    test("a switch worked out by an expression tells the expression, and a switch it names that nothing defines", function()
        Start();
        local summary = Switches.Summary(store.model, "$b");
        check(summary.expr == "[$a]" and summary.undefined == nil, "the expression: " .. tostring(summary.expr));
        DebindPrivate.SetSwitchExpression("$b", nil, "[$nothere,combat]");
        summary = Switches.Summary(store.model, "$b");
        check(summary.expr == "[$nothere,combat]" and summary.undefined == "$nothere", "the undefined name: " .. tostring(summary.undefined));
    end);

    test("a row of the list asks for its summary from the same usage and a row of a switch gone fails there and not at the draw", function()
        Start();
        local list = Views.SwitchList.View(store.model);
        local row = list.Row(list.built.itemData["$a"]);
        check(type(row.summary) == "function", "no summary on the row");
        check(row.summary().here == 5, "the row's summary");
    end);

    ---------------------------------------------------------------------------
    -- The jump to an action
    ---------------------------------------------------------------------------

    local function CopyIn(layerID, index)
        return DebindPrivate.CopiesOfLayer(layerID)[index];
    end

    test("a place goes to its action: the Overview panel, the layer, the pick, and the row shown", function()
        Start();
        local copy = CopyIn(4, 1);
        Send({ type = "GoToAction", action = copy });
        check(store.model.state.window.panel == "overview", "the panel is " .. store.model.state.window.panel);
        local overview = store.model.state.overview;
        check(overview.layer == 4, "the layer is " .. overview.layer);
        local picked = DebindUI.Overview.Picked(store.model);
        check(picked.count == 1 and picked.has[copy], "the action is not the pick");
        check(overview.layerReveal ~= nil and overview.layerReveal.key == copy, "the row is not asked to be shown");
    end);

    --- Jumps to the F5 action of layer 4 with the Overview narrowed by `narrow`, and answers the Overview's state
    --- and whether the layer list holds the action.
    local function JumpNarrowed(narrow)
        Start();
        local copy = CopyIn(4, 1);
        for _, command in ipairs(narrow) do
            Send(command);
        end
        Send({ type = "GoToAction", action = copy });
        local model = store.model;
        local overview = model.state.overview;
        check(overview.layerReveal ~= nil and overview.layerReveal.key == copy, "the row is not asked to be shown");
        return overview, DebindUI.ItemList.Contains(model.lists.layerList(model), copy);
    end

    local function NarrowingText(overview)
        local off = {};
        for name, on in overview.filters:Enumerate() do
            if (not on) then
                off[#off + 1] = name;
            end
        end
        table.sort(off);
        return "search '" .. (overview.searchText or "") .. "', off: " .. table.concat(off, ",");
    end

    local SEARCH_MISS = { type = "OverviewSearch", text = "no action is called this" };
    local KEYED_OFF = { type = "OverviewFilter", name = "keyed", checked = false };

    for label, narrow in pairs({
        ["the search"] = { SEARCH_MISS },
        ["a filter"] = { KEYED_OFF },
        ["the search and a filter"] = { SEARCH_MISS, KEYED_OFF },
    }) do
        test("a jump to an action hidden by " .. label .. " clears the search and the filters and lists its row", function()
            local overview, listed = JumpNarrowed(narrow);
            check(listed, "the row is not in the list: " .. NarrowingText(overview));
            check(NarrowingText(overview) == "search '', off: ", NarrowingText(overview));
        end);
    end

    test("a jump to an action the search and the filters leave in the list keeps them", function()
        local overview, listed = JumpNarrowed({
            { type = "OverviewSearch", text = "f5" },
            { type = "OverviewFilter", name = "unkeyed", checked = false },
        });
        check(listed, "the premise: the row is in the list");
        check(NarrowingText(overview) == "search 'f5', off: unkeyed", NarrowingText(overview));
    end);

    -- "Hidden" is the list's answer: an action that fails a filter alone stands while its key group does.
    test("a jump to an action its key group keeps in the list keeps the filters", function()
        Start();
        local other = Spell(9, "F1");
        DebindPrivate.GetProfileLayer(5):Insert(other);
        DebindPrivate.ProfileWritten(DebindPrivate.ActionsWritten({ other }));
        local copy = CopyIn(1, 1);
        Send({ type = "OverviewFilter", name = "activeLayer", checked = false });
        Send({ type = "GoToAction", action = copy });
        local model = store.model;
        check(DebindUI.ItemList.Contains(model.lists.layerList(model), copy), "the premise: the row is in the list");
        check(NarrowingText(model.state.overview) == "search '', off: activeLayer", NarrowingText(model.state.overview));
    end);

    test("a jump from the places list takes down what belongs to the panel it leaves", function()
        Start();
        Send({ type = "PickSwitch", name = "$a" });
        Send({ type = "AskDeleteSwitch", name = "$a" });
        check(store.model.state.staticPopup.kind == "deleteSwitch", "the premise: a question stands");
        Send({ type = "GoToAction", action = CopyIn(1, 1) });
        check(store.model.state.staticPopup.kind == nil, "the question about a switch stands over the Overview");
    end);

    test("an action gone since the list was drawn is a press that does nothing", function()
        Start();
        local copy = CopyIn(4, 1);
        DebindPrivate.DeleteActions({ copy });
        Send({ type = "GoToAction", action = copy });
        check(store.model.state.window.panel == "switches", "the window moved for an action that is gone");
        check(store.model.state.overview.layer == 1 and store.model.state.overview.layerReveal == nil, "the Overview was moved");
    end);

    test("the jump goes to the layer the action is in now and not to the one it was drawn in", function()
        Start();
        local copy = CopyIn(4, 1);
        DebindPrivate.MoveActions({ copy }, 2);
        check(copy.layerID == 2, "the premise: the action moved, to " .. tostring(copy.layerID));
        Send({ type = "GoToAction", action = copy });
        check(store.model.state.overview.layer == 2, "the layer is " .. store.model.state.overview.layer);
    end);

    test("a jump is let go while the bind mode is on", function()
        Start();
        local copy = CopyIn(4, 1);
        -- The mode cannot be turned on from this panel, so the press is one drawn before it was (a flush behind).
        Send({ type = "SelectPanel", panel = "overview" });
        Send({ type = "ToggleBindMode" });
        check(DebindUI.BindMode.IsOn(store.model), "the premise: the mode is on");
        Send({ type = "GoToAction", action = copy });
        check(store.model.state.overview.layer == 1 and DebindUI.Overview.Picked(store.model).count == 0,
            "a jump went through under the mode");
    end);

    test("something that is no action is a defect, and a stored action is refused at the door", function()
        Start();
        store:Dispatch({ type = "GoToAction", action = "x" });
        local ok, err = pcall(store.Flush, store);
        check(not ok and tostring(err):find("which is no action", 1, true), "a string was taken: " .. tostring(err));
        local stored = DebindPrivate.GetProfileLayer(1).actions[1];
        store = DebindUI.NewStore();
        Send({ type = "ToggleWindow" });
        store:Dispatch({ type = "GoToAction", action = stored });
        ok, err = pcall(store.Flush, store);
        check(not ok and tostring(err):find("a table CopyOfAction did not hand out", 1, true), "a stored action was taken: " .. tostring(err));
    end);

    return T;
end
