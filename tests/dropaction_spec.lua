-- What a drop on the layer list does to the model (`DebindUI/Model/Overview/State.lua`, DropAction): which layer
-- the thing on the cursor goes to, what the drop leaves picked and shown, when it is refused, and the request to
-- empty the cursor it makes (`DebindUI/Model/Window.lua`, clearCursor) and the ESC rung that makes the same one.
-- Reading the cursor and the glow are Frames', and the game kit holds them. No WoW client needed.

return function(DebindPrivate, _, ctx)
    local Constants = DebindPrivate.Constants;
    local DebindUI = ctx.LoadDebindUI(DebindPrivate);
    local Views = DebindUI.Views;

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

    local ME = "Player-1-DROPACTION";
    _G.UnitGUID = function() return ME; end

    local store;

    local function Load()
        _G.DebindStorageVars = nil;
        _G.DebindVars = {
            dbver = Constants.DB_VERSION,
            options = {},
            layers = { account = { GENERAL = { [0] = {} } } },
            characters = { [ME] = { switches = {} } },
            migrated = {},
            switches = { account = { GENERAL = { [0] = {} } } },
        };
        DebindPrivate.InitDB();
    end

    local function Send(command)
        store:Dispatch(command);
        store:Flush();
    end

    --- A store with the window open on the overview, on layer 1.
    local function Start()
        Load();
        store = DebindUI.NewStore();
        Send({ type = "ToggleWindow" });
    end

    local function Window()
        return Views.Window.View(store.model);
    end

    local function Actions(layerID)
        return DebindPrivate.GetProfileLayer(layerID).actions;
    end

    local function Spell(value)
        return { type = Constants.SPELL, value = value };
    end

    local ALL = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11 };

    local function CountAll()
        local n = 0;
        for _, id in ipairs(ALL) do
            n = n + #Actions(id);
        end
        return n;
    end

    test("a drop with no target adds the entry at the back of the layer on screen, picks it and asks to show it", function()
        Start();
        Send({ type = "DropAction", entry = Spell(1) });
        Send({ type = "DropAction", entry = Spell(2) });
        local actions = Actions(1);
        check(#actions == 2 and actions[1].value == 1 and actions[2].value == 2, "the layer holds " .. #actions);
        check(actions[2].type == Constants.SPELL and actions[2].key == nil, "what was stored");
        local overview = store.model.state.overview;
        local picked = DebindUI.Overview.Picked(store.model);
        local made = DebindPrivate.CopyOfAction(actions[2]);
        check(picked.count == 1 and picked.has[made], "the new action is not the pick");
        check(overview.layerReveal ~= nil and overview.layerReveal.key == made, "its row is not asked for");
        check(type(Window().clearCursor) == "table", "no request to empty the cursor");
    end);

    test("every drop asks to empty the cursor with a table of its own", function()
        Start();
        Send({ type = "DropAction", entry = Spell(1) });
        local first = Window().clearCursor;
        Send({ type = "DropAction", entry = Spell(2) });
        check(first ~= nil and Window().clearCursor ~= first, "the second drop asked with the table of the first");
    end);

    test("a drop on a layer tab goes where pressing the tab goes", function()
        Start();
        Send({ type = "DropAction", entry = Spell(1), tab = 2 });
        check(#Actions(7) == 1 and CountAll() == 1, "layer 7 holds " .. #Actions(7));
        check(store.model.state.overview.layer == 7, "the window stayed on layer " .. store.model.state.overview.layer);
        Send({ type = "DropAction", entry = Spell(2), tab = 1 });
        check(#Actions(1) == 1 and store.model.state.overview.layer == 1, "back on the account tab: layer " .. store.model.state.overview.layer);
    end);

    test("a drop on the tab standing is the layer on screen", function()
        Start();
        Send({ type = "PickSideTab", side = 2 });
        Send({ type = "DropAction", entry = Spell(1), tab = 1 });
        check(#Actions(2) == 1 and CountAll() == 1, "layer 2 holds " .. #Actions(2));
    end);

    test("a drop on a tab and a side tab at once is a frame's defect", function()
        Start();
        store:Dispatch({ type = "DropAction", entry = Spell(1), tab = 1, side = 2 });
        check(not pcall(store.Flush, store), "a drop on both raised nothing");
    end);

    test("a press on a tab and a drop on it end on the same layer, whichever comes first", function()
        Start();
        Send({ type = "PickLayerTab", tab = 2 });
        Send({ type = "DropAction", entry = Spell(1), tab = 2 });
        check(#Actions(7) == 1 and CountAll() == 1 and store.model.state.overview.layer == 7, "press, then drop");
        Start();
        Send({ type = "DropAction", entry = Spell(1), tab = 2 });
        Send({ type = "PickLayerTab", tab = 2 });
        check(#Actions(7) == 1 and CountAll() == 1 and store.model.state.overview.layer == 7, "drop, then press");
    end);

    test("a drop on a side tab goes where pressing the side tab goes", function()
        Start();
        Send({ type = "DropAction", entry = Spell(1), side = 4 });
        check(#Actions(4) == 1 and CountAll() == 1 and store.model.state.overview.layer == 4, "layer 4 holds " .. #Actions(4));
        Send({ type = "PickLayerTab", tab = 2 });
        Send({ type = "DropAction", entry = Spell(2), side = 3 });
        check(#Actions(8) == 1 and store.model.state.overview.layer == 8, "under the character tab: layer " .. store.model.state.overview.layer);
    end);

    test("a drop on General under the character tab does nothing, and the cursor is left alone", function()
        Start();
        Send({ type = "PickLayerTab", tab = 2 });
        Send({ type = "DropAction", entry = Spell(1), side = 1 });
        check(CountAll() == 0, "an action was made");
        check(Window().clearCursor == nil, "the cursor was asked to be emptied");
        check(store.model.state.overview.layer == 7, "the window moved");
    end);

    test("a drop with the window closed, or on another panel, does nothing", function()
        Start();
        Send({ type = "SelectPanel", panel = "switches" });
        Send({ type = "DropAction", entry = Spell(1) });
        check(CountAll() == 0 and Window().clearCursor == nil, "a drop on the Switches panel was taken");
        Send({ type = "CloseWindow" });
        Send({ type = "DropAction", entry = Spell(1) });
        check(CountAll() == 0 and Window().clearCursor == nil, "a drop on a closed window was taken");
    end);

    test("with the bind mode on a drop does nothing, nothing is picked, and the drop is not allowed", function()
        Start();
        check(Window().dropAllowed, "setup: the drop was not allowed with the mode off");
        Send({ type = "ToggleBindMode" });
        Send({ type = "DropAction", entry = Spell(1) });
        check(CountAll() == 0, "an action was made");
        check(DebindUI.Overview.Picked(store.model).count == 0, "something was picked");
        check(Window().clearCursor == nil, "the cursor was asked to be emptied");
        check(not Window().dropAllowed, "the drop was allowed");
    end);

    test("ESC with something held empties the cursor and leaves the window up; with nothing held it closes it", function()
        Start();
        Send({ type = "Escape", holding = true });
        check(type(Window().clearCursor) == "table" and Window().shown, "held: " .. tostring(Window().clearCursor) .. " " .. tostring(Window().shown));
        Send({ type = "Escape", holding = false });
        check(not Window().shown, "the window stayed up with nothing held");
    end);

    test("ESC takes the help plate down before it empties the cursor", function()
        Start();
        Send({ type = "ToggleHelpPlate" });
        Send({ type = "Escape", holding = true });
        check(Window().helpPlate == nil and Window().clearCursor == nil, "the plate came down together with the cursor");
        Send({ type = "Escape", holding = true });
        check(type(Window().clearCursor) == "table" and Window().shown, "the second ESC");
    end);

    test("closing the window takes the request back", function()
        Start();
        Send({ type = "Escape", holding = true });
        Send({ type = "CloseWindow" });
        check(Window().clearCursor == nil, "the request outlived the window");
    end);

    test("an entry that is no entry is a frame's defect", function()
        Start();
        for _, bad in ipairs({ "x", { value = 1 }, { type = Constants.SPELL } }) do
            store:Dispatch({ type = "DropAction", entry = bad });
            check(not pcall(store.Flush, store), "a drop of " .. type(bad) .. " raised nothing");
        end
        store:Dispatch({ type = "DropAction" });
        check(not pcall(store.Flush, store), "a drop of no entry raised nothing");
    end);

    test("a bad entry is a frame's defect also when the window would refuse the drop", function()
        Start();
        Send({ type = "CloseWindow" });
        store:Dispatch({ type = "DropAction", entry = { value = 1 } });
        check(not pcall(store.Flush, store), "a bad entry dropped on a closed window raised nothing");
    end);

    test("a drop and a catalog row both make their action through Overview.AddAction", function()
        Start();
        local real, calls = DebindUI.Overview.AddAction, {};
        DebindUI.Overview.AddAction = function(model, entry, layerID)
            calls[#calls + 1] = { entry = entry, layerID = layerID };
            return real(model, entry, layerID);
        end;
        local ok, err = pcall(function()
            Send({ type = "DropAction", entry = Spell(1), side = 2 });
            Send({ type = "ToggleCatalog" });
            local list = store.model.catalogList(store.model);
            for _, element in ipairs(list.elements) do
                if (element.item and not element.item.isAddRow) then
                    Send({ type = "AddFromCatalog", entry = element.item });
                    break;
                end
            end
        end);
        DebindUI.Overview.AddAction = real;
        check(ok, tostring(err));
        check(#calls == 2 and calls[1].layerID == 2, "AddAction was called " .. #calls .. " times");
    end);

    return T;
end
