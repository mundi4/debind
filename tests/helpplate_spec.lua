-- The help plate's model (`DebindUI/Model/Window.lua`): when the reader has asked for it, which plate stands
-- for that asking, and what ESC and a close do to it. It is driven the way the frames drive it, by commands
-- to a store, and read as the window's draw reads it (`Views.Window.View`). The frames are not here: laying
-- the plate over the columns is Frames/HelpPlate.lua's, and the game kit holds it. No WoW client needed.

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

    local ME = "Player-1-HELPPLATE";
    _G.UnitGUID = function() return ME; end

    --- A fresh profile with one action, and an empty store for the Storage panel to read.
    local function Load()
        _G.DebindStorageVars = nil;
        _G.DebindVars = {
            dbver = Constants.DB_VERSION,
            options = {},
            layers = { account = { GENERAL = { [0] = { { type = Constants.SPELL, value = 1, key = "F1", seq = 1 } } } } },
            characters = { [ME] = { switches = {} } },
            migrated = {},
            switches = { account = { GENERAL = { [0] = {} } } },
        };
        DebindPrivate.InitDB();
    end

    local store;

    local function Send(command)
        store:Dispatch(command);
        store:Flush();
    end

    --- A store with the window open on the overview.
    local function Start()
        Load();
        store = DebindUI.NewStore();
        Send({ type = "ToggleWindow" });
    end

    local function Plate()
        return Views.Window.View(store.model).helpPlate;
    end

    local function Open()
        return store.model.state.window.open;
    end

    test("(?) on the overview lays the overview's plate, and pressed again takes it down", function()
        Start();
        check(Plate() == nil, "a plate stood before anyone asked: " .. tostring(Plate()));
        Send({ type = "ToggleHelpPlate" });
        check(Plate() == "overview", "the plate was " .. tostring(Plate()));
        Send({ type = "ToggleHelpPlate" });
        check(Plate() == nil, "the plate stood after the second press: " .. tostring(Plate()));
    end);

    test("a closed window takes no (?): nothing changes, and the window opens without a plate", function()
        Start();
        Send({ type = "ToggleWindow" });
        check(not Open(), "the window did not close");
        Send({ type = "ToggleHelpPlate" });
        check(store.model.state.window.helpPlateWanted == false, "the asking was written for a closed window");
        Send({ type = "ToggleWindow" });
        check(Open() and Plate() == nil, "the window opened with a plate: " .. tostring(Plate()));
    end);

    test("the asking crosses the panels: the switches have a plate, storage has none, and the overview's comes back", function()
        Start();
        Send({ type = "ToggleHelpPlate" });
        Send({ type = "SelectPanel", panel = "switches" });
        check(Plate() == "switches", "on the switches the plate was " .. tostring(Plate()));
        Send({ type = "SelectPanel", panel = "storage" });
        check(store.model.state.window.panel == "storage", "the window did not go to the storage panel");
        check(Plate() == nil, "a plate stood over the storage panel: " .. tostring(Plate()));
        check(store.model.state.window.helpPlateWanted, "the asking was dropped on the way");
        Send({ type = "SelectPanel", panel = "overview" });
        check(Plate() == "overview", "back on the overview the plate was " .. tostring(Plate()));
    end);

    test("ESC takes the plate down and leaves the window up; the next ESC closes the window", function()
        Start();
        Send({ type = "ToggleHelpPlate" });
        Send({ type = "Escape" });
        check(Plate() == nil, "the plate stood after ESC: " .. tostring(Plate()));
        check(Open(), "the window closed with the plate");
        check(store.model.state.window.helpPlateWanted == false, "the asking outlived ESC");
        Send({ type = "Escape" });
        check(not Open(), "the second ESC did not close the window");
    end);

    test("ESC takes the plate down before the catalog, which stays up", function()
        Start();
        Send({ type = "ToggleCatalog" });
        check(DebindUI.Catalog.IsOpen(store.model), "the catalog did not open");
        Send({ type = "ToggleHelpPlate" });
        Send({ type = "Escape" });
        check(Plate() == nil, "the plate stood after ESC");
        check(DebindUI.Catalog.IsOpen(store.model), "ESC closed the catalog before the plate");
        Send({ type = "Escape" });
        check(not DebindUI.Catalog.IsOpen(store.model) and Open(), "the next ESC did not close the catalog alone");
    end);

    test("ESC on a panel with no plate, the asking still owed, goes to the window and the close clears the asking", function()
        Start();
        Send({ type = "ToggleHelpPlate" });
        Send({ type = "SelectPanel", panel = "storage" });
        check(store.model.state.window.panel == "storage", "the window did not go to the storage panel");
        check(Plate() == nil and store.model.state.window.helpPlateWanted, "the setup is not a pending asking");
        Send({ type = "Escape" });
        check(not Open(), "ESC was spent on a plate that was not standing");
        check(store.model.state.window.helpPlateWanted == false, "the close left the asking");
    end);

    test("every way of closing the window takes the asking with it", function()
        local closes = {
            { "CloseWindow", function() Send({ type = "CloseWindow" }); end },
            { "ToggleWindow", function() Send({ type = "ToggleWindow" }); end },
        };
        for _, close in ipairs(closes) do
            Start();
            Send({ type = "ToggleHelpPlate" });
            check(Plate() == "overview", close[1] .. ": no plate to begin with");
            close[2]();
            check(not Open(), close[1] .. " did not close the window");
            check(Plate() == nil, close[1] .. " left a plate");
            Send({ type = "ToggleWindow" });
            check(Open() and Plate() == nil, close[1] .. ": the window opened again with a plate: " .. tostring(Plate()));
        end
    end);

    test("the bind mode lets the (?) through, ESC takes the plate first, and the next ESC ends the mode", function()
        Start();
        Send({ type = "ToggleBindMode" });
        check(DebindUI.BindMode.IsOn(store.model), "the bind mode did not come on");
        Send({ type = "ToggleHelpPlate" });
        check(Plate() == "overview", "the (?) was held back by the mode: " .. tostring(Plate()));
        Send({ type = "Escape" });
        check(Plate() == nil, "the plate stood after ESC");
        check(DebindUI.BindMode.IsOn(store.model), "ESC ended the mode before the plate");
        Send({ type = "Escape" });
        check(not DebindUI.BindMode.IsOn(store.model) and Open(), "the next ESC did not end the mode alone");
    end);

    test("the panels the model gives a plate and the sections the frames lay over are the same set", function()
        local sections = DebindUI.HelpPlate.SECTIONS;
        local flagged = {};
        for _, panel in ipairs(DebindUI.Window.PANELS) do
            if (panel.helpPlate) then
                flagged[panel.key] = true;
                check(sections[panel.key] ~= nil, panel.key .. " has a plate and no sections to point at");
            end
        end
        for key in pairs(sections) do
            check(flagged[key], key .. " has sections and no plate in Window.PANELS");
        end
    end);

    return T;
end
