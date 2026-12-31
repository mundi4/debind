-- What the overview's search, filters and sort leave in its two lists and in what order
-- (`DebindUI/Model/Overview/Narrowing.lua` and the lists built from it in `Overview/State.lua`), run through
-- the store as the window's commands reach it.

return function(DebindPrivate, _, ctx)
    local DebindUI = ctx.LoadDebindUI(DebindPrivate);
    local Constants = DebindPrivate.Constants;
    local shim = require("wow_shim");

    local ME = "Player-1-NARROWING";
    _G.UnitGUID = function() return ME; end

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

    shim.world.spells[9001] = { name = "Fireball" };
    shim.world.spells[9002] = { name = "Frostbolt" };
    shim.world.spells[9003] = { name = "Hit 100%" };
    shim.world.spells[9004] = { name = "Zap" };

    local function Spell(value, key, seq, extra)
        local action = { type = Constants.SPELL, value = value, key = key, seq = seq };
        for field, v in pairs(extra or {}) do
            action[field] = v;
        end
        return action;
    end

    --- A profile whose general layer (1) holds `general` and whose class layer (2) holds `class`, with the
    --- first specialization's layer (3) holding `offSpec`, the second being played. Answers the store.
    local function Open(general, class, offSpec)
        _G.DebindVars = {
            dbver = Constants.DB_VERSION,
            options = {},
            layers = { account = { GENERAL = { [0] = general or {} } } },
            characters = { [ME] = { switches = {} } },
            migrated = {},
            switches = { account = { GENERAL = { [0] = {} } } },
        };
        DebindPrivate.InitDB();
        for layerID, actions in pairs({ [2] = class or {}, [3] = offSpec or {} }) do
            for _, action in ipairs(actions) do
                DebindPrivate.GetProfileLayer(layerID):Insert(action);
            end
        end
        DebindPrivate.ProfileWritten(DebindPrivate.ActionsWritten({}));
        shim.world.specIndex = 2;
        DebindUI.GetUIVars().main = nil;
        local store = DebindUI.NewStore();
        store:Dispatch({ type = "ToggleWindow" });
        store:Flush();
        return store;
    end

    local function Send(store, command)
        store:Dispatch(command);
        store:Flush();
    end

    local function Values(built)
        local out = {};
        for _, elementData in ipairs(built.elements) do
            if (elementData.kind == "item") then
                out[#out + 1] = elementData.item.value;
            end
        end
        return out;
    end

    local function Joined(values)
        return table.concat(values, ",");
    end

    local function KeyValues(store)
        return Joined(Values(store.model.lists.keyList(store.model)));
    end

    local function LayerValues(store)
        return Joined(Values(store.model.lists.layerList(store.model)));
    end

    local function Headings(store)
        local built, out = store.model.lists.keyList(store.model), {};
        for _, elementData in ipairs(built.elements) do
            if (elementData.kind == "header") then
                out[#out + 1] = elementData.group;
            end
        end
        return table.concat(out, ",");
    end

    local function Search(store, text)
        Send(store, { type = "OverviewSearch", text = text });
    end

    local function Filter(store, name, checked)
        Send(store, { type = "OverviewFilter", name = name, checked = checked });
    end

    local function Sort(store, sort)
        Send(store, { type = "OverviewSort", sort = sort });
    end

    local function Done(fn)
        local ok, err = pcall(fn);
        shim.world.specIndex = nil;
        DebindUI.GetUIVars().main = nil;
        if (not ok) then
            error(err, 0);
        end
    end

    -- The first specialization's layer is in the list (3) while the second is played, so its actions are
    -- the inactive ones.
    test("the layer axis of the filters goes by the layer: a layer of another specialization is the inactive side", function()
        Done(function()
            local store = Open({ Spell(9001, "F1", 1) }, {}, { Spell(9002, "F2", 1) });
            check(KeyValues(store) == "9001,9002", "unnarrowed: " .. KeyValues(store));
            Filter(store, "inactiveLayer", false);
            check(KeyValues(store) == "9001", "inactive off: " .. KeyValues(store));
            Filter(store, "inactiveLayer", true);
            Filter(store, "activeLayer", false);
            check(KeyValues(store) == "9002", "active off: " .. KeyValues(store));
            Send(store, { type = "ResetOverviewFilters" });
            check(KeyValues(store) == "9001,9002", "reset: " .. KeyValues(store));
        end);
    end);

    test("the key axis of the filters lands on one of keyed, unkeyed and pending", function()
        Done(function()
            local store = Open({ Spell(9001, "F1", 1), Spell(9002, nil, nil), Spell(9003, "F3", 1, { arrivalID = 5 }) });
            check(KeyValues(store) == "9001,9003,9002", "unnarrowed: " .. KeyValues(store));
            Filter(store, "keyed", false);
            check(KeyValues(store) == "9003,9002", "keyed off: " .. KeyValues(store));
            Filter(store, "keyed", true);
            Filter(store, "unkeyed", false);
            check(KeyValues(store) == "9001,9003", "unkeyed off: " .. KeyValues(store));
            Filter(store, "unkeyed", true);
            Filter(store, "pending", false);
            check(KeyValues(store) == "9001,9002", "pending off: " .. KeyValues(store));
        end);
    end);

    test("a key group stands whole when one of its actions passes the filters", function()
        Done(function()
            local store = Open({ Spell(9001, "F1", 1), Spell(9004, "F2", 1) }, { Spell(9002, "F1", 1) }, { Spell(9003, "F1", 1) });
            Filter(store, "inactiveLayer", false);
            check(KeyValues(store) == "9003,9002,9001,9004", "the off-spec action left its group: " .. KeyValues(store));
            Filter(store, "inactiveLayer", true);
            Filter(store, "activeLayer", false);
            check(KeyValues(store) == "9003,9002,9001", "the group the off-spec action is in stands whole: " .. KeyValues(store));
        end);
    end);

    test("a group the filters leave with nothing has no heading", function()
        Done(function()
            local store = Open({ Spell(9001, "F1", 1), Spell(9002, "F2", 1) }, {}, {});
            check(Headings(store) == "F1/nil,F2/nil", "headings " .. Headings(store));
            Search(store, "fireball");
            check(Headings(store) == "F1/nil", "headings " .. Headings(store));
        end);
    end);

    test("the search finds a name, ignoring case and the space around it, and a piece of a name", function()
        Done(function()
            local store = Open({ Spell(9001, "F1", 1), Spell(9002, "F2", 1) });
            Search(store, "  FIRE ");
            check(KeyValues(store) == "9001", KeyValues(store));
            Search(store, "bolt");
            check(KeyValues(store) == "9002", KeyValues(store));
            Search(store, "");
            check(KeyValues(store) == "9001,9002", KeyValues(store));
        end);
    end);

    test("the search is a plain find, so a pattern character is no pattern", function()
        Done(function()
            local store = Open({ Spell(9003, "F1", 1), Spell(9001, "F2", 1) });
            Search(store, "100%");
            check(KeyValues(store) == "9003", KeyValues(store));
            Search(store, "[");
            check(KeyValues(store) == "", KeyValues(store));
        end);
    end);

    test("the search finds the key as it is read, and keeps the whole group", function()
        Done(function()
            local store = Open({ Spell(9001, "F5", 1), Spell(9002, "F5", 2), Spell(9004, "F6", 1) });
            Search(store, "f5");
            check(KeyValues(store) == "9001,9002", KeyValues(store));
        end);
    end);

    test("a group stands whole for one action the search finds, the others in it drawn as misses", function()
        Done(function()
            local store = Open({ Spell(9001, "F1", 1), Spell(9002, "F1", 2) });
            Search(store, "fireball");
            check(KeyValues(store) == "9001,9002", KeyValues(store));
            local view = DebindUI.Views.KeyList.View(store.model);
            local built = view.built;
            check(view.Row(built.itemData[built.elements[2].item]).searchMiss == false, "the match drawn as a miss");
            check(view.Row(built.itemData[built.elements[3].item]).searchMiss == true, "the other not drawn as a miss");
        end);
    end);

    --- What the tabs say, as "account character | side side ...", each a count and, while something narrows,
    --- "+" where the search finds one of them and "-" where it finds none. The side tabs are the standing
    --- layer tab's, top to bottom.
    local function Counts(store)
        local view = DebindUI.Views.LayerTabs.View(store.model);
        local function Said(entry)
            return entry.count .. (entry.found == nil and "" or entry.found and "+" or "-");
        end
        local tabs, sides = {}, {};
        for i, entry in ipairs(view.tabs) do
            tabs[i] = Said(entry);
        end
        for i, entry in ipairs(view.sideTabs) do
            sides[i] = Said(entry);
        end
        return table.concat(tabs, " ") .. " | " .. table.concat(sides, " ");
    end

    -- The second specialization is played, so its side tab stands ahead of the first's.
    test("with nothing narrowed a tab counts every action of its layer, and a layer tab every layer under it", function()
        Done(function()
            local store = Open({ Spell(9001, "F1", 1), Spell(9002), Spell(9003, "F3", 1, { arrivalID = 5 }) },
                { Spell(9002, "F1", 1), Spell(9004, "F2", 1, { disabled = true }) }, { Spell(9003, "F1", 1) });
            check(Counts(store) == "6 0 | 3 2 0 1 0 0", Counts(store));
            DebindPrivate.GetProfileLayer(7):Insert(Spell(9001, "F4", 1));
            DebindPrivate.ProfileWritten(DebindPrivate.ActionsWritten({}));
            Send(store, { type = "ProfileChanged" });
            check(Counts(store) == "6 1 | 3 2 0 1 0 0", "after a write to the character's layer: " .. Counts(store));
        end);
    end);

    test("a search counts the actions that stand, and tells a layer it finds something in from a key neighbour's", function()
        Done(function()
            local store = Open({ Spell(9001, "F1", 1), Spell(9004, "F2", 1) }, { Spell(9002, "F1", 1) }, { Spell(9003, "F3", 1) });
            Search(store, "fireball");
            check(Counts(store) == "2+ 0- | 1+ 1- 0- 0- 0- 0-", Counts(store));
            Search(store, "");
            check(Counts(store) == "4 0 | 2 1 0 1 0 0", "the search emptied: " .. Counts(store));
        end);
    end);

    test("an action with no key stands for itself: the search and the filters take it out one by one", function()
        Done(function()
            local store = Open({ Spell(9001, nil, nil), Spell(9002, nil, nil) });
            check(KeyValues(store) == "9001,9002", KeyValues(store));
            Search(store, "frost");
            check(KeyValues(store) == "9002", KeyValues(store));
        end);
    end);

    test("a search that starts with the sigil finds a switch by its whole name, keyed or not", function()
        Done(function()
            local store = Open({
                Spell(9001, "F1", 1, { conditions = { ["$burst"] = true } }),
                Spell(9002, nil, nil, { conditions = { ["$burst"] = true } }),
                Spell(9004, "F2", 1, { conditions = { ["$burst2"] = true } }),
            });
            Search(store, "$burst");
            check(KeyValues(store) == "9001,9002", KeyValues(store));
            Search(store, "$bur");
            check(KeyValues(store) == "", KeyValues(store));
        end);
    end);

    test("the layer list holds the actions of its layer the key list stands", function()
        Done(function()
            local store = Open({ Spell(9001, "F1", 1), Spell(9002, "F1", 2), Spell(9004, "F2", 1) }, { Spell(9003, "F1", 3) });
            Sort(store, "added");
            check(LayerValues(store) == "9001,9002,9004", LayerValues(store));
            -- 9001 is found, so its whole group stands, and 9003 of the other layer with it.
            Search(store, "fireball");
            check(LayerValues(store) == "9001,9002", LayerValues(store));
            Search(store, "zap");
            check(LayerValues(store) == "9004", LayerValues(store));
            Search(store, "");
            Filter(store, "keyed", false);
            check(LayerValues(store) == "", LayerValues(store));
        end);
    end);

    test("the layer list sorts by name, by the place in the layer, or by the key list's order", function()
        Done(function()
            local store = Open({ Spell(9004, "F2", 1), Spell(9002, nil, nil), Spell(9001, "F1", 2), Spell(9003, "F1", 1) });
            check(LayerValues(store) == "9001,9002,9003,9004", "name: " .. LayerValues(store));
            Sort(store, "added");
            check(LayerValues(store) == "9004,9002,9001,9003", "added: " .. LayerValues(store));
            Sort(store, "key");
            check(LayerValues(store) == "9003,9001,9004,9002", "key: " .. LayerValues(store));
        end);
    end);

    test("two actions of one name keep their places in the layer", function()
        Done(function()
            local store = Open({ Spell(9001, "F2", 1), Spell(9001, "F1", 1) });
            local built = store.model.lists.layerList(store.model);
            local keys = {};
            for i, elementData in ipairs(built.elements) do
                keys[i] = elementData.item.key;
            end
            check(table.concat(keys, ",") == "F2,F1", table.concat(keys, ","));
        end);
    end);

    test("the key sort is this layer's actions in the key list's order, not the other layers' in between", function()
        Done(function()
            local store = Open({ Spell(9001, "F2", 1), Spell(9002, "F1", 1) }, { Spell(9004, "F1", 2) });
            Sort(store, "key");
            check(LayerValues(store) == "9002,9001", LayerValues(store));
        end);
    end);

    -- The layer is read from the profile and the key list build waits for the profile's counter, so a flush
    -- can sort by a build that does not hold an action just written.
    test("the key sort leaves out an action written before the profile's counter moved, and has it after", function()
        Done(function()
            local store = Open({ Spell(9001, "F1", 1), Spell(9002, nil, nil) });
            local model = store.model;
            -- Built once for the key sort, then kept for the profile's counter.
            Sort(store, "key");
            check(LayerValues(store) == "9001,9002", "before: " .. LayerValues(store));
            DebindPrivate.GetProfileLayer(1):Insert(Spell(9004, "F2", 1));
            Sort(store, "added");
            LayerValues(store);
            Sort(store, "key");
            check(LayerValues(store) == "9001,9002", "stale: " .. LayerValues(store));
            Send(store, { type = "ProfileChanged" });
            check(LayerValues(store) == "9001,9004,9002", "after: " .. LayerValues(store));
            check(model == store.model, "the model changed");
        end);
    end);

    test("the sort is kept for the next time the window opens, and an unknown one is the default", function()
        Done(function()
            local store = Open({ Spell(9001, "F1", 1) });
            Sort(store, "key");
            check(DebindUI.GetUIVars().main.binSort == "key", "not kept");
            local again = DebindUI.NewStore();
            Send(again, { type = "ToggleWindow" });
            check(again.model.state.overview.sort == "key", "not read back: " .. tostring(again.model.state.overview.sort));
            DebindUI.GetUIVars().main.binSort = "nonsense";
            local last = DebindUI.NewStore();
            Send(last, { type = "ToggleWindow" });
            check(last.model.state.overview.sort == "name", "an unknown sort was taken");
        end);
    end);

    test("a name that arrives builds a list again only while the search or the name sort reads it", function()
        Done(function()
            local store = Open({ Spell(9001, "F1", 1) });
            local model = store.model;
            local function Moved()
                local layerBuild, keyBuild = model.lists.layerList(model), model.lists.keyList(model);
                Send(store, { type = "NameAndIconChanged" });
                return model.lists.layerList(model) ~= layerBuild, model.lists.keyList(model) ~= keyBuild;
            end
            local layerMoved, keyMoved = Moved();
            check(layerMoved and not keyMoved, "name sort, no search: " .. tostring(layerMoved) .. tostring(keyMoved));
            Sort(store, "added");
            layerMoved, keyMoved = Moved();
            check(not layerMoved and not keyMoved, "added sort, no search");
            Search(store, "fire");
            layerMoved, keyMoved = Moved();
            check(keyMoved, "a search reads names");
        end);
    end);

    test("the empty layer list says why: an empty layer, the filters, then the search", function()
        Done(function()
            local L = DebindUI.Core.L;
            local store = Open({}, { Spell(9001, "F1", 1) });
            local function Text()
                return DebindUI.Views.LayerList.View(store.model).emptyText;
            end
            check(Text() == L["NO_ACTIONS_IN_THIS_LAYER"], "empty layer");
            Filter(store, "keyed", false);
            check(Text() == L["NO_ACTIONS_IN_THIS_LAYER"], "an empty layer under a filter");
            Send(store, { type = "PickSideTab", side = 2 });
            check(Text() == L["NO_ACTIONS_MATCH_FILTERS"], "filters");
            Send(store, { type = "ResetOverviewFilters" });
            Search(store, "zzz");
            check(Text() == L["NO_SEARCH_RESULTS"], "search");
            Search(store, "");
            check(Text() == nil, "something stands");
        end);
    end);

    test("the empty key list says why: the filters, a search, or that no key is bound", function()
        Done(function()
            local L = DebindUI.Core.L;
            local store = Open({});
            local function Text()
                return DebindUI.Views.KeyList.View(store.model).emptyText;
            end
            check(Text() == L["OVERVIEW_EMPTY"], "no key");
            Search(store, "zzz");
            check(Text() == L["NO_SEARCH_RESULTS"], "search");
            Filter(store, "keyed", false);
            check(Text() == L["OVERVIEW_EMPTY_FILTERED"], "filters");
        end);
    end);

    test("a command with a value that is not one is refused", function()
        Done(function()
            local store = Open({});
            for _, command in ipairs({ { type = "OverviewSearch", text = 5 }, { type = "OverviewFilter", name = "nope", checked = true },
                { type = "OverviewFilter", name = "keyed", checked = "yes" }, { type = "OverviewSort", sort = "nope" } }) do
                local ok = pcall(Send, store, command);
                check(not ok, command.type .. " was taken");
                store = Open({});
            end
        end);
    end);

    return T;
end
